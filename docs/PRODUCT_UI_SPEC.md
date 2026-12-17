# Harp — product UI specification

**Status:** Visual and interaction direction for the revamp  
**Audience:** Product, design, and Flutter implementation

## 1. Design principles

Harp should feel modern, calm, fast, and trustworthy. The interface should make a simple download obvious while keeping advanced controls discoverable. Do not reproduce Seal or Seal Plus screens pixel-for-pixel.

### Visual language

- Default to a deep neutral dark palette with a distinctive single Harp accent.
- Use gradients sparingly on hero surfaces or key actions, not as a background for every card.
- Light theme must be designed as a first-class theme, not a color inversion.
- Use a consistent spacing scale, typographic hierarchy, and semantic tokens.
- Prefer flat surface hierarchy, fine separators, restrained elevation, and clear focus states over heavy glassmorphism.
- Progress, success, warning, and error colors must be semantically distinct and meet contrast requirements.
- Respect system theme and reduced-motion preferences.

### Layout breakpoints

- **Compact phone:** one-column layout, bottom navigation, sheets/full-screen format selector.
- **Large phone/tablet:** navigation rail where appropriate, wider cards, optional two-pane download detail.
- **Desktop:** collapsible left sidebar, top command/search bar, main content region, optional right inspector.
- All layouts must support text scaling and keyboard navigation.

## 2. Desktop shell

### Sidebar

Brand header, primary routes, optional download counts, and a bottom engine health/update indicator.

Destinations:
- Home
- Downloads
- Playlists & Batch
- Library
- History
- Tools
- Settings

The active route must have a clear selected state. Sidebar collapse state persists. Don't display destination badges unless backed by actual state.

### Top bar

- Current page title and contextual breadcrumbs.
- Search entry point with keyboard shortcut.
- Engine readiness and update status.
- Theme/user-independent app menu.
- Avoid showing fake account/avatar controls; Harp has no account system.

### Main region

- Consistent content max-width and responsive gutters.
- Preserve readable line lengths and scroll behavior.
- Avoid nesting scrollables without a specific reason.
- Support window resizing and minimum window dimensions.

### Optional inspector

Selecting a download opens a details panel containing media metadata, current attempt, chosen format, destination, elapsed time, speed/ETA when known, and redacted diagnostics. Inspector width can collapse on smaller windows.

## 3. Home

Primary composition:

1. Clear greeting/title and short one-line explanation.
2. Large URL composer supporting paste, drop, and keyboard submission.
3. Primary “Inspect link” action; do not immediately enqueue a download if configuration is required.
4. Quick mode: video, audio, playlist/batch when detected.
5. Recent downloads with actual persisted records.
6. Engine readiness banner only when attention is required.

The URL field must have visible validation errors, a clear button, paste support, and a useful empty state. Detect clipboard links only after explicit user action or platform permission; never read clipboard content repeatedly in the background.

## 4. Metadata and format selection

The inspect flow opens a media preview with:
- Thumbnail when available.
- Title, uploader/channel, source, duration, and playlist indicator.
- Format list grouped into recommended, video+audio, video-only, and audio-only choices.
- Resolution, FPS, codec, extension/container, bitrate, estimated file size, language, and DRM/unsupported indicators when provided.
- Clear explanation when size or metadata is unknown.

Recommended formats should be derived from actual engine results and tested merge capabilities. Do not label a format “best” solely because its numeric resolution is highest. Show warnings for separate streams that need FFmpeg merging.

Audio controls:
- Container/codec selection where supported.
- Quality/bitrate selection only where the engine and output format support it.
- Metadata and cover-art embedding when available.

Subtitle controls:
- Available languages, manual/automatic distinction, format, embed vs separate file.
- Chapters and metadata toggles only when supported.

Primary actions:
- Download now
- Add to queue
- Cancel / back to edit

## 5. Downloads

Use filter tabs or chips: All, Active, Queued, Completed, Failed. Avoid separate navigation for every status.

