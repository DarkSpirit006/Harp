# Harp

**Harp** is the provisional name for a local-first media downloader. Name and trademark clearance have not been performed; the name may change before release.

> **Early prototype — not a finished downloader.** The repository contains a Flutter UI scaffold and a Python desktop-worker foundation. The Windows/Linux/macOS/Android runners are generated locally with Flutter and are not included in this source snapshot. The Android native download adapter, durable queue/history, packaging, release signing, and real-source end-to-end testing are not implemented. Use only media you are authorized to access and download.

## Revamp

The cross-platform redesign and self-contained runtime work is tracked in [issue #1](https://github.com/DarkSpirit006/Harp/issues/1) and the [revamp branch](https://github.com/DarkSpirit006/Harp/tree/revamp/self-contained-cross-platform).

- [Implementation plan and architecture](docs/REVAMP_IMPLEMENTATION_PLAN.md)
- [Product UI specification](docs/PRODUCT_UI_SPEC.md)
- [Self-contained runtime and distribution design](docs/SELF_CONTAINED_RUNTIME.md)
- [Engineering agent instructions](AGENTS.md)

The target is a modern Flutter application for Windows, Linux, macOS, and Android. Desktop releases will bundle a private Python/yt-dlp runtime, JavaScript support, and FFmpeg. Android will use a native Kotlin engine and platform-owned background execution. These are targets, not completed features.

## What is in this repository

- `apps/app/` — responsive Flutter UI (queue, history, settings), desktop worker client, and the supplied Harp seal-download icon asset.
- `engines/desktop_worker/` — versioned JSON-lines Python worker with an optional yt-dlp adapter.
- `media-downloader-technical-spec.md` — research baseline, architecture, risks, and roadmap.
- `docs/` — revamp product, UI, runtime, and implementation specifications.
- `.github/workflows/` — Python worker tests and Flutter build checks.

The Flutter app is a prototype UI, not evidence of feature parity with Seal or any other downloader. The project does not copy Seal source or branding.

## Requirements

- Flutter **3.50.3** with Dart **3.14.3** for the pinned CI baseline. The app package declares Dart 3.13+ to satisfy the standalone `material_ui` dependency.
- Python 3.11+ for desktop engine tasks.
- Windows desktop development: Visual Studio 2022 with the **Desktop development with C++** workload and Windows SDK.
- Linux desktop development: GTK 3 development libraries, CMake, Ninja, and a C++ toolchain.
- macOS desktop development: Xcode command-line tools and a supported macOS host.
- Android UI build: Android Studio/SDK and an Android device or emulator. The native Android download engine is not implemented.

## First-time setup

Clone or extract the repository, then create the Flutter platform runners from the app directory. For Windows:

```powershell
cd apps\app
flutter create --platforms=windows --project-name local_media_downloader .
flutter pub get
flutter devices
flutter run -d windows
```

For multiple targets, generate the runners you intend to build:

```powershell
flutter create --platforms=android,windows,linux,macos --project-name local_media_downloader .
```

Run `flutter create` from `apps/app`, not the repository root. Keep `lib/` and `pubspec.yaml`; Flutter creates the platform-specific runner folders. Platform runner files such as `windows/`, `linux/`, `macos/`, and `android/` should be committed once generated for the targets the project supports.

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

Some sites require a JavaScript runtime and the matching `yt-dlp-ejs` component; audio extraction and some merges require FFmpeg. Those runtime assets are not bundled or verified by this prototype. The worker only supports a limited set of operations and does not yet provide durable recovery or verified completion.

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

CI runs Python worker tests and Flutter analysis/build checks. CI success is not a substitute for testing on physical Android devices or validating real media downloads.

## Current limitations

- The desktop app communicates with the Python worker; the worker package and optional FFmpeg/JS runtime are not bundled.
- Android currently has UI only. A Kotlin/Pigeon engine adapter, background-job integration, notifications, and MediaStore/SAF publishing are still required for downloads.
- Queue and history are in memory only. No SQLite persistence, installer, update flow, signing, or notarization is included.
- Pause/resume is not implemented by the desktop worker. A successful yt-dlp process exit is not independent file verification.
- Site support varies with yt-dlp, authentication, extractor changes, and source policy. No site is guaranteed.

See [the technical specification](media-downloader-technical-spec.md), [revamp plan](docs/REVAMP_IMPLEMENTATION_PLAN.md), and [contribution guide](CONTRIBUTING.md) before making changes.

## Publish the source to GitHub

Create an empty repository on GitHub first; this workspace cannot publish or push to your account. Then, from the extracted repository root (the folder containing this README), initialize and push the local Git history:

```sh
git init -b main
git add .
git status --short
git commit -m "Initial Harp scaffold"
git remote add origin https://github.com/<YOUR-USERNAME>/<YOUR-REPO>.git
git push -u origin main
```

Review `git status` before committing. Do not add signing keys, `.env` files, credentials, private URLs, generated build output, or personal logs. Commit platform runner folders (such as `apps/app/windows/`) for platforms you intend to support; this source archive omits generated runner folders, and CI generates them for its checks. Decide on a license before presenting the repository as open source.

## License status

**No project license has been selected yet.** Until one is added, GitHub's default copyright rules apply; do not assume the code is open source or reuse it. Exact engine/runtime redistribution obligations need a component-by-component legal review before release.
