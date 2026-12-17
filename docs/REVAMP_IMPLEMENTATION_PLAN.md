# Harp revamp — product and engineering plan

**Status:** Architecture baseline  
**Tracking:** [GitHub issue #1](https://github.com/DarkSpirit006/Harp/issues/1)  
**Working branch:** `revamp/self-contained-cross-platform`  
**Product name:** Harp (retain provisionally; perform name/trademark clearance before public release)

## 1. Product vision

Harp is a polished, local-first media downloader for desktop and Android. It combines a simple “paste a link and download” experience with a capable format picker, persistent queue, library, batch tools, and advanced engine controls.

The product takes behavioral inspiration from Seal and Seal Plus without copying their source, branding, or assets. Harp should feel like a first-class desktop application on Windows, Linux, and macOS, while Android receives a purpose-built touch interface and native download lifecycle.

**Core promise:** Install Harp, open it, paste a supported link, select the media and quality, and download. No user-managed Python, yt-dlp, FFmpeg, JavaScript runtime, or global PATH configuration.

Local-first means the app stores its queue, settings, history, and downloaded files locally. Network access is still required to retrieve remote media and check optional updates. There is no account or cloud dependency in the initial product.

## 2. Current repository baseline

The repository currently contains a Flutter scaffold, a Python JSON-lines worker, a small yt-dlp adapter, unit tests, and a technical architecture note.

Known limitations in the current implementation:

- Desktop startup depends on a system Python command or `MEDIA_WORKER_PYTHON`.
- The requirements file pins yt-dlp, but the JavaScript runtime, yt-dlp-ejs, and FFmpeg are not shipped or verified as a complete runtime set.
- Android has UI but no native download adapter.
- The app's controller stores tasks in memory; history is session-only.
- The desktop client locates a source-tree Python script and assumes the current working directory.
- Pause/resume and durable queue recovery are not implemented.
- A worker's `completed` event is not final file verification.
- There is no signed engine update system or production installer matrix.

The current UI should be treated as a prototype to migrate, not a finished product. Preserve its working protocol foundation and test suite where useful.

## 3. Target platforms and release priority

| Priority | Target | Initial release artifact |
|---|---|---|
| P0 | Windows x64 | Signed installer and portable ZIP |
| P0 | Android arm64-v8a | Signed APK; store bundle may be separate |
| P1 | Linux x64 | AppImage and portable tarball |
| P1 | macOS Apple Silicon | Signed and notarized app/DMG |
| P2 | macOS Intel | Signed and notarized app/DMG, while supported by dependencies |
| P2 | Linux ARM64 | Package only after native dependencies and runtime are validated |
| P2 | Windows ARM64 | Package only after runtime and plugin validation |
| P3 | Android armeabi-v7a | Optional; only if the entire engine/native dependency chain remains compatible |

Do not advertise all architectures on day one. Build and test the priority targets first, then extend the matrix.

## 4. Product navigation and screens

### Desktop navigation

1. **Home** — prominent URL composer, clipboard paste, drag-and-drop target, quick mode selection, recent items.
2. **Downloads** — active, queued, processing, completed, failed, and canceled views; search, filters, sorting, task details, retry, cancel, remove, and open-file/folder actions where supported.
3. **Playlists & Batch** — paste multiple links, import newline-delimited text, inspect playlist contents, select entries, and enqueue selected items.
4. **Library** — locally downloaded media with thumbnail/list views, search, filters, metadata, open/share, and reveal-in-folder.
5. **History** — durable records, date/platform/status filters, search, retry/redownload, and clear-history controls.
6. **Tools** — metadata inspector, thumbnail exporter, subtitle downloader, media conversion/remux, and supported metadata export.
7. **Settings** — downloads location, concurrency, file naming, theme, language, engine versions, updates, network, cookies, privacy, diagnostics, and about.

Desktop should have a collapsible sidebar, compact top bar, content max-width, keyboard shortcuts, and a details drawer or inspector. Use native window behavior and sensible minimum sizes.

### Android navigation

Use a compact bottom navigation or navigation rail depending on window size. Prioritize Home, Downloads, Library, and Settings. Tools and History can be nested destinations. Support Android share intents and opened HTTP(S) links. Provide a format-selection bottom sheet or full-screen route with touch-sized controls.

### Visual direction

- Premium, restrained, modern, and original. Avoid copying Seal Plus's gradient or glass effects verbatim.
- Default dark theme: deep neutral surfaces, high-contrast text, one distinctive Harp accent, and limited gradients used only for emphasis.
- Light theme: neutral warm/cool surface system with readable hierarchy.
- Support system theme, explicit light/dark, and accessible contrast.
- Consistent 8-point spacing scale, typography hierarchy, semantic color tokens, 12–20 px card radii, visible focus rings, reduced-motion preference, and responsive breakpoints.
- Use subtle motion for navigation, progress, and state transitions; do not animate every card.
- Show real empty, loading, offline, permission-denied, engine-missing, and error states.

## 5. Download workflow

1. User pastes, types, drops, or shares a URL.
2. Validate URL syntax and apply network-safety checks.
3. Extract metadata using a bounded engine request.
4. Display title, thumbnail, source, duration, playlist state, and available formats.
5. Let the user select video/audio, format, quality, container, subtitles, chapters, and output target.
6. Persist a job record before scheduling engine work.
7. Execute under configured concurrency and emit typed progress/state events.
8. Perform post-processing, publish the final output, and independently verify the result.
9. Persist terminal state, actual file URI/path, size, checksums where useful, and error diagnostics.
10. Offer open/share/reveal/retry actions.

Do not assume every site exposes every format or metadata field. Unknown file sizes and indeterminate progress must be represented honestly.

## 6. Feature priorities

### P0 — dependable downloader

- Single video and audio downloads.
- Metadata extraction and thumbnail preview.
- Video/audio format selection based on actual source formats.
- Quality/container selection with resolution, codecs, bitrate, and estimated size.
- FFmpeg merge and audio extraction with a verified bundled FFmpeg build.
- Persistent queue and history.
- Configurable concurrency.
- Cancel, retry, and robust process cleanup.
- Output naming template and collision policy.
- File validation before completion.
- Engine status, version diagnostics, and safe recovery.
- Clipboard, drag-and-drop, and Android share integration.

### P1 — advanced media management

- Playlist inspection and selected-item download.
- Batch URL import.
- Subtitle and chapter downloads.
- Thumbnail and metadata export.
- Audio formats including MP3, M4A, OPUS, FLAC, and WAV when the source and FFmpeg support them.
- Video containers such as MP4, MKV, and WebM when the selected formats can be merged/remuxed accordingly.
- Download history search/filter and redownload.
- Library views and open/share actions.
- Cookie profiles and browser-cookie import with explicit permission and secure storage.
- Network/proxy settings with credential redaction.
- Advanced yt-dlp options presented as safe, structured controls.

### P2 — power-user features

- aria2 optional external downloader after measured benefit and license review.
- Scheduled downloads and network conditions.
- Advanced output templates.
- Custom command templates behind an explicit advanced-mode boundary; never pass user text through a shell.
- Trim/remux and media conversion jobs.
- Channel and archive workflows, if site extractors support them.
- Signed engine update controls and detailed component management.

### Explicit non-goals for initial releases

- Cloud accounts or remote synchronization.
- Hosting or proxying media.
- Circumventing DRM, paywalls, or access controls.
- Guaranteed support for every site listed by yt-dlp.
- Guaranteed pause/resume for sources that cannot continue partial downloads.

## 7. Proposed application architecture

Keep a modular monolith; avoid unnecessary micro-packages.

```text
Flutter UI
  ├── feature presentation and routing
  ├── application services / state management
  ├── domain: DownloadRequest, MediaInfo, Format, DownloadJob
  ├── repository interfaces
  └── engine facade
       ├── desktop: supervised Python worker (JSON Lines)
       └── Android: Kotlin adapter via generated typed platform API

Data layer
  ├── SQLite database and migrations
  ├── settings repository
  ├── media/library repository
  ├── job/history repository
  └── secure credential store

Platform layer
  ├── file picker / output publishing
  ├── app data paths
  ├── notifications
  ├── lifecycle / background jobs
  └── runtime discovery and updates
```

### Technology choices

- Flutter/Dart remains the shared app and UI framework.
- Keep the existing Material UI package only if the pinned Flutter/Dart SDK and every required widget/plugin are compatible. Verify actual CI resolution; do not assume a semver range guarantees the SDK minimum stated in the README.
- Use a declarative router (for example, go_router) when route depth and deep links justify it.
- Use one state-management approach consistently (Riverpod is a candidate), with feature state separated from engine transport.
- Use SQLite with a typed, migration-capable repository layer (Drift is a candidate). Keep DB access on the Dart side.
- Use Pigeon or another generated typed platform interface for Flutter-to-Kotlin calls.
- Keep desktop Python worker transport versioned, typed, request-correlated, and sequence-numbered.
- Keep platform I/O behind interfaces so UI widgets do not call `dart:io` directly.

Pin compatible versions after resolving the project's actual Flutter/Dart minimums. Do not use unverified latest-version numbers.

## 8. Engine protocol requirements

The engine contract should expose:

- `hello` / capability handshake with app and protocol versions.
- `diagnostics` with component presence, versions, and verified state.
- `extract` / `inspect` for metadata and formats.
- `enqueue` with a typed request object.
- `cancel` with explicit acknowledgment.
- `shutdown` and graceful process lifecycle.
- Typed events: accepted, queued, stage, progress, metadata, post-processing, output-ready, completed, canceled, warning, and error.
- Stable error codes and retryability classification.
- Nullable measurements when unknown.
- Per-task sequence numbers and globally unique IDs.
- Capability negotiation instead of assuming every platform supports every operation.

The app must persist desired job state before starting the engine. On restart, reconcile active attempts, staging outputs, and orphaned temporary files.

## 9. Durable data model

Minimum logical entities:

- `download_jobs`: ID, input URL (redacted in UI/logs where appropriate), source, chosen format, destination, state, priority, created/updated timestamps, retry count, engine task ID.
- `download_attempts`: job ID, attempt number, start/end, stage, error code, redacted detail.
- `media_items`: output URI/path, title, file name, MIME/container, byte size, duration, thumbnail reference, checksum, verified timestamp.
- `engine_components`: component ID, version, OS, architecture, checksum, signature status, install path, activation state.
- `cookie_profiles`: name, domain scope, encrypted secret reference, timestamps; never store cookie text in ordinary preferences or logs.
- `app_settings`: theme, language, concurrency, naming template, output preferences, engine channel.
- `schema_migrations`: standard database migration history.

Use transactions for job state transitions and terminal output publication. Database migrations must be tested with old fixture databases.

## 10. Download state machine

Suggested states:

`draft → inspecting → ready → queued → starting → downloading → processing → publishing → verifying → completed`

Alternative terminal or recovery states:

`failed`, `canceled`, `interrupted`, `waiting_for_network`, `needs_attention`.

A retry creates a new attempt under the same logical job. Do not overwrite the previous attempt diagnostics. Cancellation must terminate the engine process tree/native operation and leave the job recoverable. Resume may be exposed only when the engine/source can safely continue the existing partial output.

## 11. Test strategy and acceptance criteria

### Unit tests

- URL validation and redirect safety.
- Format selection and request mapping.
- State-machine transition rules.
- Error classification and redaction.
- Filename templates and path/collision policy.
- Runtime manifest parsing, checksum/signature verification, and rollback.
- SQLite migrations and transaction behavior.
- Worker protocol compatibility and malformed/oversized input.

### Integration tests

- Local deterministic HTTP media fixtures.
- Worker metadata extraction, format mapping, download, cancel, retry, and output verification.
- Process crash and app restart recovery.
- Runtime not found/corrupt/outdated states.
- Engine update interrupted at every activation step.
- Android backgrounding, process death, storage permissions, SAF, and notification actions.

### Release acceptance

- Clean machine with no user-installed engine dependencies can install and run Harp.
- Harp uses only packaged engine components in release mode.
- Queue and history survive normal restart and forced termination.
- UI stays responsive during extraction, downloads, and post-processing.
- Completion is recorded only after validated output publication.
- Unsupported actions are not presented as working controls.
- All shipped target/architecture combinations build and receive platform integration tests.
- Every bundled component has version, origin, license, checksum, and provenance documentation.
- Signing/update verification and rollback are tested.
- Accessibility, privacy, and crash-reporting behavior are reviewed.

## 12. Delivery sequence

1. **Audit and freeze contracts:** review current code, tests, package compatibility, dependency licenses, and engine capability model.
2. **UI foundation:** design tokens, routing, responsive shell, Home, Downloads, History, and Settings; accessible interactions.
3. **Persistence:** schema, repository interfaces, migrations, crash/restart recovery, and queue state machine.
4. **Desktop self-contained engine:** Windows x64 first; build and package Python/yt-dlp/EJS/JS runtime/FFmpeg with checksums.
5. **Desktop portability:** Linux x64, macOS ARM64, macOS x64; architecture-specific CI and native dependencies.
6. **Advanced features:** playlists, batch, subtitles, metadata, cookies, conversion, optional aria2.
7. **Android native engine:** compatibility audit, Kotlin bridge, background jobs, notifications, MediaStore/SAF and recovery.
8. **Distribution:** installers, signing, release channels, signed update manifests, staged activation, rollback.
9. **Release validation:** full platform matrix, physical-device testing, security/privacy/license review and user documentation.

## 13. Risk register

| Risk | Mitigation |
|---|---|
| yt-dlp changes rapidly | Pin releases; add compatibility and fixture tests; stage engine updates |
| EJS / JavaScript requirements vary by site | Bundle a supported JS runtime and matching EJS assets; verify at startup |
| FFmpeg licensing depends on build flags | Record build config, provenance, notices, and source obligations per target |
| Android wrapper lags current yt-dlp | Maintain compatibility tests; fork/build only with clear legal and update ownership |
| Android background work is OS-controlled | Use API-appropriate job/service design and honest stop/recovery handling |
| Large installers | Separate app/runtime layers internally; compress artifacts; optional component packs only if the user still gets one-click setup |
| Cross-platform native ABI mismatch | Build per OS/architecture; inspect binaries and test actual packages |
| Credential leakage | Platform-backed secure storage, redaction, least privilege, explicit cookie import |
| False completion | Verify file, metadata/container, size, and publishing result before terminal success |

## 14. Working rule

Deliver working vertical slices. A feature is complete only when UI, domain logic, persistence, engine behavior, platform lifecycle, error handling, tests, and documentation agree. Avoid placeholder controls, mock success, and untested claims.
