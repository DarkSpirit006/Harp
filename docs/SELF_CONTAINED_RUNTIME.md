# Harp — self-contained runtime and distribution design

**Status:** Packaging architecture baseline  
**Requirement:** Users must not install engine dependencies separately.

## 1. Definition of self-contained

A normal Harp installation must include, or install as a verified first-run component pack, every runtime required for the advertised capabilities. The user must not need to manage Python, pip, yt-dlp, FFmpeg, Deno, Node, yt-dlp-ejs, or aria2 manually.

A release build must never silently invoke a system installation. A developer override is acceptable only in an explicit development mode.

The UI and engine runtime are separate updateable layers, but ship together by default. An optional smaller app-only package is not the default product experience.

## 2. Desktop component set

### Required for the baseline downloader

- Private CPython runtime, built for the target OS and CPU architecture.
- Pinned yt-dlp Python package and its declared runtime dependencies.
- Matching `yt-dlp-ejs` component required for supported JavaScript challenges.
- A supported JavaScript runtime (Deno is a candidate; Node may be evaluated per target).
- A pinned FFmpeg and FFprobe pair for merging, remuxing, audio extraction, and media processing.
- Harp desktop worker and protocol metadata.

### Optional

- aria2, after measurable performance benefit, compatibility coverage, binary provenance, and redistribution license review.
- Additional codecs or tools only when a feature requires them and their license/provenance is documented.

Do not bundle both Deno and Node by default unless a tested compatibility case requires both. Choose a minimal supported runtime set per release, and declare its capabilities.

## 3. Packaging build strategy

Build artifacts in CI, not on the user's machine.

For each OS/architecture:

1. Start from a clean pinned build image/toolchain.
2. Download source or upstream release assets from official projects.
3. Verify upstream signatures/checksums where provided.
4. Build native components from reproducible/pinned recipes where feasible.
5. Install Python packages into a private runtime prefix; do not invoke pip at runtime.
6. Run an offline import check and component version check.
7. Run yt-dlp self-check/diagnostics and a local fixture download.
8. Run FFmpeg/FFprobe smoke tests and an encode/remux fixture.
9. Verify all executable/library architectures and dynamic dependencies.
10. Generate a machine-readable runtime manifest with versions, hashes, source URLs, license IDs, and build workflow/run provenance.
11. Generate a software bill of materials (SBOM) and third-party notices.
12. Package with app assets and sign/notarize the final application artifact where required.

The release job must fail when a required component is missing, mismatched, unsigned where signature is required, or not covered by the license inventory.

## 4. Runtime layout by platform

Treat the following as logical layout guidance; the implementation must use platform-native application bundle rules.

### Windows

- App binaries and immutable packaged resources live under the installation directory.
- Private runtime can be staged beside the app or in a versioned application resource directory.
- Writable updates and caches belong under the user's Local AppData / Roaming AppData directories, not under Program Files.
- Resolve the packaged Python executable by an absolute path.
- Never depend on current working directory or global PATH.
- Installer must include all files needed for a first download on a clean Windows x64 machine.

Example writable layout:

```text
%LOCALAPPDATA%/Harp/
  runtime/
    versions/<engine-version>/
    active.json
    staging/
  cache/
  logs/
%APPDATA%/Harp/
  settings/
  database/
```

### Linux

- Support an explicit initial baseline (for example, an AppImage on a declared glibc baseline plus a tarball).
- AppImage mount locations may be read-only; never write engine updates into the mounted AppImage.
- Store user runtime versions and app data in XDG-compatible user directories.
- Bundle or validate native libraries that are not part of the declared baseline.
- Test real distributions, not just an Ubuntu CI runner.

### macOS

- Package the app in a signed bundle with runtime components in appropriate Resources/Frameworks locations.
- Store updateable runtime versions in the user's Application Support directory.
- Sign nested executables and libraries consistently; notarize the distributed app/DMG.
- Test Apple Silicon and Intel separately while both are supported.
- Do not modify system Python or other user runtimes.

### Android

- Store extracted engine/runtime files in the app's internal files directory.
- Package ABI-specific native libraries in the APK/AAB and keep dynamic library alignment/page-size requirements current.
- Do not use shared/global storage for engine internals.
- Publish completed media via MediaStore or persisted Storage Access Framework URI grants.
- Respect app sandbox, scoped storage, notification permissions, and background execution constraints.
- Android arm64-v8a is the first target. Add armeabi-v7a only after the entire Python/native dependency chain is verified.

## 5. Worker discovery and process policy

Desktop startup should resolve, in order:

1. A verified active Harp runtime selected from the per-user runtime manager.
2. The worker entry point from a packaged resource location.
3. A compatible process launch configuration for the current OS.

Release mode must fail with a guided repair message if the private runtime is missing or corrupt. It must not silently fall back to `python`, `python3`, `yt-dlp`, or globally installed FFmpeg.

Debug mode may support explicit overrides for local development. Report the selected executable path and versions in local diagnostics, but redact user-specific paths in shareable reports if necessary.

