# Harp — Flutter application scaffold

Harp is the provisional product name; name and trademark clearance have not been performed. This is an early Flutter UI slice with a responsive queue/history/settings shell, an original vector Harp mark, typed domain models/state machine, and a Linux desktop runner. The Linux package workflow is UI-preview only; no private engine is included. The Android plugin, SQLite repository, platform file picker, release update flow, and Windows/macOS/Android runners are not implemented.

## Prerequisites

- Flutter 3.50.3 for the CI baseline (the UI uses Flutter's built-in Material library).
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

## Engine contract foundation

`lib/domain/engine_contract.dart` defines normalized media, request, event, capability, diagnostic, and error types without exposing yt-dlp arguments or stream URLs. `lib/domain/download_state_machine.dart` rejects stale task/attempt/session events and illegal transitions; terminal completion requires publication. The desktop worker and controller now carry attempt/session/sequence identifiers and the controller rechecks a worker-reported output file. The typed engine contract is not yet the controller's source of truth, and there is no durable storage, FFprobe validation, or real-engine end-to-end evidence.

The previously supplied seal-download PNG had no source or license attribution in repository history or accompanying files, so it was removed rather than redistributed. The replacement mark is a small custom Flutter vector drawing.

## Current behavior and limits

- The worker connection is attempted when the app opens; the Queue page can retry it. The CI Linux Debian package deliberately omits the worker and shows the engine unavailable.
- The development client passes requests through the JSON-lines protocol. Audio extraction and combined formats are disabled unless an explicit executable is configured through `HARP_FFMPEG_PATH`; the release-preview has no FFmpeg.
- Task/history state is only in memory and is lost when the app exits.
- For development-worker downloads, yt-dlp writes to a per-attempt staging directory; the worker checks for a readable, non-empty regular file, publishes it with an exclusive collision-safe name, and only then emits `completed`. The Flutter controller rechecks the final basename/file. There is no FFprobe/media-stream validation, durable recovery, or real download verification in this environment.
- The development worker is not packaged or self-contained. Do not redistribute it as a supported downloader. Use only media you are authorized to access and download.
