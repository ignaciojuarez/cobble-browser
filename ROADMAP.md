# Roadmap

Direction only. Work in progress lives in T3 threads and open PRs; decisions and
history in PR descriptions and commits; waiting and later work in
[GitHub Issues](https://github.com/ignaciojuarez/cobble-browser/issues) labelled
`waiting` or `later`; owner questions go to `kiwi-ask`, never public issues.

## What and why

A native macOS 26+ browser that feels like part of the Mac: sidebar-first
organization (favorites, pins, spaces, folders), modest resource use, and
recoverable state. WebKit is the default engine; an optional Chromium runtime
(Full) covers sites WebKit cannot. No AI chrome, telemetry or password vault.

## Milestones

1. **Daily use**: core browsing, recovery, organization, data and privacy
   behavior qualified by hand, with measured resource budgets and seven
   consecutive days without data loss.
2. **Public beta**: Developer ID signed, notarized builds with a tested signed
   update path (Sparkle) and rollback.
3. **Full engine**: Chromium qualified on the exact shipped artifact, with owned
   security-update maintenance.
4. **Later**: optional iCloud sync and advanced surfaces (peek, archive, split
   view) once the above hold.

A build or green test run does not close a milestone. Each needs manual or
signed-build evidence, recorded in the matching issue before it is closed.
Implemented capabilities: [FEATURES.md](FEATURES.md). Engine build details:
[CHROMIUM.md](CHROMIUM.md).
