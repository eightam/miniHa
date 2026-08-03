# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability in miniHA (the iOS app or the
`miniha_qr` Home Assistant integration), please report it privately rather
than opening a public issue.

- **Email:** [wakeup@8am.ch](mailto:wakeup@8am.ch)
- **GitHub Private Vulnerability Reporting:** you can also use the
  ["Report a vulnerability"](../../security/advisories/new) button under this
  repository's Security tab.

Please include:

- A description of the vulnerability and its potential impact.
- Steps to reproduce (proof-of-concept code or a QR/setup payload example is
  helpful, with any real credentials redacted).
- The affected version/commit.

We aim to acknowledge reports within 5 business days and to keep you updated
as we investigate and fix the issue. Please give us a reasonable amount of
time to address the report before any public disclosure.

## Scope

This policy covers the miniHA iOS app and the `miniha_qr` HACS integration
in this repository. It does not cover Home Assistant core or other
third-party integrations — please report those to the appropriate upstream
project.

## Supported Versions

miniHA does not yet maintain multiple release branches. Security fixes are
applied to the latest version on `main`.
