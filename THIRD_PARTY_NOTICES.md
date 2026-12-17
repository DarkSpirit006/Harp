# Third-party components and release notices

This is a starting inventory for the current source tree, not a complete release SBOM. The checked-in Linux runner is based on the official Flutter 3.50.3 template. A CI workflow is configured to build an explicitly UI-only Debian preview, but no artifact has been built in this workspace. No engine runtime or FFmpeg build is included. Before any distribution, generate and review a release-specific SBOM/notices from the exact resolved packages and native binaries included in that artifact.

| Component currently referenced | Version/source | License/provenance status |
|---|---|---|
| Flutter SDK and Flutter engine | Flutter 3.50.3 is the current CI pin in `.github/workflows/flutter.yml` | Flutter project uses BSD-3-Clause; verify and include the exact generated Flutter/Dart/native transitive notices for each release build. No Flutter license bundle has been generated in this tool environment. |
| Linux runner template | `flutter/flutter` tag `3.50.3`, `packages/flutter_tools/templates/app/linux.tmpl` | Flutter template source, BSD-3-Clause; recorded in `apps/app/linux/README.md`. The exact Flutter SDK and engine notices are still required for an artifact.
| `flutter_lints` | `^4.0.0` in `apps/app/pubspec.yaml`; no lockfile | Version is a range, not a resolved release. Resolve and inventory before shipping. |
| yt-dlp | `2026.12.12` in `engines/desktop_worker/requirements.txt` | Upstream tag metadata declares Unlicense. Installed for a local development integration test from PyPI; no wheel hash, packaged runtime, or release SBOM is recorded. |
| yt-dlp-ejs | `0.9.0` in `engines/desktop_worker/requirements.txt` | Exact version matches yt-dlp's tagged dependency metadata and was installed for local testing. Its license/provenance and transitive contents still need review before redistribution; no wheel hash or release SBOM is recorded. |
| Deno, FFmpeg, FFprobe | Not selected or included | No version, binary, source provenance, build flags, hashes, signature, or redistribution review exists. Do not infer permission to redistribute. |

## Release conditions

- Add exact direct and transitive versions, SPDX identifiers, source revision/archive, binary digest, build configuration, verification evidence, and license text for every included component.
- Generate Flutter's resolved notices (for example, from the exact Flutter build output) and inspect native libraries and transitive licenses, rather than treating pubspec direct dependencies as the full inventory.
- For FFmpeg, record actual configure flags and linked libraries. Do not enable GPL or nonfree components without a separate licensing decision; a build with `--enable-nonfree` must not be redistributed.
- GPL-3.0-or-later is only a conditional Harp licensing intention pending rights-holder verification. Do not add a canonical notice or distribute until rights and third-party terms are cleared.
