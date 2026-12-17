# Verification and platform gates

**Checked:** 17 December 2026 (UTC) against the current checkout at `2b8a818c48667825ca230572d87e6f890b71cb8a`.
This is an implementation/audit note, not legal advice or a shipping claim. Upstream links should be rechecked before selecting release artifacts.

## Checkout and tool baseline

- The worktree was clean at the beginning of this turn. The current branch was `arena/82e5ad17-harp`.
- At the original audit point the tree had no checked-in runners. This turn added a Linux runner based on Flutter 3.50.3's official template and a UI-only Debian packaging script. Windows/macOS/Android runners, Kotlin bridge, database, private engine resources, and a complete release package are still absent.
- `python3` is 3.11.2 on Debian 12 x86_64. GCC/G++, `make`, and `dpkg-deb` are available; Flutter/Dart, Android SDK/ADB, Java, CMake/Ninja/Clang, FFmpeg/FFprobe, and Deno are not. Node exists globally but is not used as an engine. No Flutter format/analyze/widget test or Flutter/native platform build was run locally.
- Before changes, `python3 -m unittest discover -s engines/desktop_worker/tests -v` passed all 10 tests and `python3 -m py_compile engines/desktop_worker/worker.py` succeeded.
- At turn start, the app had an in-memory `ChangeNotifier` queue, no explicit analyze/review path, and trusted the worker's `completed` event. The Python process adapter still uses environment/PATH and development working-directory discovery. This turn adds attempt/session/sequence checks and a controller recheck of a worker-reported basename. The worker now stages, checks a readable non-empty regular file, and collision-safely publishes before `completed`; this is basic file validation only, not FFprobe/media validation. No real yt-dlp download was run.
- `material_ui` was the only application dependency beyond Flutter and its APIs were only used as the general Flutter Material UI toolkit. The app now imports `package:flutter/material.dart` directly instead.
- The bundled `harp_seal_icon.png` was first added in the inspected commit, with no attribution/source/license metadata in the repository history or files. Its origin/license cannot be established from this checkout; it has been removed and replaced with a small custom vector mark. Product name/trademark clearance remains unperformed.
- GPL-3.0-or-later remains a conditional project-license intention, not a verified license grant. GitHub's contributor endpoint lists `DarkSpirit006` as the sole listed contributor (four contributions at check time), matching the only visible commit author, but neither establishes copyright title nor clears imported/generated code. No canonical Harp license or copyright notice should be added and no artifact should be distributed until the rights-holder confirms authority over all Harp-owned code. No third-party binary terms are cleared by this intended license.

## Upstream checks relevant to selection

- GitHub's latest-release API still reports official yt-dlp `2026.12.12` (tag commit `86991dfea6bcfd83eb25c29579026f60460aed13`). Its pinned `pyproject.toml` states Python `>=3.11`, Unlicense, exact `yt-dlp-ejs==0.9.0`, and optional Deno pin `2.9.8`; this is evidence for a possible compatible pin only, not a tested Harp bundle. The release page notes PyInstaller executables include additional licensed code.
- The latest `python-build-standalone` release is `20261215`, with CPython 3.11.18 Linux x86_64 `install_only` archive listed. Upstream documents per-archive `PYTHON.json` license metadata and warns that Python distributions contain licenses for their linked/dependent libraries. No archive was downloaded, unpacked, license metadata audited, or ABI/shared-library tested; no distribution is selected. Its project license is MPL-2.0, but the exact archive's component metadata is authoritative for redistribution review.
- yt-dlp's EJS guide says full YouTube support uses an external JS runtime plus EJS. Deno is recommended and enabled by default, Node and QuickJS are supported, and Bun is deprecated. For a packaged build, Harp must set explicit private executable paths and bundle a tested, immutable compatible set; it must not rely on ambient PATH or runtime downloads.
- The youtubedl-android releases page still marks 0.18.1 as a pre-release; the GitHub latest-stable-release endpoint returns 404 (no non-prerelease release reported). The corresponding repository license is GPL-3.0. Its README says Python 3.8 is bundled, below yt-dlp's 3.11 minimum. Its ABI list and 0.18.0 release note about 16 KB pages do not establish compatibility for the 0.18.1 pre-release, all native assets, or Harp. No Android engine dependency is added. Integration remains blocked pending explicit legal review and tested runtime provenance/compatibility.
- Android's official UIDT documentation describes Android 14/API 34 user-initiated transfer jobs for user-started long transfers and requires system-owned lifecycle/notification handling. The current Android 16 KB page-size guide states that 64-bit Android 15+ apps using native libraries must be verified for 16 KB compatibility. Neither requirement is implemented here.
- FFmpeg's licensing page describes a primarily LGPL project whose effective license obligations change when GPL components are enabled, and says builds with `--enable-nonfree` are not redistributable. No FFmpeg binary/build is selected or redistributed here.
- Flutter's support matrix is a framework matrix, not evidence that Harp's runtime payloads or packaging work on those systems. No platform is currently verified as a Harp downloader.
- Apple App Review Guidelines section 2.5.2 restricts downloaded/executed code that adds or changes app functionality, and section 5.2.3 specifically addresses unauthorized media downloading. iOS remains outside initial scope; revisit only with platform/legal review and a substantially reduced compliant feature scope.

