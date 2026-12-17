# Repository instructions for engineering agents

Harp is a local-first, cross-platform media downloader. The revamp is tracked in [issue #1](https://github.com/DarkSpirit006/Harp/issues/1) and developed on `revamp/self-contained-cross-platform`.

## Product and platform direction

- Keep Flutter/Dart as the shared presentation and application layer.
- Support Windows, Linux, macOS, and Android. Do not claim a target is supported until its packaged engine and a real download have been tested on that target.
- Desktop uses a privately bundled Python/yt-dlp engine supervised by the app.
- Android uses a native Kotlin engine and Android-owned background lifecycle behind a typed Flutter platform interface.
- All runtime dependencies are part of Harp's installer/package or app sandbox. Users must not have to install Python, yt-dlp, FFmpeg, a JavaScript runtime, or aria2 themselves.
- Harp is inspired by product workflows in Seal and Seal Plus. Do not copy their source code, app name, logos, icons, screenshots, or other protected branding. Build an original Harp design.

## Existing code and migration rules

- The current Flutter app is in `apps/app`.
- The current desktop worker and its unit tests are in `engines/desktop_worker`.
- Preserve useful worker behavior and tests when refactoring. Prefer a deliberate migration over replacing working code wholesale.
- The current JSON-lines worker protocol is version 1. Any incompatible change must increment the protocol version, document the change, and update client and worker tests together.
- The current controller is not durable storage. Do not treat its in-memory task list as the database or as crash recovery.
- Dart owns the application database. Engine processes emit typed events and must not write directly to the same SQLite database.
- Do not expose raw yt-dlp CLI arguments or shell command strings as normal user input. Use typed domain requests and a constrained option mapper.

## UI quality bar

- Create a coherent design system: typography, spacing, surface hierarchy, semantic colors, radii, focus states, and motion.
- Desktop layouts should use available width intelligently and support keyboard navigation, drag-and-drop, and compact density.
- Mobile layouts must be touch-friendly and must not reuse a squeezed desktop sidebar.
- Use dark and light themes, respect system preference, and keep contrast accessible.
- Never add controls that look functional but have no implementation. Hide unavailable capabilities or explain their state clearly.
- Report progress and errors honestly. Do not mark a download completed merely because the worker process exited successfully.

## Runtime and security

- Release builds must resolve only Harp's packaged runtime. Do not silently fall back to a system Python, FFmpeg, Deno, Node, or yt-dlp.
- Development overrides may be supported in debug/developer builds, but must be explicit and must not leak into normal releases.
- Pin every runtime component. Record version, source, target OS/architecture, license, checksum, and build provenance.
- Verify downloaded engine packages before activation. Updates must be staged, activated atomically, and rollback-capable.
- Never update a runtime while one of its processes is active.
- Store writable data in platform-appropriate user data locations, not in protected installation directories.
- Treat cookies, authorization headers, proxy credentials, and signed media URLs as secrets. Redact them from logs and error messages. Encrypt stored credentials using platform-backed secure storage.
- URL validation must account for redirects, DNS resolution, private/reserved IP ranges, and DNS rebinding; a hostname-only precheck is not a complete network boundary.
- Do not assume a path is writable on Android. Use app-owned staging plus MediaStore or Storage Access Framework publishing.
- Never promise byte-for-byte pause/resume unless the engine implementation proves it. Cancellation, restart, and server-supported partial continuation are distinct behaviors.

## Quality checks

Run the relevant checks before describing a change as complete:

```sh
python -m py_compile engines/desktop_worker/worker.py
python -m unittest discover -s engines/desktop_worker/tests -v
```

From `apps/app`:

```sh
flutter pub get
flutter analyze
flutter test
```

Also run target-specific builds and integration tests for every platform affected. Record unavailable toolchains or device tests explicitly rather than claiming they passed.

## Dependency and license discipline

- Check current official package documentation before adding or upgrading a dependency.
- Pin compatible versions and commit lockfiles where appropriate.
- Maintain a third-party notices and license inventory for all bundled executables, native libraries, Python packages, and JavaScript runtime components.
- FFmpeg redistribution obligations depend on the exact build configuration. Never assume all FFmpeg builds have identical licensing.
- Do not import Seal/Seal Plus implementation code or youtubedl-android binaries without a documented provenance, compatibility, and license review.
