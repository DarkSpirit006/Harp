# Cross-Platform Local Media Downloader
## Research and Technical Specification

**Research snapshot:** 17 December 2026 (Asia/Kolkata)  
**Status:** Source inspection and architecture validation completed to a useful design baseline. No application or proof of concept is represented as complete.  
**Working name:** Harp (provisional; trademark and name search not performed).

> **Editorial note:** This revision improves structure, consistency, and readability. It preserves the supplied research findings; it is not an independent verification of upstream repositories, platform policies, or legal conclusions.

## 1. Executive recommendation

Proceed with a **Flutter UI and platform-specific download engines**, subject to two design decisions:

1. **Define a versioned, typed engine protocol.** On desktop, supervise a Python worker process. On Android, run the yt-dlp wrapper inside a Kotlin-owned lifecycle component. Dart models must not serialize engine-specific yt-dlp arguments.
2. **Do not rely on a long-lived Android foreground service as the sole background strategy.** For user-started transfers on Android 14+, prototype a native User-Initiated Data Transfer (UIDT) `JobScheduler` job first, with a version-gated fallback for older releases. Validate distribution-policy requirements and interruption behavior before choosing the final job type. Android 15+ limits `dataSync` foreground services to six hours per 24-hour period; UIDT has its own system-health and stop behavior and is not unlimited.

Treat Seal Plus and Seal as **behavioral references only**. Their source is GPL-3.0; youtubedl-android is also GPL-3.0. Do not copy or adapt their source unless the project intentionally accepts and meets the resulting licensing obligations. Use an original product name, iconography, and visual design.

The proposed stack is feasible, but the proof of concept is **not yet built or tested**. Flutter, Dart, Android SDK/ADB, Gradle, and an Android device or emulator are unavailable in the inspected workspace. A scaffold or simulated bridge must not be described as a working cross-platform proof of concept.

## 2. Scope and evidence

The investigation was a source-level design audit. It covered repository snapshots, Gradle configuration and manifests, README/license notices, application source, task and database implementations, youtubedl-android runtime/updater code, and yt-dlp source and documentation. It did **not** include a successful app build, device test, full test-suite run, legal opinion, or audit of every transitive binary. Upstream may have changed since the inspected revisions.

