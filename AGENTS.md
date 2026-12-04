# Cobble

Use the public `ignaciojuarez/cobble-browser` repo and T3 worktrees. Prefer
native APIs and small changes. Run `./Scripts/test.sh`; for SDK changes also
run `swift test`. [Chromium setup](CHROMIUM.md) covers matching the SDK and
runtime.

Review staged content and new files before publishing. Keep credentials, private
URLs, browser data, local evidence and build outputs out of Git. Send owner
questions through `kiwi-ask`. Track open work in PRs or public issues
(`waiting`/`later`) and put decisions in the PR description. Issues are public:
never put owner questions or business, legal, money or personal items in them.

Preserve the default WebKit store and user data. Private tabs never enter session
snapshots. Engine types stay in `Engine/` adapters (`Scripts/test_source_policy.py`). Keep capture and audio-mute
privacy boundaries in their adapters. Use the [feature contracts](FEATURES.md)
for product scope and [Apple browser approval](docs/features/apple-browser.md)
for the dated authentication decisions.

A release includes the public Full build and signed update feed. Follow the
[update runbook](docs/features/updates.md). Close qualification issues only
with the evidence each names.
