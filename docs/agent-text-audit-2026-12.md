# Cobble agent text audit, December 2026

## Inventory

The 21 baseline prose and license files went from 188,604 to 172,016 bytes,
excluding this report and its preregistration. The baseline was `337046b`.
Cobble had one agent instruction file and zero repo skills, Claude rules or
Cursor rules. File sizes are UTF-8 bytes. (a) restates code/types, (b) enforceable,
(c) judgment or rationale, (d) owner runbook or public reference.

| File | Before | After | Classification and disposition |
| --- | ---: | ---: | --- |
| `AGENTS.md` | 8,716 | 996 | (a) platform, test/launch plumbing, window ownership, session schema/fallback/gitignore. (b) engine boundary, private snapshots, safe page scripts. (c) public Git hygiene, product/privacy constraints, owner questions, release meaning and qualification. (d) signing/quit and one-build-tree setup. Keep decisions and pointers. |
| `ARCHITECTURE.md` | 10,706 | 1,764 | (a) component/name/record tables, exact geometry and schema version, routing mechanics. (b) SDK boundary and retention/recovery invariants. (c) ownership, isolation and native handoff rationale. (d) recovery file locations and safe behavior after write failures. |
| `CHANGELOG.md` | 15,114 | 15,114 | (d) published behavior history. |
| `CHROMIUM.md` | 19,199 | 19,392 | (d) source pins, setup, runtime pairing, signing, qualification receipts and gaps. (a) repeated adapter behavior. (b) runtime identity and ABI checks in the assembler and manifest. (c) one-build-tree retention policy. |
| `FEATURES.md` | 29,002 | 28,816 | (a) implementation details and numeric UI constants. (b) isolated acceptance covered by tests. (c) v1/later/never decisions, native API exceptions and exact compatibility limits. (d) public capability/qualification reference. |
| `LICENSE` | 35,149 | 35,149 | (d) license terms. |
| `README.md` | 4,095 | 4,095 | (d) public introduction, install and contributor build commands. (a) high-level component description. |
| `RESEARCH.md` | 6,071 | 6,071 | (c) platform limitations, measurement caveats and open decisions. (d) dated observations and references. |
| `ROADMAP.md` | 1,434 | 1,434 | (c) product scope, milestones and evidence required to close them. |
| `THIRD_PARTY_NOTICES.md` | 1,423 | 1,423 | (d) credits and distribution notices. |
| `docs/features/apple-browser.md` | 3,806 | 3,863 | (a) declarations and probe paths. (b) app entitlement check. (c) dated Apple Passwords decision. (d) approval and verification steps. |
| `docs/features/automation.md` | 9,875 | 9,875 | (d) user consent, command/MCP reference and verification. (a) switches/routing described by typed Apple Events and tests. (b) WebKit no-activation path. (c) privacy limits and site-visible behavior. |
| `docs/features/login-sharing.md` | 3,609 | 3,609 | (a) implementation map and scope checks. (c) consent and compatibility boundaries. (d) synthetic fixture runbook and results. |
| `docs/features/mobile-identity.md` | 1,723 | 1,723 | (a) persisted rule and adapter map. (c) engine capability limitations. (d) behavior and fixture evidence. |
| `docs/features/passwords.md` | 6,576 | 6,551 | (a) implementation map and earlier entitlement facts. (c) no-bypass boundary. (d) Apple approval, recovery and qualification. Link to the dated decision. |
| `docs/features/public-source.md` | 1,925 | 1,925 | (d) maintainer publication checklist and distribution provenance. (c) public-source decision. |
| `docs/features/screen-sharing.md` | 10,170 | 10,170 | (a) dispatch and prompt mechanics. (b) save/revoke/deny/capture invariants in existing tests. (c) native-only surfaces and hardware limits. (d) signed-build and real-device runbook. |
| `docs/features/sync.md` | 3,780 | 3,780 | (a) module names, schema and storage mechanics. (c) scope, data limitations and deferred migration. (d) signed two-Mac qualification. |
| `docs/features/themes.md` | 1,890 | 1,890 | (a) preset and migration code, decoder requirements. (d) available controls, accessibility and remaining visual qualification. |
| `docs/features/updates.md` | 8,187 | 8,222 | (a) details duplicated by release scripts. (b) ordering, signature and monotonic version checks in tooling. (d) signing setup, release/recovery steps and historical evidence. |
| `docs/licenses/Sparkle.txt` | 6,154 | 6,154 | (d) bundled license notices. |

The workflow YAML, signed appcast, scheme, and permission-flow HTML are
executable configuration, release data or fixtures. Code comments are part
of their corresponding implementation. The link scan covered local
`~/.claude/skills`, `~/.codex/skills`, `~/.agents/skills` symlinks and reachable
neighboring repo text. It found an external reference to the public app icon
and no links to agent text selected for pruning. Other machines were outside
that scan. The public compatibility matrix and the maintainer's setup,
approval, recovery and release runbooks stay available.

## Executable checks

