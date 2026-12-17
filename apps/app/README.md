# Harp — Flutter application scaffold

Harp is the provisional product name; name and trademark clearance have not been performed. This is the first Flutter UI slice for the local media downloader. It contains a responsive queue/history/settings shell, the supplied seal-download image as the in-app brand mark, and a desktop development client for the Python worker. The native Android plugin, durable SQLite repository, platform file picker, update flow, and release runners are not implemented yet.

## Prerequisites

- Flutter 3.50.3 for the CI baseline (the app requires Flutter 3.47+ for the standalone `material_ui` package).
- Python 3.11+ for the desktop worker.
- Optional yt-dlp installed in the Python environment selected for the worker. A supported JavaScript runtime / matching EJS package may be necessary for some sites; FFmpeg is required for audio extraction and some merge operations.

The app searches for `engines/desktop_worker/worker.py` from the repository root or from the current directory. From the repository root, install the pinned worker dependency in a virtual environment and export its interpreter before starting Flutter:

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r engines/desktop_worker/requirements.txt
export MEDIA_WORKER_PYTHON="$PWD/.venv/bin/python"
cd apps/app
flutter pub get
flutter run -d <desktop-device>
```

For a packaged/development layout that differs, set:

- `MEDIA_WORKER_SCRIPT` to the worker's absolute path.
- `MEDIA_WORKER_PYTHON` to the Python executable name or absolute path.

The current Flutter desktop adapter starts Python directly with an argument vector; it does not use a shell. Android shows the UI but cannot start downloads until a Kotlin/Pigeon engine adapter and Android platform runner are added. This scaffold has not been compiled in this workspace because Flutter/Dart are not installed.

## Current behavior and limits

- The worker connection is attempted when the app opens; the Queue page can retry it.
- Video/audio requests are passed through the JSON-lines protocol to the local worker.
- Task/history state is only in memory and is lost when the app exits.
- “Engine done” is not final verification; the output path/file still needs independent verification.
- No real media download has been tested here. Use only media you are authorized to access and download.
