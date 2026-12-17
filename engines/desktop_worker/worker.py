#!/usr/bin/env python3
"""Versioned JSON-lines worker for the desktop media engine.

Stdout is reserved for protocol messages. Diagnostics belong on stderr.
The optional yt-dlp dependency is imported lazily so protocol tests can run
without downloading or installing media-engine dependencies.
"""
from __future__ import annotations

import concurrent.futures
import datetime as dt
import ipaddress
import importlib.util
import json
import os
import re
import sys
import threading
import time
import uuid
from pathlib import Path
from typing import Any
from urllib.parse import urlsplit

PROTOCOL_VERSION = 1
MAX_LINE_BYTES = 1_048_576
MAX_WORKERS = 2
IDENTIFIER = re.compile(r"^[A-Za-z0-9._-]{1,128}$")
FORMAT_SELECTOR = re.compile(r"^[A-Za-z0-9_.-]+(?:\+[A-Za-z0-9_.-]+)*$")
AUDIO_FORMATS = {"mp3", "m4a", "opus", "flac", "wav"}


class RequestError(ValueError):
    """A request is malformed or outside the supported v1 contract."""


class Worker:
    def __init__(self) -> None:
        self._write_lock = threading.Lock()
        self._tasks_lock = threading.Lock()
        self._tasks: dict[str, dict[str, Any]] = {}
        self._executor = concurrent.futures.ThreadPoolExecutor(
            max_workers=MAX_WORKERS, thread_name_prefix="media-engine"
        )
        self._closed = False

    def emit(self, event_type: str, request_id: str, task_id: str | None = None,
             *, sequence: int | None = None, **payload: Any) -> None:
        message: dict[str, Any] = {
            "protocolVersion": PROTOCOL_VERSION,
            "type": event_type,
            "requestId": request_id,
            "timestamp": dt.datetime.now(dt.timezone.utc).isoformat(),
        }
        if task_id is not None:
            message["taskId"] = task_id
        if sequence is not None:
            message["sequence"] = sequence
        message.update(payload)
        line = json.dumps(message, ensure_ascii=False, separators=(",", ":"))
        with self._write_lock:
            sys.stdout.write(line + "\n")
            sys.stdout.flush()

    def error(self, request_id: str, message: str, *, code: str = "invalid_request",
              task_id: str | None = None) -> None:
        self.emit("error", request_id, task_id, error={"code": code, "message": message,
                                                        "retryable": False})

    def handle(self, message: Any) -> bool:
        """Handle one decoded message. Return False to shut down the worker."""
        try:
            request = self._validate_envelope(message)
            command = request["command"]
            request_id = request["requestId"]
            if command == "hello":
                self.emit("accepted", request_id, protocolVersion=PROTOCOL_VERSION,
                          capabilities=self.capabilities())
            elif command == "version":
                self._version(request_id)
            elif command == "diagnostics":
                self._diagnostics(request_id)
            elif command == "extract":
                self._start_task(request, operation="extract")
            elif command == "enqueue":
                self._start_task(request, operation="download")
            elif command == "cancel":
                self._cancel(request)
            elif command in {"pause", "resume", "retry"}:
                self.emit("control_result", request_id, request.get("taskId"),
                          result="unsupported",
                          reason=f"{command} is not implemented by desktop worker v1")
            elif command == "shutdown":
                self.emit("accepted", request_id, shuttingDown=True)
                self.close()
                return False
            else:
                raise RequestError(f"Unsupported command: {command}")
        except RequestError as exc:
            request_id = message.get("requestId", "unknown") if isinstance(message, dict) else "unknown"
            if not isinstance(request_id, str) or not IDENTIFIER.fullmatch(request_id):
                request_id = "unknown"
            self.error(request_id, str(exc))
        return True

    @staticmethod
    def _validate_envelope(message: Any) -> dict[str, Any]:
        if not isinstance(message, dict):
            raise RequestError("Each input line must contain a JSON object")
        if message.get("protocolVersion") != PROTOCOL_VERSION:
            raise RequestError(f"Unsupported protocolVersion; expected {PROTOCOL_VERSION}")
        request_id = message.get("requestId")
        if not isinstance(request_id, str) or not IDENTIFIER.fullmatch(request_id):
            raise RequestError("requestId must be 1–128 safe characters")
        command = message.get("command")
        if not isinstance(command, str):
            raise RequestError("command is required")
        return message

    @staticmethod
    def capabilities() -> dict[str, Any]:
        try:
            yt_dlp_installed = importlib.util.find_spec("yt_dlp") is not None
        except (ImportError, ValueError):
            yt_dlp_installed = False
        return {
            "extractInfo": True,
            "download": True,
            "formatInspection": True,
            "formatSelection": True,
            "audioExtraction": True,
            "subtitles": False,
            "playlists": False,
            "cookies": False,
            "proxy": False,
            "aria2": False,
            "pauseMode": "unsupported",
            "resumeAfterProcessDeath": "best-effort",
            "maxConcurrentTasks": MAX_WORKERS,
            "ytDlpInstalled": yt_dlp_installed,
        }

    def _version(self, request_id: str) -> None:
        try:
            import yt_dlp  # type: ignore[import-not-found]
            version = getattr(yt_dlp.version, "__version__", "unknown")
            installed = True
        except ImportError:
            version, installed = None, False
        self.emit("engine_version", request_id,
                  engine={"name": "desktop-python-worker", "workerProtocol": PROTOCOL_VERSION,
                          "ytDlpVersion": version, "ytDlpInstalled": installed})

    def _diagnostics(self, request_id: str) -> None:
        try:
            import yt_dlp  # type: ignore[import-not-found]
            installed = True
            version = getattr(yt_dlp.version, "__version__", "unknown")
        except ImportError:
            installed, version = False, None
        self.emit("diagnostics_result", request_id, diagnostics={
            "pythonVersion": sys.version.split()[0],
            "platform": sys.platform,
            "ytDlpInstalled": installed,
            "ytDlpVersion": version,
            "ffmpegPath": self._which("ffmpeg"),
            "ffprobePath": self._which("ffprobe"),
            "activeTasks": self._active_count(),
            "workerProtocol": PROTOCOL_VERSION,
        })

    @staticmethod
    def _which(name: str) -> str | None:
        from shutil import which
        return which(name)

    def _active_count(self) -> int:
        with self._tasks_lock:
            return sum(not task["finished"] for task in self._tasks.values())

    def _start_task(self, request: dict[str, Any], *, operation: str) -> None:
        request_id = request["requestId"]
        task_id = request.get("taskId") or str(uuid.uuid4())
        if not isinstance(task_id, str) or not IDENTIFIER.fullmatch(task_id):
            raise RequestError("taskId must be 1–128 safe characters")
        url = self._validate_url(request.get("url"))
        task_options = self._validate_task_options(request, operation)
        with self._tasks_lock:
            if self._closed:
                raise RequestError("Worker is shutting down")
            if task_id in self._tasks:
                raise RequestError("taskId has already been used in this worker session")
            state: dict[str, Any] = {
                "requestId": request_id,
                "cancel": threading.Event(),
                "sequence": 0,
                "finished": False,
                "operation": operation,
                "lastProgressAt": 0.0,
            }
            self._tasks[task_id] = state
        self.emit("accepted", request_id, task_id, operation=operation,
                  status="queued")
        future = self._executor.submit(self._run_task, task_id, url, task_options)
        state["future"] = future

    @staticmethod
    def _validate_url(value: Any) -> str:
        if not isinstance(value, str) or len(value) > 8192:
            raise RequestError("url must be a string no longer than 8192 characters")
        try:
            parsed = urlsplit(value.strip())
            hostname = parsed.hostname
            port = parsed.port  # Forces validation of malformed ports.
        except ValueError as exc:
            raise RequestError("url is malformed") from exc
        if any(ord(character) < 32 for character in value):
            raise RequestError("url must not contain control characters")
        if parsed.scheme.lower() not in {"http", "https"} or not hostname:
            raise RequestError("Only absolute http and https URLs are supported")
        if parsed.username is not None or parsed.password is not None:
            raise RequestError("URLs containing embedded credentials are not supported")
        if hostname.lower() in {"localhost", "localhost.localdomain"}:
            raise RequestError("Loopback hostnames are not supported")
        try:
            address = ipaddress.ip_address(hostname)
        except ValueError:
            address = None
        if address is not None and not address.is_global:
            raise RequestError("Non-public IP addresses are not supported")
        # Recompose a normalized URL without changing its path/query semantics.
        del port
        return value.strip()

    @staticmethod
    def _validate_task_options(request: dict[str, Any], operation: str) -> dict[str, Any]:
        mode = request.get("mode", "video")
        if mode not in {"video", "audio"}:
            raise RequestError("mode must be 'video' or 'audio'")
        output_dir = request.get("outputDirectory")
        if not isinstance(output_dir, str) or not output_dir.strip():
            raise RequestError("outputDirectory is required")
        path = Path(output_dir).expanduser()
        if not path.is_absolute():
            raise RequestError("outputDirectory must be an absolute path")
        try:
            path.mkdir(parents=True, exist_ok=True)
            path = path.resolve(strict=True)
        except OSError as exc:
            raise RequestError(f"outputDirectory is not writable: {exc}") from exc
        if not path.is_dir() or not os.access(path, os.W_OK):
            raise RequestError("outputDirectory must be a writable directory")
        selector = request.get("formatId")
        if selector is not None and (not isinstance(selector, str) or
                                     not FORMAT_SELECTOR.fullmatch(selector)):
            raise RequestError("formatId contains unsupported characters")
        audio_format = request.get("audioFormat", "mp3")
        if audio_format not in AUDIO_FORMATS:
            raise RequestError("audioFormat must be one of mp3, m4a, opus, flac, wav")
        return {"mode": mode, "outputDirectory": str(path), "formatId": selector,
                "audioFormat": audio_format, "operation": operation}

    def _next_sequence(self, task_id: str) -> int:
        with self._tasks_lock:
            state = self._tasks[task_id]
            state["sequence"] += 1
            return state["sequence"]

    def _task_event(self, task_id: str, event_type: str, **payload: Any) -> None:
        with self._tasks_lock:
            state = self._tasks.get(task_id)
            if state is None:
                return
            request_id = state["requestId"]
            state["sequence"] += 1
            sequence = state["sequence"]
        self.emit(event_type, request_id, task_id, sequence=sequence, **payload)

    def _run_task(self, task_id: str, url: str, options: dict[str, Any]) -> None:
        try:
            import yt_dlp  # type: ignore[import-not-found]
        except ImportError:
            self._task_event(task_id, "error", error={
                "code": "engine_dependency_missing",
                "message": "yt-dlp is not installed in this worker environment",
                "retryable": False,
            })
            self._finish_task(task_id)
            return

        state = self._tasks[task_id]
        cancel_event: threading.Event = state["cancel"]
        operation = options["operation"]
        ydl_options: dict[str, Any] = {
            "quiet": True,
            "no_warnings": True,
            "noprogress": True,
            "ignoreerrors": False,
            "outtmpl": str(Path(options["outputDirectory"]) / "%(title).160B [%(id)s].%(ext)s"),
            "progress_hooks": [lambda info: self._progress(task_id, info, cancel_event)],
            "noplaylist": True,
            "restrictfilenames": True,
        }
        if options["mode"] == "audio":
            ydl_options["format"] = "bestaudio/best"
            if operation == "download":
                ydl_options["postprocessors"] = [{
                    "key": "FFmpegExtractAudio",
                    "preferredcodec": options["audioFormat"],
                }]
        else:
            ydl_options["format"] = options["formatId"] or "bestvideo*+bestaudio/best"
        self._task_event(task_id, "stage", stage="extracting" if operation == "extract" else "downloading")
        try:
            with yt_dlp.YoutubeDL(ydl_options) as downloader:
                result = downloader.extract_info(url, download=(operation == "download"))
            if cancel_event.is_set():
                self._task_event(task_id, "canceled")
            elif not result:
                self._task_event(task_id, "error", error={
                    "code": "no_media_result", "message": "The extractor returned no media result",
                    "retryable": False,
                })
            elif operation == "extract":
                self._task_event(task_id, "metadata", media=self._public_media_info(result))
                self._task_event(task_id, "extraction_completed")
            else:
                self._task_event(task_id, "stage", stage="engine_completed",
                                 title=self._safe_text(result.get("title"), 300))
                self._task_event(task_id, "completed", engineReportedSuccess=True)
        except BaseException as exc:  # Keep the worker alive; never emit raw tracebacks/URLs.
            if cancel_event.is_set():
                self._task_event(task_id, "canceled")
            else:
                code, retryable, message = self._classify_error(exc)
                self._task_event(task_id, "error", error={
                    "code": code, "message": message, "retryable": retryable,
                })
        finally:
            self._finish_task(task_id)

    def _progress(self, task_id: str, info: dict[str, Any], cancel_event: threading.Event) -> None:
        if cancel_event.is_set():
            try:
                from yt_dlp.utils import DownloadCancelled  # type: ignore[import-not-found]
                raise DownloadCancelled("Canceled by user")
            except ImportError:
                raise RuntimeError("Canceled by user")
        status = info.get("status")
        if status == "downloading":
            now = time.monotonic()
            with self._tasks_lock:
                state = self._tasks.get(task_id)
                if state is None or now - state.get("lastProgressAt", 0.0) < 0.25:
                    return
                state["lastProgressAt"] = now
            total = info.get("total_bytes") or info.get("total_bytes_estimate")
            downloaded = info.get("downloaded_bytes")
            percent = (downloaded / total) if isinstance(downloaded, (int, float)) and total else None
            self._task_event(task_id, "progress", progress={
                "stage": "downloading",
                "fraction": max(0.0, min(1.0, percent)) if percent is not None else None,
                "bytesDownloaded": downloaded if isinstance(downloaded, int) else None,
                "bytesTotal": total if isinstance(total, int) else None,
                "speedBytesPerSecond": info.get("speed"),
                "etaSeconds": info.get("eta"),
                "filename": self._safe_text(Path(info.get("filename", "")).name, 240),
            })
        elif status == "finished":
            self._task_event(task_id, "stage", stage="processing")

    @classmethod
    def _public_media_info(cls, info: dict[str, Any]) -> dict[str, Any]:
        fields = {
            "id": cls._safe_text(info.get("id"), 200),
            "title": cls._safe_text(info.get("title"), 500),
            "extractor": cls._safe_text(info.get("extractor_key") or info.get("extractor"), 100),
            "webpageUrl": cls._safe_public_url(info.get("webpage_url")),
            "durationSeconds": info.get("duration") if isinstance(info.get("duration"), (int, float)) else None,
            "uploader": cls._safe_text(info.get("uploader") or info.get("channel"), 300),
            "thumbnail": cls._safe_public_url(info.get("thumbnail")),
            "isPlaylist": bool(info.get("_type") in {"playlist", "multi_video"}),
        }
        formats: list[dict[str, Any]] = []
        for item in info.get("formats") or []:
            if not isinstance(item, dict):
                continue
            formats.append({
                "formatId": cls._safe_text(item.get("format_id"), 100),
                "ext": cls._safe_text(item.get("ext"), 32),
                "resolution": cls._safe_text(item.get("resolution") or item.get("format_note"), 80),
                "width": item.get("width") if isinstance(item.get("width"), int) else None,
                "height": item.get("height") if isinstance(item.get("height"), int) else None,
                "fps": item.get("fps") if isinstance(item.get("fps"), (int, float)) else None,
                "videoCodec": cls._safe_text(item.get("vcodec"), 80),
                "audioCodec": cls._safe_text(item.get("acodec"), 80),
                "filesize": item.get("filesize") if isinstance(item.get("filesize"), int) else None,
                "filesizeApprox": item.get("filesize_approx") if isinstance(item.get("filesize_approx"), int) else None,
                "tbrKbps": item.get("tbr") if isinstance(item.get("tbr"), (int, float)) else None,
                "language": cls._safe_text(item.get("language"), 40),
                "hasDrm": bool(item.get("has_drm")),
            })
        fields["formats"] = formats
        return fields

    @classmethod
    def _safe_public_url(cls, value: Any) -> str | None:
        if not isinstance(value, str):
            return None
        try:
            parsed = urlsplit(value)
            if parsed.scheme not in {"http", "https"} or not parsed.hostname:
                return None
            # Metadata URLs may contain expiring signatures or credentials.
            return cls._safe_text(parsed._replace(query="", fragment="").geturl(), 2048)
        except ValueError:
            return None

    @staticmethod
    def _safe_text(value: Any, limit: int) -> str | None:
        if not isinstance(value, str):
            return None
        # Remove control characters while preserving ordinary Unicode text.
        return "".join(ch for ch in value if ch >= " " and ch != "\x7f")[:limit]

    @staticmethod
    def _classify_error(exc: BaseException) -> tuple[str, bool, str]:
        try:
            from yt_dlp.utils import DownloadError  # type: ignore[import-not-found]
            if isinstance(exc, DownloadError):
                return "extractor_or_download_error", True, "The media engine could not complete the request"
        except ImportError:
            pass
        return "engine_error", False, "The media engine failed; consult redacted local diagnostics"

    def _cancel(self, request: dict[str, Any]) -> None:
        request_id = request["requestId"]
        task_id = request.get("taskId")
        if not isinstance(task_id, str) or not IDENTIFIER.fullmatch(task_id):
            raise RequestError("cancel requires a valid taskId")
        with self._tasks_lock:
            state = self._tasks.get(task_id)
            if state is None or state["finished"]:
                self.emit("control_result", request_id, task_id,
                          result="not_found_or_finished")
                return
            state["cancel"].set()
            future = state.get("future")
        if future is not None and future.cancel():
            self._task_event(task_id, "canceled")
            self._finish_task(task_id)
        self.emit("control_result", request_id, task_id, result="cancel_requested")

    def _finish_task(self, task_id: str) -> None:
        with self._tasks_lock:
            if task_id in self._tasks:
                self._tasks[task_id]["finished"] = True

    def close(self) -> None:
        with self._tasks_lock:
            self._closed = True
            for state in self._tasks.values():
                if not state["finished"]:
                    state["cancel"].set()
        self._executor.shutdown(wait=False, cancel_futures=True)


def main() -> int:
    worker = Worker()
    for raw in sys.stdin.buffer:
        if len(raw) > MAX_LINE_BYTES:
            worker.error("unknown", "Input message exceeds the 1 MiB limit")
            continue
        try:
            message = json.loads(raw)
        except (json.JSONDecodeError, UnicodeDecodeError):
            worker.error("unknown", "Input line is not valid UTF-8 JSON")
            continue
        if not worker.handle(message):
            break
    worker.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
