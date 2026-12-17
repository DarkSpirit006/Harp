"""Local-only integration test using a real yt-dlp install and generated fixture media.

This test does not contact a public media service. It deliberately invokes the
worker adapter directly because the product URL validator rejects loopback IPs;
the deterministic local fixture is an explicit test-only exception.
"""
from __future__ import annotations

import functools
import importlib.util
import os
import sys
import tempfile
import threading
import unittest
import wave
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from unittest.mock import patch

if importlib.util.find_spec("yt_dlp") is None:
    raise unittest.SkipTest("requires the pinned yt-dlp development dependency")

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from worker import Worker  # noqa: E402


class QuietFixtureHandler(SimpleHTTPRequestHandler):
    def log_message(self, format: str, *args) -> None:
        pass


class RecordingWorker(Worker):
    def __init__(self) -> None:
        super().__init__()
        self.events: list[dict] = []

    def emit(self, event_type: str, request_id: str, task_id: str | None = None,
             *, sequence: int | None = None, **payload) -> None:
        self.events.append({
            "type": event_type,
            "requestId": request_id,
            "taskId": task_id,
            "sequence": sequence,
            **payload,
        })


class LocalEngineIntegrationTests(unittest.TestCase):
    def test_real_ytdlp_download_stages_verifies_and_publishes_local_fixture(self) -> None:
        ffprobe_path = Worker._configured_tool("HARP_FFPROBE_PATH")
        if ffprobe_path is None:
            self.skipTest("requires an explicitly configured FFprobe executable")
        with tempfile.TemporaryDirectory() as fixture_dir, tempfile.TemporaryDirectory() as output_dir:
            source = Path(fixture_dir, "authorized.wav")
            with wave.open(str(source), "wb") as media:
                media.setnchannels(1)
                media.setsampwidth(2)
                media.setframerate(8000)
                media.writeframes(b"\x00\x00" * 1600)

            handler = functools.partial(QuietFixtureHandler, directory=fixture_dir)
            server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
            server_thread = threading.Thread(target=server.serve_forever, daemon=True)
            server_thread.start()
            worker = RecordingWorker()
            worker._tasks["task-local"] = {
                "requestId": "request-local",
                "attemptId": "attempt-local",
                "cancel": threading.Event(),
                "sequence": 0,
                "finished": False,
                "operation": "download",
                "lastProgressAt": 0.0,
            }
            options = {
                "operation": "download",
                "mode": "video",
                "outputDirectory": output_dir,
                "taskId": "task-local",
                "attemptId": "attempt-local",
                "formatId": None,
                "audioFormat": "mp3",
                "ffmpegPath": None,
            }
            try:
                fixture_url = f"http://127.0.0.1:{server.server_port}/authorized.wav"
                with patch.dict(os.environ, {"NO_PROXY": "*", "no_proxy": "*", "HARP_DENO_PATH": ""}):
                    worker._run_task("task-local", fixture_url, options)
            finally:
                worker.close()
                server.shutdown()
                server.server_close()
                server_thread.join(timeout=2)

            self.assertEqual(worker.events[-1]["type"], "completed")
            completed = worker.events[-1]
            self.assertTrue(completed["verified"])
            self.assertEqual(completed["attemptId"], "attempt-local")
            self.assertEqual(completed["engineSessionId"], worker.engine_session_id)
            self.assertGreater(completed["outputBytes"], 0)
            published = Path(output_dir, completed["outputFileName"])
            self.assertEqual(published.read_bytes(), source.read_bytes())
            self.assertFalse(Path(output_dir, ".harp-staging").exists())
            task_events = [event for event in worker.events if event.get("taskId") == "task-local"]
            sequences = [event["sequence"] for event in task_events]
            self.assertEqual(sequences, sorted(set(sequences)))
            self.assertEqual(
                [event.get("stage") for event in task_events if event["type"] == "stage"],
                ["extracting", "downloading", "processing", "verifying", "publishing"],
            )


if __name__ == "__main__":
    unittest.main()
