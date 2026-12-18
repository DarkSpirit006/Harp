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
import importlib.metadata
import importlib.util
import json
import os
import re
import shutil
import stat
import subprocess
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


class OutputVerificationError(RuntimeError):
    """The engine's output could not be safely verified or published."""


class Worker:
    def __init__(self) -> None:
        self.engine_session_id = str(uuid.uuid4())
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
            "engineSessionId": self.engine_session_id,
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
    def _configured_tool(environment_name: str) -> str | None:
        raw_path = os.environ.get(environment_name)
        if not raw_path:
            return None
        candidate = Path(raw_path)
        if not candidate.is_absolute() or candidate.is_symlink():
            return None
        try:
            resolved = candidate.resolve(strict=True)
        except OSError:
            return None
        if not resolved.is_file() or not os.access(resolved, os.X_OK):
            return None
        return str(resolved)

    def capabilities(self) -> dict[str, Any]:
        try:
            yt_dlp_installed = importlib.util.find_spec("yt_dlp") is not None
        except (ImportError, ValueError):
            yt_dlp_installed = False
        return {
            "extractInfo": yt_dlp_installed,
            "download": yt_dlp_installed and self._configured_tool("HARP_FFPROBE_PATH") is not None,
            "formatInspection": yt_dlp_installed,
            "formatSelection": yt_dlp_installed,
            "javascriptRuntime": self._configured_tool("HARP_DENO_PATH") is not None,
            "mediaVerification": self._configured_tool("HARP_FFPROBE_PATH") is not None,
            # The development worker has no pinned private FFmpeg bundle.
            "audioExtraction": yt_dlp_installed and self._configured_tool("HARP_FFMPEG_PATH") is not None,
            "subtitles": False,
            "playlists": False,
            "cookies": False,
            "proxy": False,
            "aria2": False,
            "pauseMode": "unsupported",
            "resumeAfterProcessDeath": "unsupported",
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

    @staticmethod
    def _tool_version(environment_name: str) -> str | None:
        executable = Worker._configured_tool(environment_name)
        if executable is None:
            return None
        try:
            result = subprocess.run(
                [executable, "--version"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                timeout=5,
                check=False,
                env={"PATH": str(Path(executable).parent), "LANG": "C"},
            )
            if result.returncode != 0:
                return "version check failed"
            first_line = result.stdout.splitlines()[0] if result.stdout.splitlines() else "version unavailable"
            return Worker._safe_text(first_line, 160)
        except (OSError, subprocess.SubprocessError, UnicodeError):
            return "version check failed"

    def _diagnostics(self, request_id: str) -> None:
        try:
            import yt_dlp  # type: ignore[import-not-found]
            installed = True
            version = getattr(yt_dlp.version, "__version__", "unknown")
        except ImportError:
            installed, version = False, None
        try:
            ejs_version = importlib.metadata.version("yt-dlp-ejs")
        except importlib.metadata.PackageNotFoundError:
            ejs_version = None
        self.emit("diagnostics_result", request_id, diagnostics={
            "pythonVersion": sys.version.split()[0],
            "platform": sys.platform,
            "ytDlpInstalled": installed,
            "ytDlpVersion": version,
            "ytDlpEjsVersion": ejs_version,
            "javascriptRuntimeVersion": self._tool_version("HARP_DENO_PATH"),
            "ffmpegVersion": self._tool_version("HARP_FFMPEG_PATH"),
            "ffprobeVersion": self._tool_version("HARP_FFPROBE_PATH"),
            "mediaVerification": self._configured_tool("HARP_FFPROBE_PATH") is not None,
            "ffmpegConfigured": self._configured_tool("HARP_FFMPEG_PATH") is not None,
            "ffprobeConfigured": self._configured_tool("HARP_FFPROBE_PATH") is not None,
            "activeTasks": self._active_count(),
            "workerProtocol": PROTOCOL_VERSION,
        })

    def _active_count(self) -> int:
        with self._tasks_lock:
            return sum(not task["finished"] for task in self._tasks.values())

    @staticmethod
    def _create_staging_directory(output_root: Path, task_id: str, attempt_id: str) -> Path:
        stage_root = output_root / ".harp-staging"
        if stage_root.is_symlink():
            raise OSError("staging root must not be a symlink")
        stage_root.mkdir(mode=0o700, exist_ok=True)
        resolved_root = output_root.resolve(strict=True)
        resolved_stage_root = stage_root.resolve(strict=True)
        if resolved_stage_root.parent != resolved_root:
            raise OSError("staging root escaped destination")
        stage = resolved_stage_root / f"{task_id}-{attempt_id}"
        stage.mkdir(mode=0o700, exist_ok=False)
        return stage

    @classmethod
    def _downloaded_file(cls, result: dict[str, Any], downloader: Any,
                         staging_dir: Path | None) -> Path:
        if staging_dir is None:
            raise OutputVerificationError("download staging directory is missing")
        candidates: list[Any] = [result.get("filepath"), result.get("_filename")]
        requested = result.get("requested_downloads")
        if isinstance(requested, list) and len(requested) == 1 and isinstance(requested[0], dict):
            candidates.append(requested[0].get("filepath"))
        try:
            candidates.append(downloader.prepare_filename(result))
        except (AttributeError, OSError, ValueError):
            pass
        root = staging_dir.resolve(strict=True)
        for raw_path in candidates:
            if not isinstance(raw_path, str) or not raw_path:
                continue
            candidate = Path(raw_path)
            if not candidate.is_absolute():
                candidate = staging_dir / candidate
            try:
                if candidate.is_symlink():
                    continue
                resolved = candidate.resolve(strict=True)
                if not resolved.is_relative_to(root):
                    continue
                cls._verify_output_file(resolved, staging_dir)
                return resolved
            except (OSError, OutputVerificationError, RuntimeError):
                continue
        raise OutputVerificationError("engine did not identify a verified output file")

    @classmethod
    def _verify_output_file(cls, file_path: Path, allowed_root: Path) -> int:
        try:
            if file_path.is_symlink():
                raise OutputVerificationError("output must not be a symbolic link")
            resolved_root = allowed_root.resolve(strict=True)
            resolved_file = file_path.resolve(strict=True)
            if not resolved_file.is_relative_to(resolved_root):
                raise OutputVerificationError("output is outside the allowed directory")
            metadata = resolved_file.stat()
            if not stat.S_ISREG(metadata.st_mode) or metadata.st_size <= 0:
                raise OutputVerificationError("output is not a non-empty regular file")
            with resolved_file.open("rb") as stream:
                if not stream.read(1):
                    raise OutputVerificationError("output is unreadable or empty")
            cls._probe_media_file(resolved_file)
            return metadata.st_size
        except OutputVerificationError:
            raise
        except (OSError, RuntimeError) as exc:
            raise OutputVerificationError("output file could not be verified") from exc

    @staticmethod
    def _probe_media_file(file_path: Path) -> None:
        ffprobe_path = Worker._configured_tool("HARP_FFPROBE_PATH")
        if ffprobe_path is None:
            return
        try:
            completed = subprocess.run(
                [ffprobe_path, "-v", "error", "-show_entries", "stream=codec_type", "-of", "json",
                 str(file_path)],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                timeout=20,
                check=False,
                env={"PATH": str(Path(ffprobe_path).parent), "LANG": "C"},
            )
            if completed.returncode != 0:
                raise OutputVerificationError("media probe rejected the output")
            result = json.loads(completed.stdout)
            streams = result.get("streams") if isinstance(result, dict) else None
            if not isinstance(streams, list) or not any(
                    isinstance(stream, dict) and stream.get("codec_type") in {"audio", "video"}
                    for stream in streams):
                raise OutputVerificationError("media probe found no audio or video stream")
        except OutputVerificationError:
            raise
        except (OSError, subprocess.SubprocessError, json.JSONDecodeError, UnicodeError) as exc:
            raise OutputVerificationError("media probe could not verify the output") from exc

    @staticmethod
    def _safe_output_name(value: str) -> str:
        name = Path(value).name
        name = re.sub(r'[<>:"/\\|?*\x00-\x1f]', "_", name).strip(" .")
        if not name or name in {".", ".."}:
            name = "media.bin"
        suffix = Path(name).suffix[:24]
        stem = name[:-len(Path(name).suffix)] if Path(name).suffix else name
        stem = stem.strip(" .")[:160] or "media"
        if stem.upper() in {"CON", "PRN", "AUX", "NUL", *(f"COM{i}" for i in range(1, 10)),
                            *(f"LPT{i}" for i in range(1, 10))}:
            stem = f"_{stem}"
        return f"{stem}{suffix}"

    @classmethod
    def _publish_output(cls, staged_file: Path, output_root: Path) -> Path:
        safe_name = cls._safe_output_name(staged_file.name)
        source = staged_file.resolve(strict=True)
        for index in range(1000):
            suffix = Path(safe_name).suffix
            stem = safe_name[:-len(suffix)] if suffix else safe_name
            name = safe_name if index == 0 else f"{stem} ({index}){suffix}"
            destination = output_root / name
            try:
                # Hard-link creation is exclusive and atomic; both directories are
                # under the selected destination, so cross-device moves are avoided.
                os.link(source, destination)
            except FileExistsError:
                continue
            except OSError as exc:
                raise OutputVerificationError("could not publish output safely") from exc
            try:
                source.unlink()
            except OSError:
                destination.unlink(missing_ok=True)
                raise OutputVerificationError("could not finalize published output")
            return destination
        raise OutputVerificationError("too many filename collisions")

    @staticmethod
    def _remove_staging_directory(staging_dir: Path) -> None:
        parent = staging_dir.parent
        shutil.rmtree(staging_dir, ignore_errors=True)
        try:
            parent.rmdir()
        except OSError:
            pass

    def _start_task(self, request: dict[str, Any], *, operation: str) -> None:
        request_id = request["requestId"]
        task_id = request.get("taskId") or str(uuid.uuid4())
        if not isinstance(task_id, str) or not IDENTIFIER.fullmatch(task_id):
            raise RequestError("taskId must be 1–128 safe characters")
        url = self._validate_url(request.get("url"))
        task_options = self._validate_task_options(request, operation)
        attempt_id = request.get("attemptId") or str(uuid.uuid4())
        if not isinstance(attempt_id, str) or not IDENTIFIER.fullmatch(attempt_id):
            raise RequestError("attemptId must be 1–128 safe characters")
        task_options["taskId"] = task_id
        task_options["attemptId"] = attempt_id
        with self._tasks_lock:
            if self._closed:
                raise RequestError("Worker is shutting down")
            if task_id in self._tasks:
                raise RequestError("taskId has already been used in this worker session")
            state: dict[str, Any] = {
                "requestId": request_id,
                "attemptId": attempt_id,
                "cancel": threading.Event(),
                "sequence": 0,
                "finished": False,
                "operation": operation,
                "lastProgressAt": 0.0,
            }
            self._tasks[task_id] = state
        self._task_event(task_id, "accepted", operation=operation, status="queued")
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
        ffmpeg_path = Worker._configured_tool("HARP_FFMPEG_PATH")
        ffprobe_path = Worker._configured_tool("HARP_FFPROBE_PATH")
        if operation == "download" and ffprobe_path is None:
            raise RequestError("Downloads are unavailable without an explicitly configured FFprobe verifier")
        if operation == "download" and mode == "audio" and ffmpeg_path is None:
            raise RequestError("Audio extraction is unavailable without an explicitly configured FFmpeg executable")
        if operation == "download" and selector is not None and "+" in selector and ffmpeg_path is None:
            raise RequestError("Combined formats are unavailable without an explicitly configured FFmpeg executable")
        return {"mode": mode, "outputDirectory": str(path), "formatId": selector,
                "audioFormat": audio_format, "operation": operation,
                "ffmpegPath": ffmpeg_path}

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
            attempt_id = state["attemptId"]
            state["sequence"] += 1
            sequence = state["sequence"]
        self.emit(event_type, request_id, task_id, sequence=sequence,
                  engineSessionId=self.engine_session_id, attemptId=attempt_id, **payload)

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
        output_root = Path(options["outputDirectory"])
        staging_dir: Path | None = None
        ydl_options: dict[str, Any] = {
            "quiet": True,
            "no_warnings": True,
            "noprogress": True,
            "ignoreerrors": False,
            "ignoreconfig": True,
            "plugin_dirs": [],
            "progress_hooks": [lambda info: self._progress(task_id, info, cancel_event)],
            "noplaylist": False,
            "extract_flat": "in_playlist",
            "restrictfilenames": True,
            # Never auto-discover a global runtime or fetch mutable EJS code.
            "js_runtimes": ({"deno": {"path": self._configured_tool("HARP_DENO_PATH")}}
                            if self._configured_tool("HARP_DENO_PATH") else {}),
            "remote_components": [],
        }
        if operation == "download":
            try:
                staging_dir = self._create_staging_directory(
                    output_root, options["taskId"], options["attemptId"]
                )
            except OSError:
                self._task_event(task_id, "error", error={
                    "code": "staging_failed",
                    "message": "Could not create a private staging directory in the destination",
                    "retryable": False,
                })
                self._finish_task(task_id)
                return
            ydl_options["outtmpl"] = str(staging_dir / "%(title).160B [%(id)s].%(ext)s")
        if options.get("ffmpegPath") is not None:
            ydl_options["ffmpeg_location"] = options["ffmpegPath"]
        if options["mode"] == "audio":
            ydl_options["format"] = "bestaudio/best"
            if operation == "download":
                ydl_options["postprocessors"] = [{
                    "key": "FFmpegExtractAudio",
                    "preferredcodec": options["audioFormat"],
                }]
        else:
            default_format = "bestvideo*+bestaudio/best" if options.get("ffmpegPath") else "best"
            ydl_options["format"] = options["formatId"] or default_format
        self._task_event(task_id, "stage", stage="extracting")
        try:
            with yt_dlp.YoutubeDL(ydl_options) as downloader:
                extracted = downloader.extract_info(url, download=False)
                if (not isinstance(extracted, dict) or operation == "extract" or
                        extracted.get("_type") in {"playlist", "multi_video"}):
                    result = extracted
                else:
                    # Resolve and reject playlists before starting any media transfers.
                    self._task_event(task_id, "stage", stage="downloading")
                    result = downloader.process_ie_result(extracted, download=True)
                if cancel_event.is_set():
                    self._task_event(task_id, "canceled")
                elif not isinstance(result, dict):
                    self._task_event(task_id, "error", error={
                        "code": "no_media_result", "message": "The extractor returned no media result",
                        "retryable": False,
                    })
                elif operation == "download" and result.get("_type") in {"playlist", "multi_video"}:
                    self._task_event(task_id, "error", error={
                        "code": "playlist_unsupported",
                        "message": "Playlist downloads are not supported; provide a single media item URL",
                        "retryable": False,
                    })
                elif operation == "extract":
                    self._task_event(task_id, "metadata", media=self._public_media_info(result))
                    self._task_event(task_id, "extraction_completed")
                else:
                    self._task_event(task_id, "stage", stage="verifying",
                                     title=self._safe_text(result.get("title"), 300))
                    staged_file = self._downloaded_file(result, downloader, staging_dir)
                    size = self._verify_output_file(staged_file, staging_dir)
                    self._task_event(task_id, "stage", stage="publishing")
                    published_file = self._publish_output(staged_file, output_root)
                    size = self._verify_output_file(published_file, output_root)
                    self._task_event(
                        task_id,
                        "completed",
                        outputFileName=published_file.name,
                        outputBytes=size,
                        verified=True,
                    )
        except BaseException as exc:  # Keep the worker alive; never emit raw tracebacks/URLs.
            if cancel_event.is_set():
                self._task_event(task_id, "canceled")
            else:
                code, retryable, message = self._classify_error(exc)
                self._task_event(task_id, "error", error={
                    "code": code, "message": message, "retryable": retryable,
                })
        finally:
            if staging_dir is not None:
                self._remove_staging_directory(staging_dir)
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
            hostname = parsed.hostname
            if parsed.scheme.lower() not in {"http", "https"} or not hostname:
                return None
            # Metadata URLs may contain credentials, expiring signatures, or tokens.
            host = f"[{hostname}]" if ":" in hostname else hostname.lower()
            if parsed.port is not None:
                host = f"{host}:{parsed.port}"
            return cls._safe_text(parsed._replace(netloc=host, query="", fragment="").geturl(), 2048)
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
        if isinstance(exc, OutputVerificationError):
            return "output_integrity", False, "Downloaded output could not be verified or published safely"
        if isinstance(exc, OSError) and getattr(exc, "errno", None) == 28:
            return "disk_full", False, "The destination ran out of storage space"
        text = str(exc).lower()
        classified = (
            (("429", "too many requests", "rate limit"), "rate_limited", True),
            (("ffmpeg", "ffprobe"), "media_tools_missing", False),
            (("requested format is not available", "format not available"), "format_unavailable", False),
            (("unsupported url", "no suitable extractor"), "unsupported_source", False),
            (("sign in", "login required", "private video", "authentication"), "authentication_required", False),
            (("javascript runtime", "js runtime", "ejs"), "javascript_runtime_missing", False),
            (("timed out", "timeout", "connection reset", "temporary failure", "network is unreachable",
              "name or service not known", "temporary name resolution"), "network_error", True),
        )
        for markers, code, retryable in classified:
            if any(marker in text for marker in markers):
                return code, retryable, "The media engine request failed; check the source and local diagnostics"
        try:
            from yt_dlp.utils import DownloadError  # type: ignore[import-not-found]
            if isinstance(exc, DownloadError):
                return "extractor_error", False, "The source extractor could not complete this request"
        except ImportError:
            pass
        return "engine_error", False, "The media engine failed; consult redacted local diagnostics"

    def _cancel(self, request: dict[str, Any]) -> None:
        request_id = request["requestId"]
        task_id = request.get("taskId")
        attempt_id = request.get("attemptId")
        if not isinstance(task_id, str) or not IDENTIFIER.fullmatch(task_id):
            raise RequestError("cancel requires a valid taskId")
        if attempt_id is not None and (not isinstance(attempt_id, str) or
                                       not IDENTIFIER.fullmatch(attempt_id)):
            raise RequestError("attemptId must be 1–128 safe characters")
        with self._tasks_lock:
            state = self._tasks.get(task_id)
            if state is None or state["finished"]:
                self.emit("control_result", request_id, task_id,
                          result="not_found_or_finished")
                return
            if attempt_id is not None and attempt_id != state["attemptId"]:
                self.emit("control_result", request_id, task_id,
                          attemptId=attempt_id, result="stale_attempt")
                return
            attempt_id = state["attemptId"]
            state["cancel"].set()
            future = state.get("future")
        if future is not None and future.cancel():
            self._task_event(task_id, "canceled")
            self._finish_task(task_id)
        self.emit("control_result", request_id, task_id, attemptId=attempt_id,
                  result="cancel_requested")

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
