from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import types
import unittest
from unittest.mock import patch
from pathlib import Path

WORKER_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(WORKER_DIR))

from worker import (  # noqa: E402
    PROTOCOL_VERSION,
    OutputVerificationError,
    RequestError,
    Worker,
)


class ValidationTests(unittest.TestCase):
    def test_rejects_non_http_schemes(self) -> None:
        for url in ("file:///etc/passwd", "javascript:alert(1)", "ftp://example.com/file"):
            with self.subTest(url=url), self.assertRaises(RequestError):
                Worker._validate_url(url)

    def test_rejects_credentials_loopback_and_private_ip(self) -> None:
        for url in (
            "https://user:secret@example.com/video",
            "http://localhost/video",
            "http://127.0.0.1/video",
            "http://192.168.1.5/video",
        ):
            with self.subTest(url=url), self.assertRaises(RequestError):
                Worker._validate_url(url)

    def test_accepts_public_web_url_without_rewriting_it(self) -> None:
        url = "https://example.org/watch?id=123"
        self.assertEqual(Worker._validate_url(url), url)

    def test_rejects_format_selector_that_could_be_option_syntax(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            request = {"mode": "video", "outputDirectory": folder,
                       "formatId": "137;touch-bad-file"}
            with self.assertRaises(RequestError):
                Worker._validate_task_options(request, "download")

    def test_output_directory_must_be_absolute(self) -> None:
        with self.assertRaises(RequestError):
            Worker._validate_task_options({"outputDirectory": "relative/path"}, "download")

    def test_audio_requires_explicit_ffmpeg_path_not_ambient_path(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            request = {"mode": "audio", "outputDirectory": folder}
            with patch.dict(os.environ, {"HARP_FFMPEG_PATH": ""}):
                with self.assertRaises(RequestError):
                    Worker._validate_task_options(request, "download")

    def test_audio_uses_only_explicit_absolute_ffmpeg_path(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            executable = Path(folder, "ffmpeg")
            executable.write_text("test", encoding="utf-8")
            executable.chmod(0o755)
            request = {"mode": "audio", "outputDirectory": folder}
            with patch.dict(os.environ, {
                "HARP_FFMPEG_PATH": str(executable),
                "HARP_FFPROBE_PATH": str(executable),
            }):
                options = Worker._validate_task_options(request, "download")
            self.assertEqual(options["ffmpegPath"], str(executable.resolve()))

    def test_download_requires_an_explicit_ffprobe_verifier(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            request = {"mode": "video", "outputDirectory": folder}
            with patch.dict(os.environ, {"HARP_FFPROBE_PATH": ""}):
                with self.assertRaisesRegex(RequestError, "FFprobe verifier"):
                    Worker._validate_task_options(request, "download")

    def test_tool_paths_are_not_discovered_from_path(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            executable = Path(folder, "deno")
            executable.write_text("test", encoding="utf-8")
            executable.chmod(0o755)
            with patch.dict(os.environ, {"PATH": folder, "HARP_DENO_PATH": ""}):
                self.assertIsNone(Worker._configured_tool("HARP_DENO_PATH"))

    def test_metadata_drops_query_tokens_and_unneeded_fields(self) -> None:
        info = {
            "id": "abc", "title": "A title\nwith control", "extractor": "Example",
            "webpage_url": "https://example.org/watch?id=abc&token=secret",
            "thumbnail": "https://img.example.org/a.jpg?signature=secret",
            "formats": [{"format_id": "137", "url": "https://cdn.example/file?auth=secret",
                         "height": 1080, "vcodec": "h264", "acodec": "none"}],
        }
        public = Worker._public_media_info(info)
        self.assertEqual(public["webpageUrl"], "https://example.org/watch")
        self.assertEqual(public["thumbnail"], "https://img.example.org/a.jpg")
        self.assertNotIn("url", public["formats"][0])
        self.assertNotIn("secret", json.dumps(public))
        self.assertNotIn("\n", public["title"])


class AdapterTests(unittest.TestCase):
    class RecordingWorker(Worker):
        def __init__(self) -> None:
            super().__init__()
            self.events: list[dict] = []

        def emit(self, event_type: str, request_id: str, task_id: str | None = None,
                 *, sequence: int | None = None, **payload) -> None:
            event = {"type": event_type, "requestId": request_id, **payload}
            if task_id is not None:
                event["taskId"] = task_id
            if sequence is not None:
                event["sequence"] = sequence
            self.events.append(event)

    def _run_with_fake_yt_dlp(self, operation: str, mode: str = "video", *,
                              create_output: bool = True, playlist: bool = False):
        calls: list[tuple[dict, str, bool]] = []
        process_calls: list[bool] = []
        fake_module = types.ModuleType("yt_dlp")
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)

        class FakeYoutubeDL:
            def __init__(self, options):
                self.options = options

            def __enter__(self):
                return self

            def __exit__(self, *args):
                return False

            def prepare_filename(self, info):
                return info.get("filepath", "")

            def extract_info(self, url, download):
                calls.append((self.options, url, download))
                info = {"id": "fixture", "title": "Fixture", "extractor": "LocalFixture",
                        "webpage_url": "https://example.org/watch?token=hidden",
                        "formats": [{"format_id": "22", "ext": "mp4"}]}
                if playlist:
                    info["_type"] = "playlist"
                return info

            def process_ie_result(self, info, download):
                process_calls.append(download)
                if download and create_output:
                    output_file = Path(self.options["outtmpl"].replace("%(title).160B [%(id)s].%(ext)s",
                                                                         "Fixture [fixture].mp4"))
                    output_file.write_bytes(b"fixture media")
                    info["filepath"] = str(output_file)
                return info

        fake_module.YoutubeDL = FakeYoutubeDL
        worker = self.RecordingWorker()
        worker._tasks["task-1"] = {
            "requestId": "request-1", "attemptId": "attempt-1",
            "cancel": __import__("threading").Event(), "sequence": 0,
            "finished": False, "operation": operation,
        }
        fake_ffmpeg = Path(temporary.name, "ffmpeg")
        fake_ffmpeg.write_text("fixture executable", encoding="utf-8")
        fake_ffmpeg.chmod(0o755)
        options = {"operation": operation, "mode": mode, "outputDirectory": temporary.name,
                   "taskId": "task-1", "attemptId": "attempt-1",
                   "formatId": "22", "audioFormat": "mp3", "ffmpegPath": str(fake_ffmpeg)}
        # This adapter unit test isolates staging/publication; protocol and real-binary
        # media verification are covered by separate tests.
        with patch.dict(sys.modules, {"yt_dlp": fake_module}), patch.dict(
            os.environ, {"HARP_FFPROBE_PATH": ""}
        ):
            worker._run_task("task-1", "https://example.org/watch", options)
        worker.close()
        return worker, calls, temporary, process_calls

    def test_extract_uses_public_api_and_emits_redacted_metadata(self) -> None:
        worker, calls, _, _ = self._run_with_fake_yt_dlp("extract")
        self.assertEqual(len(calls), 1)
        self.assertFalse(calls[0][2])
        self.assertEqual(calls[0][0]["format"], "22")
        metadata = next(event["media"] for event in worker.events if event["type"] == "metadata")
        self.assertEqual(metadata["webpageUrl"], "https://example.org/watch")
        self.assertNotIn("token", json.dumps(metadata))
        self.assertEqual(worker.events[-1]["type"], "extraction_completed")

    def test_enqueue_requests_download_and_audio_postprocessor(self) -> None:
        worker, calls, temporary, process_calls = self._run_with_fake_yt_dlp("download", mode="audio")
        self.assertFalse(calls[0][2])  # Extraction happens first; download follows only for non-playlists.
        self.assertEqual(process_calls, [True])
        self.assertEqual(calls[0][0]["format"], "bestaudio/best")
        self.assertEqual(calls[0][0]["postprocessors"][0]["preferredcodec"], "mp3")
        self.assertTrue(calls[0][0]["ffmpeg_location"].endswith("/ffmpeg"))
        self.assertEqual(worker.events[-1]["type"], "completed")
        self.assertTrue(worker.events[-1]["verified"])
        self.assertEqual(worker.events[-1]["attemptId"], "attempt-1")
        self.assertEqual(worker.events[-1]["engineSessionId"], worker.engine_session_id)
        self.assertEqual(worker.events[-1]["outputFileName"], "Fixture [fixture].mp4")
        self.assertEqual(Path(temporary.name, "Fixture [fixture].mp4").read_bytes(), b"fixture media")
        self.assertFalse(Path(temporary.name, ".harp-staging").exists())
        sequences = [event["sequence"] for event in worker.events if event.get("taskId") == "task-1"]
        self.assertEqual(sequences, sorted(set(sequences)))

    def test_successful_engine_exit_without_output_is_not_complete(self) -> None:
        worker, _, _, _ = self._run_with_fake_yt_dlp("download", create_output=False)
        self.assertEqual(worker.events[-1]["type"], "error")
        self.assertEqual(worker.events[-1]["error"]["code"], "output_integrity")
        self.assertNotIn("completed", [event["type"] for event in worker.events])

    def test_playlist_is_rejected_before_download_starts(self) -> None:
        worker, _, _, process_calls = self._run_with_fake_yt_dlp("download", playlist=True)
        self.assertEqual(process_calls, [])
        self.assertEqual(worker.events[-1]["type"], "error")
        self.assertEqual(worker.events[-1]["error"]["code"], "playlist_unsupported")

    def test_deno_is_disabled_unless_an_absolute_path_is_configured(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            deno = Path(folder, "deno")
            deno.write_text("test", encoding="utf-8")
            deno.chmod(0o755)
            with patch.dict(os.environ, {"PATH": folder, "HARP_DENO_PATH": ""}):
                worker, calls, _, _ = self._run_with_fake_yt_dlp("extract")
            self.assertEqual(calls[0][0]["js_runtimes"], {})
            self.assertEqual(calls[0][0]["remote_components"], [])
            self.assertEqual(worker.events[-1]["type"], "extraction_completed")

    def test_configured_deno_path_is_passed_explicitly(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            deno = Path(folder, "deno")
            deno.write_text("test", encoding="utf-8")
            deno.chmod(0o755)
            with patch.dict(os.environ, {"PATH": "", "HARP_DENO_PATH": str(deno)}):
                _, calls, _, _ = self._run_with_fake_yt_dlp("extract")
            self.assertEqual(calls[0][0]["js_runtimes"], {"deno": {"path": str(deno.resolve())}})

    def test_safe_filename_rewrites_reserved_or_path_values(self) -> None:
        self.assertEqual(Worker._safe_output_name("../CON.mp4"), "_CON.mp4")
        self.assertEqual(Worker._safe_output_name("../../movie:one?.mkv"), "movie_one_.mkv")


class OutputVerificationTests(unittest.TestCase):
    def test_rejects_empty_nonexistent_and_out_of_root_files(self) -> None:
        with tempfile.TemporaryDirectory() as folder, tempfile.TemporaryDirectory() as other:
            root = Path(folder)
            outside = Path(other, "outside.mp4")
            outside.write_bytes(b"data")
            empty = root / "empty.mp4"
            empty.touch()
            with self.assertRaises(OutputVerificationError):
                Worker._verify_output_file(empty, root)
            with self.assertRaises(OutputVerificationError):
                Worker._verify_output_file(outside, root)
            with self.assertRaises(OutputVerificationError):
                Worker._verify_output_file(root / "missing.mp4", root)

    def test_ffprobe_must_report_an_audio_or_video_stream_when_configured(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            output = root / "fixture.bin"
            output.write_bytes(b"fixture")
            probe = root / "ffprobe"
            probe.write_text("#!/bin/sh\nprintf '%s' '{\"streams\":[{\"codec_type\":\"audio\"}]}'\n", encoding="utf-8")
            probe.chmod(0o755)
            with patch.dict(os.environ, {"HARP_FFPROBE_PATH": str(probe)}):
                self.assertEqual(Worker._verify_output_file(output, root), 7)
                probe.write_text("#!/bin/sh\nprintf '%s' '{\"streams\":[]}'\n", encoding="utf-8")
                probe.chmod(0o755)
                with self.assertRaises(OutputVerificationError):
                    Worker._verify_output_file(output, root)

    def test_publisher_chooses_a_non_overwriting_collision_name(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            stage = Worker._create_staging_directory(root, "task-a", "attempt-a")
            staged = stage / "clip.mp4"
            staged.write_bytes(b"first")
            first = Worker._publish_output(staged, root)
            self.assertEqual(first.name, "clip.mp4")
            self.assertEqual(first.read_bytes(), b"first")

            staged.write_bytes(b"second")
            second = Worker._publish_output(staged, root)
            self.assertEqual(second.name, "clip (1).mp4")
            self.assertEqual(first.read_bytes(), b"first")
            self.assertEqual(second.read_bytes(), b"second")
            Worker._remove_staging_directory(stage)


class ProtocolTests(unittest.TestCase):
    def test_subprocess_speaks_json_lines_and_exits_cleanly(self) -> None:
        messages = [
            {"protocolVersion": PROTOCOL_VERSION, "requestId": "r1", "command": "hello"},
            {"protocolVersion": PROTOCOL_VERSION, "requestId": "r2", "command": "shutdown"},
        ]
        payload = "".join(json.dumps(item) + "\n" for item in messages)
        env = os.environ.copy()
        env.pop("HARP_FFPROBE_PATH", None)
        process = subprocess.run(
            [sys.executable, str(WORKER_DIR / "worker.py")],
            input=payload,
            text=True,
            capture_output=True,
            timeout=10,
            env=env,
            check=False,
        )
        self.assertEqual(process.returncode, 0, process.stderr)
        self.assertEqual(process.stderr, "")
        events = [json.loads(line) for line in process.stdout.splitlines()]
        self.assertEqual([event["type"] for event in events], ["accepted", "accepted"])
        self.assertTrue(all(event["protocolVersion"] == PROTOCOL_VERSION for event in events))
        self.assertTrue(events[0]["engineSessionId"])
        self.assertIn("capabilities", events[0])
        self.assertFalse(events[0]["capabilities"]["audioExtraction"])
        self.assertFalse(events[0]["capabilities"]["mediaVerification"])
        self.assertFalse(events[0]["capabilities"]["download"])
        self.assertTrue(events[1]["shuttingDown"])

    def test_rejects_protocol_version_mismatch(self) -> None:
        worker = Worker()
        try:
            with self.assertRaises(RequestError):
                worker._validate_envelope({"protocolVersion": 999, "requestId": "r", "command": "hello"})
        finally:
            worker.close()


if __name__ == "__main__":
    unittest.main()
