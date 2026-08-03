# Contributing to miniHA

Thanks for your interest in improving miniHA! This document covers how to get
in touch, how the project is maintained, and what to expect when opening an
issue or pull request.

## Maintainers

miniHA is maintained by **8am GmbH**. For questions that aren't a good fit
for a public issue (e.g. partnership inquiries, or anything you'd rather not
post publicly), reach out at [wakeup@8am.ch](mailto:wakeup@8am.ch).

For security vulnerabilities, see [SECURITY.md](SECURITY.md) instead of
opening a public issue.

## Reporting issues

Before filing a new issue, please search existing issues to avoid
duplicates. When reporting a bug, include:

- The miniHA app version and iOS version.
- Steps to reproduce.
- What you expected to happen vs. what actually happened.
- Relevant logs, with any tokens, URLs, or other credentials redacted.

## Submitting changes

1. Fork the repository and create a branch from `main`.
2. Make your changes, following the existing code style
   (`.swiftlint.yml` governs the Swift code; run SwiftLint before submitting).
3. Keep pull requests focused — one logical change per PR is easier to
   review and merge.
4. Open a pull request describing what changed and why.

## Commit identity

You don't need to use a personal email address to contribute. If you'd
rather not expose one in the public git history, either:

- enable GitHub's `noreply` commit email
  (`git config user.email "<id>+<username>@users.noreply.github.com"`), or
- use a role/bot address if you're contributing on behalf of an
  organization or automation.

## Code of conduct

Be respectful and constructive. Disagreements about code are fine;
personal attacks are not.
