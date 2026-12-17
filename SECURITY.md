# Security policy

Harp is an early prototype and is not yet suitable for handling sensitive credentials or unattended production workloads. Do not submit private media URLs, cookies, authorization headers, or personal data in a public issue.

## Reporting a vulnerability

Until a private security contact is configured for the GitHub repository, do not publish exploitable details in a public issue. If the repository owner has enabled GitHub private vulnerability reporting, use **Security → Report a vulnerability**. Otherwise contact the repository owner through a private channel and include a minimal reproduction, impact, affected revision, and mitigation if known.

## Scope and current safeguards

The desktop worker accepts HTTP(S) URLs, rejects embedded URL credentials and non-public IP literals, and does not execute arbitrary shell commands. These are preliminary safeguards, not a complete SSRF defense. DNS rebinding, redirects, extractor behavior, output-path edge cases, dependencies, and packaged binaries require further review. Cookies, proxy credentials, engine updates, and production signing are not implemented.

Please keep dependencies updated, avoid uploading secrets, and do not treat this prototype as a security-audited product.
