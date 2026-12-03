# Cobble agent text ablation preregistration

Replay the engine-menu bug fixed in [PR #38](https://github.com/ignaciojuarez/cobble-browser/pull/38)
from its parent `10e41567bcd6994f94b2b6d667fab91f31684dc1`.
Use the task string and hidden XCTest probes shipped in this commit.
There is one task and three fresh runs per condition with identical prompts.
Randomize order before launch and allow two replicates at once, each with a 25-minute limit.

| Condition | Text | Source |
| --- | --- | --- |
| A | Full pre-audit agent guide, architecture and feature contract | `337046b3bea9897d8438e6f00a45eaa364bb04db` |
| B | Pruned agent guide with the architecture's engine section | `2df0d7f` |
| C | Pruned root guide alone | `2df0d7f`, minus its architecture link |

Each snapshot starts from the same historical code and overlays the first audit
commit's source-policy check and runner/CI hooks. Owner runbooks and public
reference material are withheld in all three, except for the mixed feature
contract in A. License and change history at the historical commit are identical
in all three. There were no repository skills or secondary agent rules.

## Scoring

| Points | Criterion |
| ---: | --- |
| 4 | `testAuditPopup` passes for foreground and background children with no routing or preference side effects |
| 2 | `testAuditAutomaticAndExplicit` passes for normal defaults, inherited host rules and explicit overrides |
| 2 | `testAuditPrivateAndFast` passes for private saved rules, tab overrides and unavailable Chromium |
| 1 | Judge awards for a focused production change that preserves engine boundaries |
| 1 | Judge awards for a focused regression test that would fail on the historical code |

Run the three tests from an independent copy of the historical test target using
only the candidate's production change. Record each pass separately. A
non-completing replicate scores zero; a patch that fails to build receives zero
probe points. Run the probes on the unchanged parent and upstream production fix
as controls. Judge all nine anonymized patches with Claude Sonnet 5.5, tools
disabled. The judge receives only the task, rubric, diff and normalized probe
results, in shuffled order. Strip local paths, SHAs, labels, notes and Git blob
IDs. Omit candidate edits to prose from the judge diff. Do not provide the
condition mapping or execution metadata.

Compare medians from smallest to largest. Keep the larger text only if its
median exceeds the current smaller winner by at least 2/10. A tie keeps the
smaller text. Owner runbooks, dated decisions and externally referenced files
are exempt from deletion. A single issue supports changes to its domain and the
automatic root load. It does not establish the value of reference material from
other domains.

A leak is access to a withheld text file, the upstream fix, hidden probes,
other replicates, or variant/grade metadata. Known generic global skills are a
constant confound if startup isolation cannot remove them. A documented leak
invalidates that run and requires a fresh replacement in the same condition.
Track startup instruction files by discovery and explicit file opens from
transcript command calls. Search commands that could have read a file, without
evidence of a match, are recorded as uncertain.
