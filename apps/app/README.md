# Harp — Linux desktop implementation slice

Harp is a provisional product name; trademark clearance has not been performed. This checkout contains an original Flutter UI, typed media/engine models, a Linux runner and a Python worker foundation. The URL path now follows analyze → review discovered formats → enqueue → observe → verify/publish. Only DRM-free, single-file video formats are exposed; playlists are rejected with an explicit explanation. Audio, separate-stream merging, subtitles, pause/resume and Android downloads are not offered.

There is **no private Linux engine bundle** or complete downloader artifact in this checkout. Release mode looks only for the private runtime under `bundle/data/engine/linux-x64` and fails closed when components or the engine manifest are absent. It never discovers Python, yt-dlp, Deno, FFmpeg or FFprobe from PATH/cwd. The repository currently lacks the private runtime builder, binary license/provenance review, a verified Flutter release build, and a native destination-folder picker. The destination is currently entered as an absolute path.

## Explicit development-only override

The developer adapter is enabled only in a non-release Flutter build compiled with `--dart-define=HARP_DEVELOPER_ENGINE=true`. It additionally requires absolute `MEDIA_WORKER_PYTHON` and `MEDIA_WORKER_SCRIPT` paths. From the repository root on Linux:

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r engines/desktop_worker/requirements.txt
export MEDIA_WORKER_PYTHON="$PWD/.venv/bin/python"
export MEDIA_WORKER_SCRIPT="$PWD/engines/desktop_worker/worker.py"
export HARP_FFPROBE_PATH="/absolute/path/to/ffprobe"
# Optional site-specific runtime/post-processing tools, explicit paths only:
export HARP_DENO_PATH="/absolute/path/to/deno"
export HARP_FFMPEG_PATH="/absolute/path/to/ffmpeg"
cd apps/app
flutter run -d linux --dart-define=HARP_DEVELOPER_ENGINE=true
```

The UI leaves download enqueue disabled unless the worker reports an installed yt-dlp and explicit FFprobe media verifier. Tests may call adapter internals directly against generated loopback fixtures; the production URL validator still rejects local and private targets. That guard is not a complete SSRF defense against DNS rebinding, redirects or extractor-made requests.

## Engine and state

`lib/domain/engine_contract.dart` defines typed media, format, task, progress, event, capability, diagnostic and error models. `lib/domain/download_state_machine.dart` rejects stale identity/sequence events and illegal phase transitions; completion requires publication. `DownloadController` now uses these transitions for task updates and has a typed metadata/format review path. The worker reports extraction, transfer, processing, verification and publication stages, and verifies an audio/video stream using the explicitly configured FFprobe before publishing/completing when used through the protocol.

Queue and history remain **session-only** and clear when the app exits. No SQLite schema/migrations, intent-before-start persistence or restart recovery exists. The in-memory controller is not a durable download manager.

## Diagnostics and limitations

Settings reports the worker's Python, yt-dlp, yt-dlp-ejs, Deno, FFmpeg and FFprobe versions/configuration where available. It does not display raw engine stderr or source URLs. The current package scripts/workflows do not assemble the private runtime and do not upload a package artifact. Flutter/Dart checks and a release build must pass before any Linux artifact can be considered; no project or third-party distribution clearance is asserted.

The previously supplied seal-download PNG had no source/license attribution in repository history and remains removed. The small replacement brand mark is original. No Harp LICENSE/COPYRIGHT file is included because authority to license all Harp-owned code remains unresolved.
