# Contributing to Harp

Thanks for considering a contribution. Harp is an early prototype; the technical specification describes intended architecture, not completed features.

## Before opening a change

- Check existing issues and avoid duplicating work.
- For a substantial change, open an issue or discussion first so the platform and engine boundaries can be agreed on.
- Keep the UI independent of yt-dlp-specific arguments. Extend the typed worker protocol deliberately and version incompatible changes.
- Never add credentials, cookies, signed URLs, private media, signing keys, or local machine paths to commits, fixtures, screenshots, or logs.
- Do not copy Seal or Seal Plus source, branding, icons, or screenshots. Review third-party licensing before adding or distributing dependencies.

## Development checks

Python worker tests require Python 3.11+ and no network access:

```sh
python -m unittest discover -s engines/desktop_worker/tests -v
```

Flutter checks require the platform SDK/toolchain. From `apps/app`:

```sh
flutter pub get
flutter analyze
flutter test
```

Generate the platform runner for your host before building, for example:

```sh
flutter create --platforms=windows --project-name local_media_downloader .
flutter build windows --debug
```

See the root README for setup details and current limitations. Do not use changing third-party media URLs as test fixtures; prefer mocked extractors and deterministic local fixtures with media you are authorized to use.

## Pull requests

Include a concise description, motivation, affected platforms, and test results. Update docs and capability reporting when behavior changes. Do not claim a platform or feature works unless its target-specific test passes. PRs that alter protocol fields should include compatibility tests and a versioning note.
