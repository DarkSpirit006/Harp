# Desktop worker — first implementation slice

This directory contains the initial Python desktop-engine boundary. It is a **protocol foundation**, not a finished downloader application: there is no Flutter client, packaging, update system, or successful media-download/device validation yet.

## Requirements

- Python 3.11 or later.
- Optional yt-dlp dependency for extraction and downloads. Without it, `hello`, `version`, and `diagnostics` still work; media tasks fail with `engine_dependency_missing`.
- FFmpeg/FFprobe are optional for the worker process itself, but audio extraction and separate audio/video merging generally need a compatible FFmpeg build.

Install the pinned Python dependency into an isolated environment, then point the Flutter app at that interpreter:

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r engines/desktop_worker/requirements.txt
export MEDIA_WORKER_PYTHON="$PWD/.venv/bin/python"
```

On Windows, use `.venv\\Scripts\\python.exe`. A JavaScript runtime and the matching `yt-dlp-ejs` component may also be required for full support on some sites. Those assets are not bundled or verified in this first slice.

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
{"protocolVersion":1,"requestId":"request-1","command":"enqueue","taskId":"task-1","url":"https://example.org/media","mode":"video","formatId":"137+140","outputDirectory":"/absolute/path/to/downloads"}
```

For v1, `formatId` only accepts a safe format selector composed of IDs joined by `+`; leave it out to use the worker's default video selection. `mode` is `video` or `audio`. Audio may specify `audioFormat` from `mp3`, `m4a`, `opus`, `flac`, or `wav`. These are requests, not guarantees: availability depends on the source and installed post-processing tools.

## Protocol envelope

Every request has `protocolVersion`, `requestId`, and `command`. Every event has `protocolVersion`, `type`, `requestId`, and UTC `timestamp`; task-scoped events also include `taskId` and a per-task monotonically increasing `sequence`. Unknown protocol versions and malformed requests receive a structured `error` event. Input lines are capped at 1 MiB.

Current event families include `accepted`, `engine_version`, `diagnostics_result`, `stage`, `progress`, `metadata`, `extraction_completed`, `completed`, `canceled`, `control_result`, and `error`. Progress values are nullable where the engine cannot provide a measurement. `completed` means yt-dlp returned successfully; the app must still verify the resulting file and destination publication before marking its durable record complete.

The Flutter application/database remains authoritative for desired task state. Worker events are observations and can be lost on process termination. The worker currently keeps task identity and progress sequence in memory only.

## Security and known limits

- Only HTTP(S) URLs are accepted; embedded credentials, localhost names, and non-public IP literals are rejected. This is an initial input guard, not a complete SSRF defense against DNS rebinding or redirects.
- The worker does not accept shell commands or arbitrary yt-dlp arguments. Ordinary requests map to a narrow set of engine options.
- User-selected output directories must be absolute and writable. yt-dlp constructs filenames from sanitized metadata; the app must still validate final paths and apply its own collision policy.
- Playlist downloads, cookies, proxies, subtitles, aria2, update management, robust process-tree termination, and resumable pause are not implemented. Capability reporting reflects this.
- Media extraction and downloads have not been tested against a real service in this environment. Add deterministic local fixtures before relying on site-specific behavior.

## Tests

From the repository root:

```sh
python3 -m unittest discover -s engines/desktop_worker/tests -v
```

Tests use the Python standard library and do not require yt-dlp or network access.
