# Desktop worker — first implementation slice

This directory contains the initial Python desktop-engine boundary. It is a **development protocol foundation**, not a finished downloader application: no private runtime packaging, durable queue, update system, public-service extractor validation, or device validation is implemented. The repository has an unverified Flutter client and a separate UI-preview-only Linux package path.

## Requirements

- Python 3.11 or later.
- The development pin in `requirements.txt` includes yt-dlp 2026.12.12 and its tag-matched `yt-dlp-ejs` 0.9.0. Without yt-dlp, `hello`, `version`, and `diagnostics` still work; media tasks fail with `engine_dependency_missing`.
- yt-dlp JavaScript runtime discovery is disabled unless `HARP_DENO_PATH` names an explicit absolute executable. The worker never permits remote EJS component downloads.
- FFmpeg/FFprobe are not bundled. Protocol downloads require an explicit `HARP_FFPROBE_PATH` so a real media stream is checked before publication; without it the worker disables/rejects downloads. Audio extraction/combined formats additionally require an explicit `HARP_FFMPEG_PATH`. Neither tool is discovered from PATH.

Install the pinned Python dependency into an isolated environment, then point the Flutter app at that interpreter:

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r engines/desktop_worker/requirements.txt
export MEDIA_WORKER_PYTHON="$PWD/.venv/bin/python"
```

On Windows, use `.venv\\Scripts\\python.exe`. The matching `yt-dlp-ejs` Python component is included in the development pins. No JavaScript runtime is bundled: yt-dlp runtime discovery is deliberately disabled unless a developer explicitly configures `HARP_DENO_PATH`, and remote component fetching is disabled. Site support requiring JavaScript will therefore be unavailable unless that exact runtime is separately configured for local development.

## Run

```sh
python3 engines/desktop_worker/worker.py
```

The worker reads one JSON object per line from stdin and writes one JSON event per line to stdout. Stdout is reserved for protocol traffic. No URLs, cookies, or raw exception strings are intentionally emitted in diagnostics. The current worker supports `hello`, `version`, `diagnostics`, `extract`, `enqueue`, `cancel`, and `shutdown`. `pause`, `resume`, and `retry` explicitly return `unsupported` in v1.

Example handshake (input):

```json
{"protocolVersion":1,"requestId":"hello-1","command":"hello"}
```

Example enqueue request:

```json
{"protocolVersion":1,"requestId":"request-1","command":"enqueue","taskId":"task-1","attemptId":"attempt-1","url":"https://example.org/media","mode":"video","formatId":"137","outputDirectory":"/absolute/path/to/downloads"}
```

`attemptId` is optional for older v1 clients; Harp clients send it and task events echo it alongside the per-process `engineSessionId` and monotonic per-task `sequence`. Cancellation may include an `attemptId`; a mismatched attempt is rejected as stale.

`formatId` only accepts a restricted format selector; in the current UI it comes from analyzed format metadata, never from a free-form user field. The UI exposes only DRM-free, single-file formats with both audio and video streams. Downloads require explicit absolute `HARP_FFPROBE_PATH`; the worker invokes that executable with a fixed argv to require at least one audio/video stream before publishing. A developer may separately configure `HARP_FFMPEG_PATH`, but the current UI does not offer audio conversion or stream merging. These environment overrides are development-only and are not a packaged-runtime mechanism.

## Protocol envelope

Every request has `protocolVersion`, `requestId`, and `command`. Every event has `protocolVersion`, `type`, `requestId`, `engineSessionId`, and UTC `timestamp`; task-scoped events include `taskId`, `attemptId`, and a per-task monotonically increasing `sequence`. `engineSessionId` and `attemptId` are additive v1 fields, preserving existing v1 request compatibility. Unknown protocol versions and malformed requests receive a structured `error` event. Input lines are capped at 1 MiB.

Current event families include `accepted`, `engine_version`, `diagnostics_result`, `stage`, `progress`, `metadata`, `extraction_completed`, `completed`, `canceled`, `control_result`, and `error`. Progress values are nullable where the engine cannot provide a measurement. Protocol download tasks require an explicitly configured FFprobe verifier. They write to a per-attempt staging directory, require an identified readable non-empty regular file within that directory, invoke FFprobe using argv (not a shell) to find an audio/video stream, publish using an exclusive collision-safe hard link, then recheck and probe the final file before `completed` is emitted. Direct adapter integration tests may bypass request validation and run without FFprobe; they prove only transfer/staging/file publication. No durable task recovery is implemented.

The Flutter application/database remains authoritative for desired task state. Worker events are observations and can be lost on process termination. The worker currently keeps task identity and progress sequence in memory only.

## Security and known limits

- Only HTTP(S) URLs are accepted; embedded credentials, localhost names, and non-public IP literals are rejected. This is an initial input guard, not a complete SSRF defense against DNS rebinding or redirects.
- The worker does not accept shell commands or arbitrary yt-dlp arguments. Ordinary requests map to a narrow set of engine options.
- User-selected output directories must be absolute and writable. yt-dlp writes under `.harp-staging/<task>-<attempt>` within the destination. The worker checks stage containment and file type/readability/size, sanitizes the basename, and creates final files without overwriting existing paths. This does not eliminate all local symlink/race or filesystem edge cases.
- Playlist downloads, cookies, proxies, subtitles, aria2, update management, robust process-tree termination, and resumable pause are not implemented. Capability reporting reflects this.
- Media extraction and downloads have not been tested against a real service in this environment. Add deterministic local fixtures before relying on site-specific behavior.

## Tests

Offline tests from the repository root:

```sh
python3 -m unittest discover -s engines/desktop_worker/tests -p 'test_worker.py' -v
```

These tests use the standard library and do not require yt-dlp or external network access. The separate pinned-engine integration test generates a local WAV fixture and serves it over loopback; it does not exercise public-site extractors:

```sh
python3 -m pip install -r engines/desktop_worker/requirements.txt
PYTHONPATH=engines/desktop_worker python3 -m unittest discover \
  -s engines/desktop_worker/tests -p 'test_worker_integration.py' -v
```
