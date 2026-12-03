# Architecture

Cobble is a native macOS browser. AppKit owns windows, focus, restoration and
native prompts. SwiftUI renders the browser chrome. Fast ships WebKit. Full
adds Chromium to the same app and workspace, with separate website stores.
See the [Chromium runbook](CHROMIUM.md) for SDK pins and runtime qualification.

| Code | Ownership |
| --- | --- |
| `App/`, `UI/` | Process and window lifecycle, adapter assembly, and chrome |
| `Browser/`, `Domain/` | Shared saved organization, window-local tab state, and durable records |
| `Engine/Contracts/`, `Engine/Shared/` | Engine-neutral page, context and service interfaces and shared adapter code |
| `Engine/WebKit/`, `Engine/Chromium/` | Native page views, website stores, and engine-specific behavior |
| `Persistence/` | Local session, preferences, library, permissions and sync journal |

## Session files

- The workspace lives in `~/Library/Application Support/Cobble`. Quit Cobble
  before restoring recovery files. One process holds the workspace write lock.
- `session.backup.json` holds a recent normal session. A valid migration saves
  the original as `session.pre-migration-*.json`. A corrupt or newer session can
  leave the app browsing in a read-only workspace. A final save failure can
  cancel quit so unsaved changes stay recoverable.
- Recovery opens saved URLs and organization. Unsaved forms and live page state
  depend on the original process. Settings › Advanced exports redacted diagnostics.
- Website stores are separate from session records. Keep the default profile on
  the system WebKit store. `COBBLE_DATA_DIRECTORY` is for isolated fixtures and
  uses nonpersistent WebKit storage. CloudKit sync uses a separate projection.
  See [iCloud sync](docs/features/sync.md).