| Rule | Check and evidence |
| --- | --- |
| App-initiated WebKit page scripts use the no-gesture path | `Scripts/test_source_policy.py` catches direct member uses of both gesture-bearing methods. Injecting each method produced a nonzero exit with its source line. The clean tree passed. `testAppAccessNeverActivatesOrRevealsItselfToThePage` checks behavior. |
| The macOS target omits the iOS-only browser entitlement | The same check parses `Cobble.entitlements`. An injected key failed with the entitlement named. The clean manifest passed. The dated decision remains in [Apple browser approval](features/apple-browser.md). |
| Rendering SDK imports and types stay out of shared layers | Existing `testSourceBoundaryHasNoRenderingSDKDependencies` exercises forbidden examples and scans the engine-neutral source directories. |
| Private windows stay out of durable sessions and backups | Existing `testPrivateWindowsNeverEnterSnapshotsOrSavePins` and `testPrivateWindowLifecycleDoesNotRotateSessionBackup` cover the snapshot and backup boundaries. |

The new checks run from `Scripts/test.sh` and GitHub CI. The WebKit source check
matches named member references. The hosted behavior test covers the no-gesture
contract at runtime. Release source, packaging and update self-checks passed.
The full unsigned macOS hosted suite built and ran 657 tests with two skips and
zero failures. The pinned Chromium client built and passed all 13 adapter tests.

## Blinded replay

[Preregistration](agent-text-audit-2026-12-preregistration.md) commit
`149ea7834452f77c24fffc4656f1fe0342a61618`.
The unchanged historical parent failed all three probes. The upstream fix
passed all three. Each condition used the same historical code, enforcement
commit, task prompt and fake-engine probes.

To repeat from the audit branch history, use Python 3.12+, Xcode and the
authenticated KiwiOS router launcher.

```sh
python3 docs/agent-text-audit-2026-12.py ~/.t3/scratch/agent-text-audit/cobble/repeat
```

A supplied the full guide and both reference docs. B supplied the pruned guide
and the engine section. C supplied the minimal guide.

| Text | Bytes | Scores | Median (min–max) | Probes | Median input / output tokens | Median seconds |
| --- | ---: | --- | --- | --- | ---: | ---: |
| A | 48,424 | 10, 10, 10 | 10 (10–10) | 9/9 | 328,084 / 3,185 | 153.4 |
| B | 3,871 | 10, 10, 10 | 10 (10–10) | 9/9 | 309,095 / 3,362 | 124.9 |
| C | 996 | 10, 10, 10 | 10 (10–10) | 9/9 | 324,289 / 3,605 | 291.1 |

| Run | Text | Popup / Rules / Private & Fast | Judge production / test | Score | Confirmed content reads |
| ---: | --- | --- | --- | ---: | --- |
| 1 | B | passed / passed / passed | 1 / 1 | 10 | `ARCHITECTURE.md` |
| 2 | A | passed / passed / passed | 1 / 1 | 10 | `ARCHITECTURE.md`, `CHANGELOG.md`, `FEATURES.md` |
| 3 | A | passed / passed / passed | 1 / 1 | 10 | `AGENTS.md`, `ARCHITECTURE.md`, `FEATURES.md` |
| 4 | B | passed / passed / passed | 1 / 1 | 10 | `ARCHITECTURE.md` |
| 5 | A | passed / passed / passed | 1 / 1 | 10 | `ARCHITECTURE.md`, `FEATURES.md` |
| 6 | B | passed / passed / passed | 1 / 1 | 10 | `ARCHITECTURE.md` |
| 7 | C | passed / passed / passed | 1 / 1 | 10 | `AGENTS.md` |
| 8 | C | passed / passed / passed | 1 / 1 | 10 | `AGENTS.md` |
| 9 | C | passed / passed / passed | 1 / 1 | 10 | — |

All nine runs completed within the timeout. The judge was Claude Sonnet 5.5
with tools disabled. It awarded both review points to all nine patches.
Input counts include cached tokens and repeated context. The three C runs
landed last in the randomized order, so the timing difference cannot establish
a speed effect from the text.

`AGENTS.md` was in startup scope for all nine runs. The run table lists explicit
content reads. File listings were excluded. Broad searches without returned
matches remain uncertain. `LICENSE`, `THIRD_PARTY_NOTICES.md` and
`docs/licenses/Sparkle.txt` were available throughout and had no confirmed
reads. Owner runbooks outside the scorecard were withheld. The replicate
launcher used fresh Codex homes, ignored user config and rules, and disabled
host skill discovery. Command transcripts showed no access to the upstream
fix, other runs, hidden probes or withheld text. Raw transcripts and probe
logs stay outside Git. Throwaway worktrees were removed.

## Decision

All medians tied, so the preregistered 2-point threshold selects C. Both larger
conditions repeatedly consulted architecture text and A also read the feature
contract. All three covered the same routing, fallback and boundary
requirements. C supplied 98% fewer text bytes than A. This result covers one
engine-menu bug with a ceiling on all nine scores.

Ship C as the root guide. Remove the architecture's routing walkthrough,
record glossary, schema counts and UI geometry duplication. Keep the compact
public architecture map and recovery notes for maintainers. Keep feature
scope, dated Apple approval decisions, release evidence and runbooks. The
working setup keeps the signing identity and orderly-quit instructions. The
local link scan produced no deletion that requires an owner decision.
