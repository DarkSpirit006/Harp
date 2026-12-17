# Harp

**Harp** is the provisional name for a local-first media downloader. Name and trademark clearance have not been performed; the name may change before release.

> **Early prototype — not a finished downloader.** The repository contains a Flutter UI shell, a checked-in Linux runner, and a Python desktop-worker foundation. No private engine bundle, durable queue/history, Android engine, or release-ready package is included. CI can produce an explicitly UI-only Linux preview package; it is not a supported downloader. Windows/macOS/Android runners and real-source end-to-end tests remain unimplemented. Use only media you are authorized to access and download.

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

### Enable desktop downloads (prototype)

The worker is started by the Flutter app. It needs the pinned Python dependency and `MEDIA_WORKER_PYTHON` set in the same terminal session used to run Flutter. From the repository root in PowerShell:

```powershell
py -3.11 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r .\engines\desktop_worker\requirements.txt
$env:MEDIA_WORKER_PYTHON = (Resolve-Path .\.venv\Scripts\python.exe).Path
cd .\apps\app
flutter pub get
flutter run -d windows
```

For macOS/Linux, from the repository root:

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r engines/desktop_worker/requirements.txt
export MEDIA_WORKER_PYTHON="$PWD/.venv/bin/python"
cd apps/app
flutter pub get
flutter run -d linux # or macos, on the relevant host
```

Some sites require a JavaScript runtime and the matching `yt-dlp-ejs` component; audio extraction and merged formats require an explicitly configured FFmpeg executable. Those runtime assets are not bundled or verified by this prototype. The development worker performs only basic output-file validation/publication and has no durable recovery or FFprobe verification.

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

CI runs Python worker tests, Flutter analysis/widget tests, and builds a Linux x64 **UI-only preview** Debian package. That package does not contain a media engine and is not a downloader release. No Windows/macOS/Android artifact is built.

## Current limitations

- The Linux UI preview does not contain the Python worker/runtime. The development desktop client still relies on cwd/environment/PATH discovery; this is not a production engine integration.
- Android currently has UI only. A Kotlin/Pigeon engine adapter, background-job integration, notifications, and MediaStore/SAF publishing are still required for downloads.
- Queue and history are in memory only. No SQLite persistence, installer, update flow, signing, or notarization is included.
- Pause/resume is unsupported. The desktop worker now requires a readable, non-empty regular file inside staging, publishes with a non-overwriting name, and the controller rechecks the published file; FFprobe/media-specific validation is not implemented and no real engine download has been run here.
- Site support varies with yt-dlp, authentication, extractor changes, and source policy. No site is guaranteed.

See [the technical specification](media-downloader-technical-spec.md) and [contribution guide](CONTRIBUTING.md) before making changes.

## Contributing and source control

Use the repository's existing Git history and branch. Review `git status` before committing. Do not add signing keys, `.env` files, credentials, private URLs, generated build output, or personal logs. Native runners are checked in only when they represent reviewed Harp platform integration; CI must not generate throwaway runners as a substitute for source.

## License status

**Project licensing is unresolved.** GPL-3.0-or-later is the intended license only if the rights-holder can license all Harp-owned code. The repository's contributor listing is not proof of copyright title; do not treat this checkout as having distribution clearance until ownership, imported/generated code, and contributor rights are confirmed. This also does not clear third-party terms or runtime binaries. Review [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and complete release-specific SBOM, notices, source/provenance, and legal review before distributing any artifact.