| Project | Inspected revision | Snapshot note |
|---|---|---|
| [Seal Plus](https://github.com/MaheshTechnicals/Sealplus) | [`5fb3f0d541ed62369bf643d969442b458c8534be`](https://github.com/MaheshTechnicals/Sealplus/tree/5fb3f0d541ed62369bf643d969442b458c8534be) | 13 Oct 2026; README describes v3.1.0 |
| [Seal](https://github.com/JunkFood02/Seal) | [`5a4f5fb920e668424b4ffffa321d36f269c2e019`](https://github.com/JunkFood02/Seal/tree/5a4f5fb920e668424b4ffffa321d36f269c2e019) | 25 Nov 2026 |
| [yt-dlp](https://github.com/yt-dlp/yt-dlp) | [`484e9d210aa1133f5dd59c27276526089cdf71c2`](https://github.com/yt-dlp/yt-dlp/tree/484e9d210aa1133f5dd59c27276526089cdf71c2) | 14 Dec 2026 |
| [youtubedl-android](https://github.com/yausername/youtubedl-android) | [`d725d5c9a18c3a99a13ee0308bf78275dc310760`](https://github.com/yausername/youtubedl-android/tree/d725d5c9a18c3a99a13ee0308bf78275dc310760) | 16 Nov 2025; version 0.18.1 |

### 2.1 Findings from the reference projects

**Seal Plus.** The Android app is Kotlin/Jetpack Compose, with app and color modules, a Gradle version catalog, Room schema snapshots, translations, and release automation. It is not a Flutter or multiplatform project. The app initializes YoutubeDL, FFmpeg, and aria2 through youtubedl-android. Metadata extraction returns yt-dlp JSON, which the app adapts into its own `VideoInfo` and format models. Download options include output templates, format and playlist selection, cookies, proxy, and post-processing.

The newer `DownloaderV2`/`Task`/`TaskFactory` flow coexists with an older singleton `Downloader`. The newer queue uses an in-memory Compose `SnapshotStateMap`, coroutines, explicit task states, configurable concurrency, network callbacks, notifications, retries, and progress throttling. Active queue state is backed up to MMKV; completed items are written to Room history. This is not a normalized, transactional durable job queue. Room stores history and other saved entities, including command templates, cookie profiles, and shortcuts.

Pause kills the yt-dlp process and its coroutine. Resume starts yt-dlp again; continuing from partial files depends on the server, extractor, and request. Describe pause as **stopping the current attempt and retrying where possible**, not as guaranteed byte-for-byte suspension.

The app has a native `DownloadService`, notifications, lifecycle management, a partial wake lock in the newer queue, and recovery work. The inspected manifest uses `foregroundServiceType="specialUse"` with a subtype rationale. This demonstrates native integration, not indefinite execution or universal acceptance under every distribution policy.

FFmpeg handles format merging and post-processing; aria2 is an optional external downloader. aria2 is not a universal speed-up: protocol, extractor, server, fragmentation, cookies, proxy, and format affect whether it helps. It also adds native binaries, package size, and GPL-2.0 distribution obligations.

Cookie profiles contain URL and cookie content; source inspection did not establish encryption at rest. Treat cookies as credentials: redact them from logs and never export or upload them implicitly. Custom command templates are a separate power-user feature. The new app should use argument arrays and strict allowlisting for ordinary operations, with arbitrary command execution behind an explicit warning and separate permission boundary.

The newer queue includes process cancellation, limited retry behavior for classified network failures, connectivity-aware behavior, and throttled progress updates. Keyword-based error classification is heuristic; the new engine should emit stable error categories plus redacted diagnostics. The inspected updater downloads a GitHub release asset, replaces the engine directory, and restores the bundled engine on failure, but does not verify an app-specific signed manifest or asset checksum before activation. The new updater should stage, verify, switch atomically, retain rollback, and avoid updating during active engine processes.

**Seal.** Seal shares the Kotlin/Compose/Room/youtubedl-android lineage and is Android-only. Its history and source provide useful design context for extraction, format selection, notifications, local history, command templates, and integrations. Neither Seal nor Seal Plus provides a cross-platform engine API or desktop packaging solution.

**youtubedl-android 0.18.1.** This Kotlin/Java wrapper runs an embedded Python runtime and yt-dlp script out of process, with optional native FFmpeg and aria2 modules. `getInfo` requests JSON; `execute` builds a `ProcessBuilder` argument vector, configures runtime paths, registers process IDs, captures output, and reports progress. Process destruction is cancellation, not a general pause API. The README lists Android ABIs `arm64-v8a`, `armeabi-v7a`, `x86`, and `x86_64`, and documents optional FFmpeg/aria2 and scoped-storage limitations. A filesystem path is not equivalent to an Android SAF `content://` URI.

The inspected release is from November 2025. An open runtime-refresh PR (#361) discusses newer Python, QuickJS, FFmpeg, aria2, and curl-cffi payloads; it is not evidence that those changes are present in the released Maven artifact. Independently validate the artifact against current yt-dlp requirements, JavaScript support, request impersonation needs, ABI coverage, 16-KB page-size behavior, and native-binary provenance. Do not depend on an unmerged branch in production.

**yt-dlp and FFmpeg.** yt-dlp provides Python APIs, extractors, format selection, subtitles, playlists, post-processors, hooks, external downloaders, and plugin mechanisms. Availability depends on site, account, network, and extractor behavior. On desktop, use yt-dlp's public Python API, progress hooks, and postprocessor hooks behind a compatibility adapter; do not parse human-oriented console progress or expose raw `YoutubeDL` objects to Dart.

At the inspected date, the latest official yt-dlp release found was 2026.12.12. Its release information sets Python 3.11 as the minimum (raised in 2026.11.12). Current YouTube support requires a supported JavaScript runtime and `yt-dlp-ejs` for full format availability. Deno is recommended in yt-dlp documentation. Treat these as a pinned, tested runtime set; explicitly test the Android library's released runtime rather than assuming compatibility.

FFmpeg/FFprobe are needed for separate audio/video merging and many transformations. FFmpeg licensing depends on build configuration: the project is primarily LGPL, while GPL-enabled components change obligations; upstream guidance says `--enable-nonfree` builds are not redistributable. Pin builds, record configuration and corresponding source, include required notices/source, audit enabled libraries, and assess codec patent exposure. Running FFmpeg as a subprocess rather than linking its libraries does not remove redistribution obligations.

## 3. Feasibility and provisional decisions

| Area | Feasible baseline | Limitation or decision |
|---|---|---|
| Flutter UI | Flutter lists Android, Windows, Linux, and macOS support. | A framework target does not validate plugins, packaged engines, CPU architectures, installers, or Linux distributions. Maintain target-specific CI and release validation. |
| State and routing | Riverpod and GoRouter are viable choices. | Pin versions after scaffolding and test compatibility; do not rely on old tutorials. |
| Local database | SQLite can hold queue, settings, and history on all targets. | Choose one tested cross-platform implementation. Dart owns persistent app state; the Python worker emits events and must not write the same database. |
| Desktop engine | A supervised Python sidecar around yt-dlp is feasible. | Package compatible Python, yt-dlp, EJS, JavaScript runtime, and FFmpeg/FFprobe per OS/architecture, or document an optional user-installed engine. Decide the Linux ABI/glibc baseline. |
| Android engine | youtubedl-android is a plausible prototype adapter. | Its released runtime is old relative to current yt-dlp Python/JavaScript requirements. Audit storage, ABI, 16-KB support, and binary provenance before relying on it. |
| Android background | Native job/service integration is required. | Prototype UIDT for user-started transfers on API 34+. Handle stop/recreation; use API-gated fallback. Android 15+ `dataSync` FGS has a six-hour aggregate limit per 24 hours. |
| Android notifications | `POST_NOTIFICATIONS` is a runtime permission from API 33. | A denied permission must not make the queue unusable; keep in-app status and controls. |
| Android storage | SAF and MediaStore suit user-selected/shared destinations. | Download to app-owned staging, verify, then publish. Persist URI grants; do not request all-files access by default. |
| Updates | GitHub Releases can host local-install packages without an app backend. | APK self-updates require user authorization and matching signing identity. AAB is for store distribution, not direct self-install. macOS distribution normally requires signing and notarization. |
| CI/CD | GitHub Actions has OS-specific runner families. | Signing secrets, macOS notarization, architecture coverage, reproducibility, and real-device QA need separate planning. A successful compile is not device validation. |

The supplied platform baseline cites Flutter 3.50 support for Android API 24–37, Windows 10/11, macOS Monterey 12+, and a Linux matrix centered on Ubuntu 20.04–24.04 LTS, with architecture distinctions. Recheck the exact matrix for the pinned Flutter stable release and all native/runtime dependencies. “Flutter supports Linux” does not imply compatibility with every distribution.

## 4. Architecture

```text
Flutter app (Dart)
  ├── Presentation, routing, responsive UI
  ├── Application services and Riverpod state
  ├── Domain: requests, media/formats, state machine, capabilities
  ├── Repository: SQLite, settings, local history, event log
  └── Versioned DownloadEngine contract
       ├── Desktop adapter → supervised Python worker (JSON Lines)
       │    └── yt-dlp + yt-dlp-ejs + JS runtime + FFmpeg/FFprobe + optional aria2
       └── Android adapter → Pigeon-generated typed bridge / Kotlin plugin
            ├── UIDT JobService (API 34+) / compatible fallback
            ├── youtubedl-android wrapper and native runtime
            ├── notification actions and process control
            └── MediaStore / SAF destination publisher
```

Start with one app package and internal feature/domain/data layers. Split into workspace packages only when a stable API or independent testing justifies the boundary. Give explicit ownership to the platform bridge, durable data contract, worker protocol, and license inventory; do not create a package for every screen or helper prematurely.

### 4.1 Engine contract

The Dart-facing interface should model task identity, capabilities, and control results. One conceptual form is:

```dart
abstract interface class DownloadEngine {
  EngineCapabilities get capabilities;
  Stream<EngineEvent> get events;

  Future<EngineVersion> getVersion();
  Future<MediaInfo> extractInfo(ExtractRequest request);
  Future<EnqueueResult> enqueue(DownloadRequest request);
  Future<ControlResult> pause(String taskId);
  Future<ControlResult> resume(String taskId);
  Future<void> cancel(String taskId);
  Future<void> retry(String taskId);
  Future<EngineDiagnostics> diagnostics();
  Future<void> shutdown();
}
```

Capabilities should cover format inspection and selection, audio extraction, subtitles, playlists, output destinations, cookies/proxy, aria2, post-processors, progress semantics, and recovery after process death. Pause is not a boolean: use an enum such as `unsupported`, `interrupt-and-restart`, `best-effort-resume`, or `native-suspend`, plus an explanatory reason.

Every event should include `taskId`, attempt/session ID, monotonically increasing sequence, engine/session ID, and timestamp. Distinguish queued, extraction, download, post-processing, verification, warning, retryability, and terminal outcome. Percent, byte totals, speed, and ETA are nullable; unknown values must not be represented as zero.

The **database is authoritative for desired task state**. Events are observations and can be lost if a process dies between emission and persistence. Reconcile durable records, engine status, and partial files at startup.

### 4.2 Desktop worker protocol and process security

Run the worker with an argument vector—never `sh -c`, `cmd /c`, or concatenated shell strings. A practical first version is a supervised Python process using versioned newline-delimited JSON on stdin/stdout.

- Requests: `hello`, `extract`, `enqueue`, `pause`, `resume`, `cancel`, `version`, `diagnostics`, `shutdown`.
- Events: `accepted`, `metadata`, `progress`, `stage`, `warning`, `error`, `completed`, `canceled`, `heartbeat`.
- Each message carries `protocolVersion`, `requestId`, optional `taskId`, and a validated payload.
- Reserve stdout for protocol messages. Send bounded, redacted diagnostics to stderr or a separate log.
- Handle worker exits, timeouts, back-pressure, malformed JSON, orphaned child processes, restart, and reconciliation. Enforce concurrency centrally.
- Use yt-dlp progress and postprocessor hooks rather than parsing translated console output. Throttle events before forwarding them into Dart and SQLite.
- On cancellation, request graceful stop and terminate a stuck worker after a timeout. Treat `.part` files as engine-owned partials and validate them before reuse.

Bundle a reproducibly built worker per OS/architecture or document an optional user-installed engine. Do not assume a single PyInstaller binary works across Linux distributions. Pin Python, yt-dlp, matching EJS, JavaScript runtime, and FFmpeg/FFprobe as a tested compatibility set. Updating one component requires testing the set, not downloading independent `latest` assets.

### 4.3 Android lifecycle and storage boundary

Use Pigeon-generated typed calls and event streams for the app/plugin boundary where practical. Kotlin owns process management, job/service lifecycle, notifications, share intents, permissions, URI grants, and final file publication. Persist the Dart-side task record before native scheduling.

On API 34+, prototype `JobScheduler` UIDT for user-started transfers. Android documents user-visible notifications, `RUN_USER_INITIATED_JOBS`, eligibility/scheduling constraints, and handling of user/system stop. Persist state before scheduling: the user Stop affordance may terminate the app process without calling `onStopJob`. On older APIs, use an appropriate user-visible foreground-service path with API-gated starts, declared type, and permissions. Do not use `specialUse` as a generic bypass. Recheck policy and platform rules whenever the target SDK changes. On Android 15+, `dataSync` FGS is limited to six hours per 24 hours. Notification permission denial on Android 13+ must not crash or disable the in-app queue.

Use app-private staging while yt-dlp and FFmpeg need filesystem paths. After verification, publish via MediaStore for ordinary shared media or SAF for a user-selected destination. Persist the `content://` URI and granted access, not a guessed absolute path. A missing provider, revoked grant, or failed copy is a publication failure—not a completed download.

## 5. Data and lifecycle model

### 5.1 SQLite baseline

Use UUID text IDs, UTC integer timestamps, foreign keys, parameterized SQL, migration tests, and versioned JSON snapshots for source-specific format details. Materialize frequently filtered values into typed columns.

- **`downloads`**: IDs and parent relationship; source and canonical key; extractor/media identifiers; title; selected format and snapshot; video/audio mode; destination kind/reference; template and resolved path; status/stage/priority/queue position; nullable progress, byte totals, speed, and ETA; attempts/retry limit; timestamps; engine identity/version; redacted error code/message and diagnostic reference; verification time, file size, and optional hash.
- **`media_info`**: one-to-one metadata such as extractor/version, title, uploader, duration, thumbnail, availability/expiry, and a redacted or retention-limited raw metadata reference.
- **`format_snapshots`**: extraction time, engine version, and format JSON. Add normalized format rows only if query needs justify them. Capture format ID, protocol, extension/container, resolution, frame rate, codecs, bitrate, exact/estimated size, language, dynamic range, DRM indicators, and notes where available.
- **`playlist_items`**: parent, stable item key/index, child task, and state; retries must not duplicate completed outputs.
- **`download_events`**: sequence, task, time, transition, type, and safe summary. Never store cookies, signed URL query tokens, or authorization headers.
- **`settings`**: typed values or structured rows with schema version. Keep secrets out of ordinary preferences.
- **`credentials`**: encrypted blob reference and OS key alias; provide explicit deletion/export behavior.
- **`command_templates`**: enabled state, name, execution mode, arguments, and separate permission/confirmation metadata.
- **`engine_versions`**: platform, component/version, source, SHA-256, signature/key ID, install time, health, and rollback pointer.

Queue order and priority belong to durable task records, not a volatile parallel queue. Add a uniqueness rule for duplicate requests only when semantics are provable; never silently suppress a legitimate re-download. Keep history searchable and store the content URI alongside any staging path.

### 5.2 State machine and recovery

Suggested lifecycle:

```text
queued → extracting → ready → downloading → processing → verifying → completed
            └──────────────────────────────────────────────→ failed
queued / extracting / ready / downloading / processing → paused
queued / extracting / ready / downloading / processing / paused / failed → canceled
paused → queued (re-evaluate or re-extract as needed)
failed → queued (increment attempt and create a new attempt ID)
```

Persist each transition and its event in one transaction before scheduling irreversible work. Ignore late progress from an older attempt/session. On startup, reconcile active records: interrupted extraction returns to queued; interrupted transfer becomes paused/recoverable; interrupted post-processing is rerun only when inputs exist and outputs are not corrupt. Never mark a task complete from a persisted 100% progress tick.

Mark completion only after a successful process exit and post-processing, opening the expected final path/URI, confirming a non-empty file, and passing media verification (FFprobe when appropriate, otherwise a safe structural check). Persist final size and completion time after publication. A playlist parent completes only when its selected children meet the chosen terminal-outcome policy.

## 6. Errors, security, and privacy

### 6.1 Error taxonomy

Normalize raw failures into stable categories: invalid URL; unsupported/changed extractor; expired authentication/cookie; network/DNS/TLS/proxy; rate limit; unavailable/private media; unavailable/incompatible format; missing JavaScript runtime/EJS; missing/failed FFmpeg; disk full; permission or revoked SAF grant; cancellation; engine crash; update verification failure; unknown.

Store raw diagnostics only in bounded local logs, with URL query tokens, cookies, headers, and authorization data redacted. Retry only transient categories using exponential backoff with jitter and a finite attempt budget. Do not automatically retry cancellation, invalid formats, permission failures, or authentication failures indefinitely.

### 6.2 Threat controls

- Treat URLs, titles, filenames, extractor metadata, format labels, and playlist names as untrusted. Canonicalize URLs; reject local file/process schemes unless a separate local-import feature is designed.
- Validate generated output paths against the selected root. Prevent traversal, reserved device names, and unsafe shortcut file types. Use a generated staging directory and an explicit collision policy.
- Map ordinary user choices to known options. Pass arguments as arrays; validate enum-like values; never interpolate titles or URLs into shell commands. Disable plugin loading and arbitrary exec hooks in standard profiles.
- Make custom command mode explicit, permission-gated, separately logged, and unavailable to share-intent or clipboard auto-download flows.
- Keep cookies local. Import browser cookies only after explicit user action. Never upload, sync, or include credentials in support logs. Encrypt sensitive local material and provide deletion controls.
- Verify engine/update manifests and binaries before installation. Pin public keys; check hashes and signatures; stage to a temporary path, validate executable/version, atomically switch, and roll back on failed health checks. A hash is trustworthy only when obtained through an authenticated channel.
- Minimize permissions; avoid broad storage access unless a specific need and current policy justify it. Default telemetry to off; preview and redact any opt-in diagnostics.
- Maintain per-release third-party notices, corresponding-source references, and binary provenance.

## 7. Media processing and product behavior

Expose operations only when capability checks support them. Diagnostics should test FFmpeg/FFprobe executables and relevant encoders, muxers, and filters, and record the report with the engine version. MP3, M4A, OPUS, FLAC, and WAV are presets—not guaranteed outputs for every FFmpeg build.

Treat subtitle extraction/merging, thumbnails, metadata, chapter splitting, and codec conversion as distinct stages with distinct failures. Do not conflate download progress with transcode progress. Store selected yt-dlp format IDs with the metadata snapshot and engine version, but re-extract and re-resolve after expiry or on retry. Label size as exact, estimated, or unavailable. Preserve source codecs/container separately from requested output container; validate merge compatibility through yt-dlp/FFmpeg rather than assuming an `.mp4` extension guarantees compatible codecs.

Keep aria2 optional behind the engine API and off by default until comparative tests show a benefit. Account for protocol and cookie/proxy semantics, ABI packaging, native dependencies, and GPL-2.0 obligations.

## 8. UI and accessibility

Use one design system with responsive compositions: a desktop shell with collapsible sidebar, keyboard navigation, resizable panels, and batch table/list; and Android bottom navigation, touch-sized controls, adaptive format-selection sheet, and share flow. Support system/light/dark themes, scaling, semantic labels, screen readers, focus order, reduced motion, high contrast, text overflow, RTL/localization, and keyboard shortcuts.

Keep queue state visible if notifications are disabled. Clipboard monitoring must be opt-in and user-controlled. Share intents and desktop drag/drop should show a URL preview before enqueueing, unless the user explicitly enables quick-download behavior. The desired neutral/purple-blue visual direction is compatible with Flutter, but tokens and accessibility contrast require measurement. No UI has yet been created or visually tested.

## 9. Packaging, updates, and licensing

### 9.1 Release targets

- **Windows:** installer and portable ZIP from the same tested bundle; include worker, JavaScript runtime, FFmpeg/FFprobe, and runtime requirements. Sign binaries and installer when possible.
- **Linux:** build AppImage and DEB independently from reproducible runners; document glibc/GTK minimums. Add Flatpak only after validating sandbox permissions, subprocess assets, and portal workflows.
- **macOS:** DMG with signed hardened-runtime app and embedded tools; notarize and staple. Test Intel and Apple Silicon separately if both are supported.
- **Android:** signed APK for direct distribution and AAB for stores. Keep signing keys in protected CI secrets. Do not commit keys or silently sideload updates.
- **CI:** pin Flutter/Dart/JDK/Android SDK/Python versions; matrix by OS and architecture; run unit, widget, native, asset-hash, SBOM, and license checks. Protect signing jobs with environment controls and least privilege. macOS notarization requires macOS runners and credentials. CI cannot replace device testing.

Check updates over TLS and allow update checks to be disabled. Show version and changelog. Verify each asset with SHA-256 plus a detached signature or signed manifest validated using a pinned key. Defer engine replacement during active downloads; stage and verify before atomic replacement, retain rollback, and keep user data outside install directories. Revalidate partial files after engine upgrades.

### 9.2 Licensing and branding

The inspected Seal Plus, Seal, and youtubedl-android sources are GPL-3.0. Their notices also credit aria2 (GPL-2.0), Mutagen (GPL-2.0), and yt-dlp (Unlicense); bundled modules and native binaries require separate review. Seal Plus includes a branding warning restricting use of the Seal name by downloader derivatives. Treat branding and copyright licensing as distinct: choose original name/assets and do not reuse Seal iconography or screenshots.

If the project copies or links GPL-3.0 code, distribution may trigger source, notice, and other obligations for the covered work. Mixing GPL-2.0-only components requires compatibility analysis. Exact consequences depend on selected components and distribution; obtain qualified legal review before release.

yt-dlp's source is Unlicense, but bundles include other components (including EJS-related code and licenses). FFmpeg obligations vary with build configuration; upstream guidance says nonfree builds are not redistributable. Maintain release-specific third-party notices, corresponding source, build flags, and binary provenance rather than assuming that an open-source dependency is unrestricted to redistribute.

## 10. Test and release gates

1. **Domain:** state transitions, stale-event rejection, priority/concurrency, duplicate policy, retry classification, and queue recovery after process death.
2. **Database:** migrations from every shipped schema, concurrent writes, crash recovery/WAL if enabled, restart consistency, URI-grant persistence, and migration rollback.
3. **Worker and bridge:** protocol mismatch, stdout noise, malformed events, broken pipe, hung extraction, process-tree cancellation, upgrade rollback, ordering, and redaction.
4. **yt-dlp fixtures:** mocked extractors and deterministic local HTTP fixtures for direct formats, audio/video merge, playlists, subtitles, expired cookies, unsupported formats, rate limits, transient failures, and missing FFmpeg. Use legal public-domain or CC test media; do not depend on a changing third-party URL.
5. **FFmpeg:** verify output container/codecs with FFprobe; test post-processing errors, corrupted inputs, and low disk space.
6. **Android:** physical API 24+ minimum and current API device/emulator; every shipped ABI; scoped storage; SAF revocation/provider removal; notification denial; Task Manager stop; job stop/restart; reboot recovery; Doze/OEM battery behavior; API 34 UIDT; API 35+ FGS timeout; 16-KB page-size device where applicable.
7. **Desktop:** separate smoke tests on Windows 10/11, Linux baseline plus a representative newer distribution, and macOS Intel/Apple Silicon if shipped. Test open-folder, dialogs, drag/drop, clipboard, tray, process shutdown, permissions, and updates.
8. **Accessibility/UI:** narrow/wide widget tests, keyboard-only flows, screen-reader semantics, text scaling, RTL, high contrast, and reduced motion.
9. **Security/releases:** path traversal and command-injection cases, cookie/log redaction, signature/checksum tampering, downgrade/rollback, SBOM, and license allowlist.

Do not label a feature complete until a target-specific test passes and a release artifact exists.

## 11. Roadmap and proof-of-concept gate

### Phase 0 — resolve research questions

- Select Android target devices, APIs, and ABIs.
- Test youtubedl-android 0.18.1 against current yt-dlp and YouTube JavaScript requirements.
- Review PR #361 status, artifacts, and provenance; test 16-KB page-size compatibility.
- Decide UIDT versus FGS fallback and distribution constraints.
- Select desktop Python packaging and JavaScript-runtime update strategy.
- Scan exact binary assets for licenses; pin Flutter stable and dependencies.

### Phase 1 — foundation

Create the minimal repository, Flutter shell, Riverpod state, routing, design tokens, SQLite migrations, typed engine models, tests, and CI compile/test matrix. Keep engine details out of the UI.

### Phase 2 — desktop vertical slice

Implement the worker protocol and start with a Linux developer build, then validate Windows and macOS independently. Extract one legal test-media URL, show metadata/formats, select a concrete format, download and post-process, verify the file, and persist history. Test progress, cancellation, and restart recovery.

### Phase 3 — Android vertical slice

Implement the Android plugin, audit the youtubedl-android runtime, prototype Kotlin UIDT/FGS behavior, expose native progress, and publish through MediaStore/SAF. Build APK/AAB and test supported ABIs on actual devices. Claim Android support only after these gates pass.

### Phase 4 — capabilities

Add queue recovery, playlists, audio/subtitles, cookies/proxy, optional aria2, media tools, and platform integrations one capability at a time, each enabled only after engine-specific tests pass.

### Phase 5 — release readiness

Add platform packages, signing, update manifests, regression coverage, and legal review. Validate Windows, Linux, macOS, and Android independently; one platform's build is not evidence for another.

### Proof-of-concept status

The requested proof of concept requires a Flutter desktop build, Android build/install, and successful downloads on both. The inspected environment has Python 3.13 and Java 21, but no `flutter`, `dart`, `adb`, `gradle`, or `ANDROID_HOME`, and no Android device/emulator is exposed. No Flutter UI, desktop yt-dlp integration, Android native integration, or successful download is claimed. A fake bridge or non-running scaffold would not meet the proof-of-concept requirement.

**Next prerequisite:** provide a Flutter/Android SDK development environment and an Android API/ABI test target. Then implement the vertical slice and record commands, build output, device identity/API, test-media provenance, and local file validation.

## 12. Primary sources

### Repositories and inspected snapshots

- [Seal Plus repository](https://github.com/MaheshTechnicals/Sealplus) · [README/license notice at inspected revision](https://github.com/MaheshTechnicals/Sealplus/blob/5fb3f0d541ed62369bf643d969442b458c8534be/README.md) · [queue implementation](https://github.com/MaheshTechnicals/Sealplus/blob/5fb3f0d541ed62369bf643d969442b458c8534be/app/src/main/java/com/junkfood/seal/download/DownloaderV2.kt) · [task model](https://github.com/MaheshTechnicals/Sealplus/blob/5fb3f0d541ed62369bf643d969442b458c8534be/app/src/main/java/com/junkfood/seal/download/Task.kt) · [database](https://github.com/MaheshTechnicals/Sealplus/blob/5fb3f0d541ed62369bf643d969442b458c8534be/app/src/main/java/com/junkfood/seal/database/AppDatabase.kt)
- [Seal at inspected revision](https://github.com/JunkFood02/Seal/tree/5a4f5fb920e668424b4ffffa321d36f269c2e019)
- [yt-dlp at inspected revision](https://github.com/yt-dlp/yt-dlp/tree/484e9d210aa1133f5dd59c27276526089cdf71c2) · [releases](https://github.com/yt-dlp/yt-dlp/releases) · [EJS documentation](https://github.com/yt-dlp/yt-dlp/wiki/EJS) · [dependencies](https://github.com/yt-dlp/yt-dlp#dependencies)
- [youtubedl-android at inspected revision](https://github.com/yausername/youtubedl-android/tree/d725d5c9a18c3a99a13ee0308bf78275dc310760) · [releases](https://github.com/yausername/youtubedl-android/releases) · [runtime refresh PR #361](https://github.com/yausername/youtubedl-android/pull/361)
- [FFmpeg legal considerations](https://ffmpeg.org/legal.html)

### Platform and standards documentation

- [Flutter supported platforms](https://docs.flutter.dev/reference/supported-platforms) · [desktop integration](https://docs.flutter.dev/platform-integration/desktop) · [platform channels](https://docs.flutter.dev/platform-integration/platform-channels)
- [Android UIDT jobs](https://developer.android.com/develop/background-work/background-tasks/uidt) · [data-transfer options](https://developer.android.com/develop/background-work/background-tasks/data-transfer-options) · [foreground-service types](https://developer.android.com/develop/background-work/services/fgs/service-types) · [FGS timeouts](https://developer.android.com/develop/background-work/services/fgs/timeout)
- [Android notification permission](https://developer.android.com/develop/ui/compose/notifications/notification-permission) · [SAF documents/files](https://developer.android.com/training/data-storage/shared/documents-files) · [Android storage overview](https://developer.android.com/training/data-storage)
- [SQLite WAL](https://www.sqlite.org/wal.html) · [SQLite synchronous/durability settings](https://www.sqlite.org/pragma.html#pragma_synchronous)

---

**Decision record:** Adopt Flutter with platform-specific engine adapters as the preferred design. Keep technology choices provisional until desktop and Android vertical slices demonstrate package compatibility, supported engine features, and reliable recovery. No Seal source code is proposed for reuse.
