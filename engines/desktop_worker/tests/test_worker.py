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

from worker import PROTOCOL_VERSION, RequestError, Worker  # noqa: E402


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

    def _run_with_fake_yt_dlp(self, operation: str, mode: str = "video"):
        calls: list[tuple[dict, str, bool]] = []
        fake_module = types.ModuleType("yt_dlp")

        class FakeYoutubeDL:
            def __init__(self, options):
                self.options = options

            def __enter__(self):
                return self

            def __exit__(self, *args):
                return False

            def extract_info(self, url, download):
                calls.append((self.options, url, download))
                return {"id": "fixture", "title": "Fixture", "extractor": "LocalFixture",
                        "webpage_url": "https://example.org/watch?token=hidden",
                        "formats": [{"format_id": "22", "ext": "mp4"}]}

        fake_module.YoutubeDL = FakeYoutubeDL
        worker = self.RecordingWorker()
        worker._tasks["task-1"] = {
            "requestId": "request-1", "cancel": __import__("threading").Event(),
            "sequence": 0, "finished": False, "operation": operation,
        }
        options = {"operation": operation, "mode": mode, "outputDirectory": "/tmp",
                   "formatId": "22", "audioFormat": "mp3"}
        with patch.dict(sys.modules, {"yt_dlp": fake_module}):
            worker._run_task("task-1", "https://example.org/watch", options)
        worker.close()
        return worker, calls

    def test_extract_uses_public_api_and_emits_redacted_metadata(self) -> None:
        worker, calls = self._run_with_fake_yt_dlp("extract")
        self.assertEqual(len(calls), 1)
        self.assertFalse(calls[0][2])
        self.assertEqual(calls[0][0]["format"], "22")
        metadata = next(event["media"] for event in worker.events if event["type"] == "metadata")
        self.assertEqual(metadata["webpageUrl"], "https://example.org/watch")
        self.assertNotIn("token", json.dumps(metadata))
        self.assertEqual(worker.events[-1]["type"], "extraction_completed")

    def test_enqueue_requests_download_and_audio_postprocessor(self) -> None:
        worker, calls = self._run_with_fake_yt_dlp("download", mode="audio")
        self.assertTrue(calls[0][2])
        self.assertEqual(calls[0][0]["format"], "bestaudio/best")
        self.assertEqual(calls[0][0]["postprocessors"][0]["preferredcodec"], "mp3")
        self.assertEqual(worker.events[-1]["type"], "completed")


class ProtocolTests(unittest.TestCase):
    def test_subprocess_speaks_json_lines_and_exits_cleanly(self) -> None:
        messages = [
            {"protocolVersion": PROTOCOL_VERSION, "requestId": "r1", "command": "hello"},
            {"protocolVersion": PROTOCOL_VERSION, "requestId": "r2", "command": "shutdown"},
        ]
        payload = "".join(json.dumps(item) + "\n" for item in messages)
        env = os.environ.copy()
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
        self.assertIn("capabilities", events[0])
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
