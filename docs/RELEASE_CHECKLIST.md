# Release readiness checklist

Harp is not release-ready. Use this checklist before publishing builds or claiming supported platforms.

## Repository and product identity

- [ ] Choose a final product name after trademark, domain, and app-store searches; Harp is provisional.
- [ ] Confirm the rights-holder can license all Harp-owned source, including imported/generated code and contributor assignments.
- [ ] Only after rights are confirmed, record the owner's GPL-3.0-or-later selection in canonical license/copyright notices; contributor-list evidence alone is not proof of title.
- [ ] Add complete third-party notices, source/provenance information, and FFmpeg build configuration for every release asset.
- [ ] Configure repository owner/contact and private vulnerability reporting.

## Application and platforms

- [x] Check in the Flutter 3.50.3 Linux runner; a legacy script can assemble an explicitly UI-only Debian preview, but CI no longer creates or uploads it and it is not a downloader.
- [ ] Add reviewed platform runners and packaging for each platform only after its engine integration is implemented.
- [ ] Add durable SQLite persistence and tested migrations.
- [ ] Implement Android Kotlin engine adapter, background lifecycle, notifications, MediaStore/SAF publishing, and API/ABI tests.
- [ ] Bundle or document a reproducible desktop engine runtime (Python, yt-dlp, EJS, JavaScript runtime, FFmpeg/FFprobe).
- [ ] Run target-specific tests on Windows, Linux, macOS, Android physical devices, and each shipped architecture.
- [ ] Verify downloaded and published files before marking tasks complete.

## Security and distribution

- [ ] Complete threat modeling, dependency review, SBOM, license scan, and binary provenance review.
- [ ] Verify signed update manifests and rollback behavior before implementing updates.
- [ ] Configure protected signing secrets; never store signing material in the repository.
- [ ] Sign Windows/macOS releases as appropriate; notarize macOS distribution.
- [ ] Validate Android target SDK, store policies, UIDT/FGS behavior, permissions, and interruption recovery.
- [ ] Run accessibility, privacy, and data-retention reviews.