Each item shows:
- Thumbnail or media-type icon.
- Title and source.
- Chosen format and output target (shortened).
- State label.
- Progress bar when measurable.
- Downloaded/total bytes, speed, ETA only when returned by the engine.
- Current stage such as extracting, downloading, merging, publishing, verifying.

Actions:
- Cancel active job.
- Retry failed job.
- Open output / reveal in folder after verified completion.
- Copy source link.
- Remove record (with confirm when files are also deleted).
- View details.

Don't show pause unless the engine advertises a real, tested pause capability. If only safe stop-and-retry is available, label it Cancel or Stop and explain continuation is source-dependent.

## 6. Playlists and batch

- Multi-line paste input with line count and validation.
- Deduplicate normalized URLs with user-visible summary.
- Extract playlist entries first, with selectable list, title, duration, and thumbnail.
- Allow selected entries, all entries, and output naming rules.
- Show aggregate progress as a derived summary; each entry retains its own job state.
- Limit concurrency and apply backpressure.
- Handle unavailable/private/deleted entries individually.

## 7. Library

A local view of published files, not a mirror of the source site.

- Grid/list toggle.
- Search and filter by media type, source, date, duration, resolution, and file type.
- Thumbnail and metadata where available.
- Open, share, reveal in folder, rename, and delete with confirmation.
- Missing/moved file state should be shown and can be reconciled.
- Never assume a file still exists just because the DB record exists.

## 8. History

- Search by title/source.
- Filters by date range, status, type and site.
- Sort by recent, title, duration and file size.
- Retry/redownload from a persisted request.
- History clearing is distinct from deleting downloaded files.
- Keep failed attempt diagnostics, with secrets and signed query strings redacted.

## 9. Tools

Only expose tools that have a real engine implementation:
- Metadata inspector/export (JSON and readable text).
- Thumbnail download/export (when a valid thumbnail exists).
- Subtitle downloader.
- FFmpeg conversion/remux.
- Trim/cut only after validated input/output handling.
- Batch import/export.

Each tool needs input validation, progress, cancellation where possible, clear output selection, and test coverage.

## 10. Settings

Organize settings into groups:

### General
- Theme: System / Light / Dark.
- Language.
- Startup behavior where supported.
- Confirm destructive actions.

### Downloads
- Default destination.
- Filename template and collision handling.
- Maximum concurrent downloads.
- Default video/audio preferences.
- Playlist behavior.

### Engine
- App engine version and per-component version.
- Runtime integrity status.
- Update channel and automatic engine update preference.
- Check/repair bundled runtime.
- Diagnostics export with redaction.

### Network and authentication
- Proxy settings only when implemented.
- Cookie profiles and import action.
- Credential storage explanation and clear/remove profile actions.
- Never expose raw cookie values by default.

### Privacy and storage
- Local data directory and storage usage.
- Clear history separately from delete files.
- Log retention and redacted diagnostics.
- No cloud or account requirement.

### About
- App version, platform, architecture.
- Licenses and third-party notices.
- Source repository, release notes, privacy information.

## 11. Interaction and accessibility requirements

- All controls have labels and semantic descriptions.
- Keyboard focus order is logical; visible focus ring.
- Enter submits where appropriate; Escape closes transient overlays.
- Shortcut list discoverable from the app menu.
- Context menus and touch alternatives exist for important actions.
- Tooltips for icon-only desktop controls.
- Do not rely on color alone to express state.
- Support 200% text scaling without clipped critical controls.
- Reduced-motion mode avoids decorative animations.
- Every async operation has loading, success, empty, error, and cancellation states.

## 12. UI acceptance checks

- Home makes the core link-to-download task discoverable without onboarding.
- A first-time user can paste a URL, inspect formats, select a destination, and enqueue.
- A user can understand which engine/runtime is available without needing terminal knowledge.
- Desktop and mobile navigation are separately optimized.
- Queue state and History reflect persisted data after a restart.
- No disabled or unfinished capability is disguised as a working feature.
- All visible values come from app or engine state, not placeholder demo data.
