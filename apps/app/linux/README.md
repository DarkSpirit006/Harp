# Linux runner provenance

This runner is based on the official Flutter 3.50.3 Linux application template at `packages/flutter_tools/templates/app/linux.tmpl` in the `flutter/flutter` repository. The template was checked in as Harp source instead of generating a temporary runner during CI. The executable name is `local_media_downloader`; the product UI title is Harp. The application ID is currently provisional (`com.darkspirit006.harp`) and must be reviewed before store/release use.

The runner builds the Flutter UI only. It does not bundle the desktop worker, Python, yt-dlp, EJS, Deno, FFmpeg/FFprobe, a database, or any signed runtime manifest. Therefore any Linux package produced by the development workflow is explicitly a UI-preview package, not a downloader release and not evidence of a self-contained engine.

The included template files come from Flutter's BSD-3-Clause licensed project; see `THIRD_PARTY_NOTICES.md` and the upstream source link there.