The worker should be supervised:
- bounded startup handshake timeout,
- stdout reserved for protocol JSONL,
- stderr drained and redacted,
- process-tree termination on cancellation/shutdown,
- exit monitoring and task reconciliation,
- bounded messages and event backpressure,
- protocol version negotiation.

## 6. Android runtime compatibility gate

Do not assume a currently published Android yt-dlp wrapper is compatible with the current yt-dlp release.

Before choosing the Android implementation, record and test:

- Python interpreter version and supported Android API level.
- yt-dlp version and Python API compatibility.
- EJS version and JavaScript runtime support.
- FFmpeg and optional aria2 versions/build flags.
- ABI coverage: arm64-v8a first; armeabi-v7a only if validated.
- Native dependency alignment and Android 16-KB page-size requirements.
- Application target SDK and foreground/background execution restrictions.
- Scoped-storage output paths and URI publication.
- Cookies, TLS, certificates, proxy support, and redaction.
- License, source availability, update path, and binary provenance.

If an Android wrapper is selected, pin the exact artifact and source revision. Maintain a device test that extracts metadata and downloads a deterministic test fixture after every engine update.

Use Kotlin-owned lifecycle and background execution. Flutter must not be the sole owner of a long-running transfer when the app is backgrounded or the process is reclaimed.

For user-started long transfers, evaluate Android User-Initiated Data Transfer jobs on supported OS versions and define a version-aware fallback. Handle user/system stops and persist state before process exit. Do not claim unlimited background runtime.

## 7. Manifest and verification

Example manifest structure (illustrative only):

```json
{
  "schemaVersion": 1,
  "engineVersion": "1.0.0",
  "target": {
    "os": "windows",
    "architecture": "x64"
  },
  "components": [
    {
      "id": "python",
      "version": "3.x.y",
      "relativePath": "python/python.exe",
      "sha256": "64-lowercase-hex-characters",
      "license": "PSF-2.0",
      "source": "official-upstream-source-or-release",
      "required": true
    }
  ],
  "createdAt": "RFC3339 timestamp",
  "signature": "detached-signature-reference"
}
```

The final implementation should sign the canonical manifest with a release private key and verify the signature against a public key embedded in Harp. SHA-256 verifies byte integrity; a signature establishes authenticity only when the signing key is protected and the verified payload includes the manifest.

Validate:
- schema version,
- supported target triple,
- component IDs and allowed relative paths,
- hashes,
- manifest signature,
- component version constraints,
- executable and library architecture,
- required dependency presence.

Never allow a manifest-controlled path to escape the runtime directory.

## 8. Update activation and rollback

1. Check the configured update channel and compatible target.
2. Download manifest and component archive to a staging directory.
3. Verify manifest signature before trusting component metadata.
4. Verify archive size, path safety, and every file checksum.
5. Extract into a new immutable version directory.
6. Run component self-checks and a local fixture smoke test.
7. Confirm no process is using the current runtime.
8. Atomically switch the active-version pointer.
9. Start the engine and confirm health.
10. On failure, restore the previous pointer and retain diagnostic state.
11. Prune old versions only after a successful activation and a defined retention period.

Do not overwrite files in place. Do not perform runtime updates while downloads are active. App updates and engine updates are distinct operations, each with its own compatibility and rollback process.

## 9. License and provenance inventory

Maintain a generated table for each platform/architecture release:

| Field | Required |
|---|---|
| Component and version | Yes |
| Upstream source/release URL | Yes |
| Exact source commit/build recipe | For compiled components |
| OS and architecture | Yes |
| Binary SHA-256 | Yes |
| License identifier and included license text | Yes |
| Notices/source offer/source bundle obligations | As applicable |
| Build workflow/run ID | Yes |
| Signature/checksum verification result | Yes |
| Enabled FFmpeg configure flags and linked libraries | Yes |

FFmpeg licensing depends on the enabled configuration and linked components. Review the exact binary, not just the FFmpeg project name. Apply the same component-level review to Python packages, native libraries, the JS runtime, aria2, and Android engine wrappers.

## 10. CI artifact matrix

Initial matrix:

| OS | Architecture | Runtime build | Package smoke test |
|---|---|---|---|
| Windows | x64 | Required | Required |
| Android | arm64-v8a | Required | Required on emulator/device |
| Linux | x64 | Required | Required on declared baseline |
| macOS | arm64 | Required | Required |
| macOS | x64 | Conditional while supported | Required |
| Linux | arm64 | Later | Required before release |
| Windows | arm64 | Later | Required before release |
| Android | armeabi-v7a | Optional | Required before claiming support |

Keep Flutter analyze/widget tests, Python unit tests, protocol integration tests, and packaged-runtime smoke tests as distinct CI gates.

## 11. Release gate

A release is not self-contained until it installs on a clean machine with no engine dependencies preinstalled, starts without a developer environment, successfully inspects a test URL, downloads a deterministic fixture, verifies/publishes the output, and performs a runtime repair/update rollback test.
