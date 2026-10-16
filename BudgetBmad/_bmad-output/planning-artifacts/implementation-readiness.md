---
type: implementation-readiness
date: '2026-10-16'
verdict: CONCERNS
decision: 'rerun 2026-10-16 17:30: CONCERNS, proceed; sprint-status.yaml generated. Fix finding 5 before Story 3.8 starts.'
inputs:
  - specs/spec-budgetmane/SPEC.md
  - specs/spec-budgetmane/game-catalog.md
  - planning-artifacts/architecture/architecture-BudgetMane-2026-10-15/ARCHITECTURE-SPINE.md
  - planning-artifacts/ux-designs/ux-BudgetMane-2026-10-15/{DESIGN,EXPERIENCE}.md
  - planning-artifacts/epics.md
  - planning-artifacts/epics/epic-{1..6}-*.md
---

# Implementation Readiness: BudgetMane

**Verdict: CONCERNS.** Every FR (FR1–FR38, FR32a, FR35a) and UX-DR (1–47) traces to a story, and the spine records the domain rules the stories need. All 6 epic files parse cleanly: 55 stories, no warnings. The findings below should be fixed before sprint tracking is generated.

## Findings (by severity)

### 1. Content dedupe can drop real transactions (high)

- **Resolved 2026-10-16** by `sprint-change-proposal-2026-10-16.md`: content match narrowed to paste, paste-row claim, and post-restore rescan, with one-to-one claiming (Stories 3.5, 3.9, 6.4; spine AD-9, AD-11).

- **Where:** `epics/epic-3-import-from-bank-sms.md` Story 3.9, line 385
- **Issue:** `importSms` skips any message whose `senderKey` and normalized body match an existing row, even when `receivedAtMs` differs. Some bank SMS carry no reference number or balance. Two genuine identical spends (same amount and payee on the same day) would then collapse into one transaction, silently. The spine's inbox `sourceHash` includes `receivedAtMs` to prevent exactly this.
- **Fix:** narrow the content match to the cases it exists for: a paste matching an inbox row (and the reverse), and a rescan after restore. Keep `sourceHash` as the only dedupe key for inbox-to-inbox. Tool: `bmad-correct-course` (it touches Stories 3.5, 3.9 and 6.4 and the spine's AD-9).

### 2. Stories 3.5 and 3.7 depend on Story 3.9, which comes later (medium)

- **Resolved 2026-10-16** by the same proposal: the check lives in Story 3.5; Story 3.7's backfill moved to Story 3.9 behind a post-add hook.

- **Where:** Story 3.5 (line 202), Story 3.7 (line 296)
- **Issue:**
  - Story 3.5's "Already imported" case relies on "the duplicate check in Story 3.9".
  - Story 3.7's acceptance criteria call `scan(full: true, senderKeys: [key])`, but the scanner doesn't exist until Stories 3.8 and 3.9 (the device stories).
- **Fix:**
  - Move the content-dedupe check (as narrowed in finding 1) into Story 3.5's `importSms` path. Story 3.9 then reuses it.
  - Move Story 3.7's backfill criterion into Story 3.9, or reorder Story 3.7 after Story 3.9.

  Tool: `bmad-correct-course`, or a direct edit of the epic file.

### 3. Stories refine the spine without updating it (medium)

- **Resolved 2026-10-16** by the `bmad-architecture` update: the spine adopted every refinement below. Its update2 gate fixes then went further than the stories; see finding 5.

The spine says it decides on conflict, so these stories currently contradict their own authority:

| Story | Refinement | Spine section |
| --- | --- | --- |
| 3.8 | `permanentlyDenied` availability state; `afterId` paging argument on `SmsChannel` | AD-9 Flavors, Kotlin channel |
| 3.9 | `lastScanAt = min(now, largest committed receivedAtMs)`; never past a failed message | AD-9 Scanning |
| 3.9 | content-based dedupe in addition to `sourceHash` | AD-9 Importing (resolved — spine updated) |
| 3.5 | paste hash over the *normalized* body | AD-9 Importing |
| 6.2 | export file name `yyyyMMdd-HHmmss` | AD-11 Export |
| 6.4 | rollback copy, `restore-in-progress` marker, startup recovery added to the fixed restore order | AD-11 Import |
| 1.8 / 4.6 | `swipeHintSeen`, `awardsShelfOpenedAt` added to `AppSettings` | Conventions: Settings (additive; listed only for completeness) |

- **Fix:** update the spine to match these stories (after finding 1 is settled). Tool: `bmad-architecture` (update).

### 4. Minor

- **Undefined device:** Story 2.5's benchmark ("under 50ms on the reference device") doesn't name the device. Name one, or define the threshold for a CI runner.
- **Epics not reviewed:** the last commit is labeled "Epics created - Reviews pending". Consider running `bmad-review` on the epic files before tracking starts.

## Tracking decisions (for the next sprint-planning run)

- **Integration story:** tracked as **Story 3.11** in Epic 3, since Epic 3 is expected to merge after Epic 2. Story 2.12 is not tracked.
- **Story 3.12** (promote banks to verified) is deferred. It is not tracked until bank SMS samples arrive.
- **Epic source:** the sharded `epics/epic-*.md` files. `epics.md` is the index and coverage map.

## Rerun 2026-10-16 17:30

**Verdict: CONCERNS, proceed.** Findings 1–3 are resolved. Shiva chose to generate tracking now (`implementation-artifacts/sprint-status.yaml`, 6 epics, 55 stories, no parse warnings), because fixing the stories below changes acceptance criteria but not story keys.

### 5. Stories lag the spine after its update2 gate fixes (medium)

The spine was edited at 17:16, after the last epic edit at 17:05. The spine decides on conflict, so a developer following these stories' acceptance criteria would build and test the old behavior.

| Story | Story says | Spine says |
| --- | --- | --- |
| 3.8 | `restricted` inferred at API ≥ 33; channel returns a `truncated` flag | API ≥ 35 floor plus `packageSource`; returns `{messages, truncated, next?}`; cursor is the last *examined* row; examine cap |
| 3.9 | paging passes the last message's `(receivedAtMs, id)`; no processed/failed definition | Dart passes `next` back unchanged; processed vs failed defined; pending backfills; `senderKeys` ignored during the post-restore rescan; only unrestricted scans set `lastScanAt` |
| 3.10 | restricted-settings guidance for "Android 13+" | API 35 floor; `smsPermissionAsked` / `smsRationaleSeen`; `requestSmsPermission` only via `SmsImportNotifier` |
| 6.4 | copy the database, then write the marker; no WAL handling | `VACUUM INTO` temp file + fsync + rename, then marker; delete `-wal`/`-shm`/`-journal`; `BackupService` owns `restoringProvider`; holds the scan lock; rollback split by step; recovery only restores a copy that passes `integrity_check` |
| `epics.md` | AD-9 / AD-11 summaries | stale |

- **Fix:** bring the stories in line with the spine before Story 3.8 starts. Use `bmad-correct-course` or edit the epic files directly. Also update the device prerequisite: "Android 13+ test device" becomes Android 15+ for the restricted-settings path.

### Open from earlier

- Finding 4 is unchanged: Story 2.5's reference device is unnamed, and the epics haven't had a `bmad-review` pass.

### Tracking notes

- Stories 2.12 and 3.12 are in `sprint-status.yaml` as `backlog` with comments: 2.12 is not tracked (superseded by 3.11), and 3.12 is deferred. The status vocabulary has no `deferred` value, and regenerating would re-add any removed entry.