## Implementation targeting decision

Use **Linux x64 as the first desktop engineering spike**, not a supported release target. It is the available CI host and allows the first private-runtime/process/output-validation experiment to be built and inspected before expanding to packaging on other operating systems. Before claiming even a Linux development downloader, check in a real runner, pin/provenance the complete private runtime set, test against a licensed local fixture, and prove completion only after output verification. Choose and test an explicit distribution baseline (including GTK/glibc) before publishing a package. Windows x64, macOS arm64, Android arm64, and all other architectures remain planned or conditional, not supported claims.

## Current blockers

1. GPL-3.0-or-later is only a conditional license intention. Rights/title for all source must be confirmed before adding a canonical license notice or distributing any artifact; third-party redistribution obligations also require qualified review.
2. No Flutter/Dart/Android toolchain in this workspace, so all Flutter and native changes require CI/device validation elsewhere.
3. No tested private CPython, yt-dlp/EJS, Deno, or FFmpeg/FFprobe asset set or hashes/provenance manifest.
4. A checked-in Linux runner and UI-only Debian packaging workflow now exist. The packaged worker/private runtime, media review UI, SQLite repository, FFprobe validation, clean-machine integration, and real-media test remain absent.
5. Android engine release/runtime compatibility and GPL-3.0 distribution approval are unresolved.
6. A local-only source does not fully prevent SSRF: yt-dlp extractors can follow redirects and make additional requests. Existing basic URL checks are not a complete defense.

## References checked

- [yt-dlp 2026.12.12 release](https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12)
- [yt-dlp tag pyproject.toml](https://github.com/yt-dlp/yt-dlp/blob/86991dfea6bcfd83eb25c29579026f60460aed13/pyproject.toml)
- [yt-dlp EJS documentation](https://github.com/yt-dlp/yt-dlp/wiki/EJS)
- [youtubedl-android releases](https://github.com/yausername/youtubedl-android/releases)
- [youtubedl-android tagged license](https://github.com/yausername/youtubedl-android/blob/d725d5c9a18c3a99a13ee0308bf78275dc310760/LICENSE)
- [Android UIDT jobs](https://developer.android.com/develop/background-work/background-tasks/uidt)
- [Android 16 KB page sizes](https://developer.android.com/guide/practices/page-sizes)
- [Flutter supported platforms](https://docs.flutter.dev/reference/supported-platforms)
- [python-build-standalone releases](https://github.com/astral-sh/python-build-standalone/releases) and [running/license metadata guidance](https://github.com/astral-sh/python-build-standalone/blob/main/docs/running.rst)
- [FFmpeg legal considerations](https://ffmpeg.org/legal.html)
- [Flutter Linux packaging/building](https://docs.flutter.dev/platform-integration/linux/building)
- [Android shared media storage](https://developer.android.com/training/data-storage/shared/media)
- [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
