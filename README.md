# Harp

**Harp** is the provisional name for a local-first media downloader. Name and trademark clearance have not been performed; the name may change before release.

> **Early prototype — not a finished downloader.** The repository contains a Flutter UI shell, a checked-in Linux runner, and a Python desktop-worker foundation. No private engine bundle, durable queue/history, Android engine, or release-ready package is included. CI is intended to validate Flutter/Linux builds only; it does not publish artifacts. No platform is currently a supported downloader. Windows/macOS/Android runners and public-source end-to-end tests remain unimplemented. Use only media you are authorized to access and download.

## What is in this repository

- `apps/app/` — responsive Flutter UI (queue, history, settings), development desktop-worker client, and a small original vector Harp mark.
- `engines/desktop_worker/` — versioned JSON-lines Python worker with an optional yt-dlp adapter.
- `media-downloader-technical-spec.md` — research baseline, architecture, risks, and roadmap.
- `.github/workflows/` — Python worker tests and Flutter build checks.

The Flutter app is a prototype UI, not evidence of feature parity with Seal or any other downloader. The project does not copy Seal source or branding.

## Requirements

- Flutter **3.50.3** (Dart 3.6+) for the pinned CI baseline. A compatible newer stable version may also work.
- Python 3.11+ for desktop engine tasks.
- Windows desktop development: Visual Studio 2022 with the **Desktop development with C++** workload and Windows SDK.
- Linux desktop development: GTK 3 development libraries, CMake, Ninja, and a C++ toolchain.
- macOS desktop development: Xcode command-line tools and a supported macOS host.
- Android UI build: Android Studio/SDK and an Android device or emulator. The native Android download engine is not implemented.

## First-time setup

The repository currently checks in the Linux runner based on Flutter 3.50.3's official template. From `apps/app` on a Linux host, run:

```sh
flutter pub get
flutter test
flutter run -d linux
```

Windows, macOS, and Android runners/native integrations are not checked in. Do not generate temporary runners in CI to represent those targets as supported; add and review the real project runner/plugin before adding platform build jobs.

### Explicit development worker override

The repository does **not** contain a private Linux engine runtime yet, so normal release builds refuse to select ambient Python or tools. A non-release development build can opt into a conspicuous override with `--dart-define=HARP_DEVELOPER_ENGINE=true`. This is for local debugging only, not a supported downloader build. On Linux, from the repository root:

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r engines/desktop_worker/requirements.txt
export MEDIA_WORKER_PYTHON="$PWD/.venv/bin/python"
export MEDIA_WORKER_SCRIPT="$PWD/engines/desktop_worker/worker.py"
# Set explicit paths only when the tools have been separately reviewed:
export HARP_DENO_PATH="/absolute/path/to/deno"
export HARP_FFMPEG_PATH="/absolute/path/to/ffmpeg"
export HARP_FFPROBE_PATH="/absolute/path/to/ffprobe"
cd apps/app
flutter run -d linux --dart-define=HARP_DEVELOPER_ENGINE=true
```

An explicit FFprobe is required before the development UI enables downloads; without it, analysis may work but enqueue stays disabled. Audio and stream merging are not offered by the UI. It reviews only discovered, DRM-free, single-file video formats. The destination is currently a manually entered absolute path (there is no folder-picker UI). No runtime is bundled, no clean-machine app run has been verified, and in-memory queue/history clear when the app closes.

## Tests and checks

From the repository root:

```sh
python3 -m unittest discover -s engines/desktop_worker/tests -v
```

From `apps/app` after Flutter platform runners have been generated:

```sh
flutter pub get
flutter analyze
flutter build windows # on Windows with the required C++ toolchain
```

CI runs Python worker tests and Flutter analysis/widget tests, then attempts a Linux x64 Flutter UI build for validation only. It does not upload packages or build a downloader artifact. No Windows/macOS/Android artifact is built.

## Current limitations

- The Linux Flutter bundle has no engine runtime. Release mode resolves only the private `data/engine/linux-x64` layout and fails closed if it is missing; it never falls back to global Python or tools. A developer-only override requires the explicit compile-time flag and absolute interpreter/script paths.
- Android currently has UI only. A Kotlin/Pigeon engine adapter, background-job integration, notifications, and MediaStore/SAF publishing are still required for downloads.
- Queue and history are in memory only. No SQLite persistence, installer, update flow, signing, or notarization is included.
- Pause/resume is unsupported. The worker requires explicit FFprobe for protocol downloads, validates that an audio/video stream exists, publishes a non-overwriting file, and the controller rechecks the published file. No private FFprobe bundle or real app download has been verified here.
- Site support varies with yt-dlp, authentication, extractor changes, and source policy. No site is guaranteed.

See [the technical specification](media-downloader-technical-spec.md) and [contribution guide](CONTRIBUTING.md) before making changes.

## Contributing and source control

Use the repository's existing Git history and branch. Review `git status` before committing. Do not add signing keys, `.env` files, credentials, private URLs, generated build output, or personal logs. Native runners are checked in only when they represent reviewed Harp platform integration; CI must not generate throwaway runners as a substitute for source.

## License status

**Project licensing is unresolved.** GPL-3.0-or-later is the intended license only if the rights-holder can license all Harp-owned code. The repository's contributor listing is not proof of copyright title; do not treat this checkout as having distribution clearance until ownership, imported/generated code, and contributor rights are confirmed. This also does not clear third-party terms or runtime binaries. Review [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and complete release-specific SBOM, notices, source/provenance, and legal review before distributing any artifact.
