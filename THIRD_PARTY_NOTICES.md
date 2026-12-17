# Third-party components and release notices

This is a starting inventory for the current source tree, not a complete release SBOM. The checked-in Linux runner is based on the official Flutter 3.50.3 template. The CI workflow attempts a Linux Flutter release build for validation but does not package or upload an artifact. No engine runtime is included. A temporary FFmpeg/FFprobe build was created outside the repository for a local fixture test only. Before any distribution, generate and review a release-specific SBOM/notices from the exact resolved packages and native binaries included in that artifact.

| Component currently referenced | Version/source | License/provenance status |
|---|---|---|
| Flutter SDK and Flutter engine | Flutter 3.50.3 is the current CI pin in `.github/workflows/flutter.yml` | Flutter project uses BSD-3-Clause; verify and include the exact generated Flutter/Dart/native transitive notices for each release build. No Flutter license bundle has been generated in this tool environment. |
| Linux runner template | `flutter/flutter` tag `3.50.3`, `packages/flutter_tools/templates/app/linux.tmpl` | Flutter template source, BSD-3-Clause; recorded in `apps/app/linux/README.md`. The exact Flutter SDK and engine notices are still required for an artifact.
| `flutter_lints` | `^4.0.0` in `apps/app/pubspec.yaml`; no lockfile | Version is a range, not a resolved release. Resolve and inventory before shipping. |
| yt-dlp | `2026.12.12`; candidate lock in `engines/desktop_worker/requirements-linux-x64.lock` | PyPI wheel SHA-256 is pinned and hash-locked installation succeeded for a local integration test. PyPI reports Unlicense. Not packaged; release SBOM/review remains required. |
| yt-dlp-ejs | `0.9.0`; candidate lock in `engines/desktop_worker/requirements-linux-x64.lock` | Exact version matches yt-dlp's tagged dependency metadata; PyPI wheel SHA-256 is pinned and hash-locked installation succeeded for local testing. PyPI reports `Unlicense AND MIT AND ISC`. Not packaged; review all component notices before redistribution. |
| Deno | Pinned candidate `2.9.8` in `packaging/linux/linux-x64-runtime-inputs.lock.json` | The v2.9.8 source tag's `LICENSE.md` is MIT and GitHub's release API provides a SHA-256 digest. The 41.9 MB binary could not be downloaded here because release-asset redirects are outside the allowed hosts; its digest was not independently verified and the binary's complete bundled-component notices were not inspected. Not bundled. |
| FFmpeg / FFprobe | Temporary local test build from FFmpeg `n9.0.3` at `76c070aa057b590b75343e848f8b98b03c496572`; configure flags and output digests are in `packaging/linux/linux-x64-runtime-inputs.lock.json` | Built outside the repository on Debian 12 with GPL, nonfree and version3 disabled; `ffmpeg -L` reported LGPL-2.1-or-later and `ldd` showed libc/libm. Generated WAV→FLAC and FFprobe checks passed. The binaries are not included in Harp and are not distribution-cleared. The complete LGPL notice and corresponding source must accompany any future binary package. |

## Release conditions

- Add exact direct and transitive versions, SPDX identifiers, source revision/archive, binary digest, build configuration, verification evidence, and license text for every included component.
- Generate Flutter's resolved notices (for example, from the exact Flutter build output) and inspect native libraries and transitive licenses, rather than treating pubspec direct dependencies as the full inventory.
- For FFmpeg, record actual configure flags and linked libraries. Do not enable GPL or nonfree components without a separate licensing decision; a build with `--enable-nonfree` must not be redistributed.
- GPL-3.0-or-later is only a conditional Harp licensing intention pending rights-holder verification. Do not add a canonical notice or distribute until rights and third-party terms are cleared.
