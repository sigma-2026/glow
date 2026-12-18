# Security Policy

## Privacy & Threat Model

Glow is a **100% offline, local-first** application:

- No user accounts or backend servers
- No analytics, telemetry, or third-party trackers
- No `INTERNET` permission on Android
- All records and photos are stored inside the app's private sandbox directory
- System auto-backup is disabled on both Android and iOS (see [docs/privacy-backup.md](docs/privacy-backup.md))

## Reporting a Vulnerability

If you discover a security or data-integrity issue (for example: backup/import path traversal, accidental data loss, or sensitive file exposure), please **do not** open a public issue.

Instead, report it privately via **GitHub Security Advisories** on this repository (`Security` → `Advisories` → `Report a vulnerability`).

Please include:

- App version and commit hash (if built from source)
- Device OS version
- Steps to reproduce or proof of concept
- Potential impact

We aim to acknowledge reports within a few days and coordinate a fix before public disclosure.
