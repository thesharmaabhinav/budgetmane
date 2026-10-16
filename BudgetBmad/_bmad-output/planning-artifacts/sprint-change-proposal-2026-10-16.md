---
type: sprint-change-proposal
date: '2026-10-16'
project: BudgetMane
trigger: 'implementation-readiness.md findings 1 (high) and 2 (medium)'
scope: Minor
mode: Incremental
status: approved
approved: '2026-10-16'
applied: '2026-10-16'
---

# Sprint Change Proposal: Narrow SMS content dedupe

## 1. Issue Summary

**Problem.** Story 3.9 (line 385) makes `importSms` skip any message whose `senderKey` and normalized body match an existing row, even when `receivedAtMs` differs. Some bank SMS carry no reference number or balance, so two genuine identical spends (same amount and payee on the same day) collapse into one transaction, silently. This defeats the inbox `sourceHash`, which includes `receivedAtMs` precisely to keep such messages apart.

**Related ordering defect.** Story 3.5's "Already imported" case relies on "the duplicate check in Story 3.9", and Story 3.7 calls `scan(full: true, senderKeys: [key])`; both depend on Story 3.9, which comes later.

**Discovery.** Found by the implementation readiness check on 2026-10-16 (`implementation-readiness.md`, findings 1 and 2), before any implementation started. No code, no sprint status.

**Additional gap found during analysis.** Narrowing alone still lets one existing row absorb several identical messages (one paste matching two genuine inbox SMS; one restored row matching a new payment that arrived after the backup). The fix adds one-to-one claiming.

## 2. Impact Analysis

| Area | Impact |
| --- | --- |
| Epic 3 | Still completable as planned. Stories 3.5, 3.7 and 3.9 acceptance criteria change. No reordering. |
| Epic 6 | Story 6.4 sets a new post-restore flag and rewords its dedupe reliance. |
| Epics 1, 2, 4, 5 | None. |
| Spec (FR11, FR13) | No change. Both remain satisfied; FR11's intent is better protected. |
| Architecture spine | AD-9 Importing gains the content-match rule; AD-9 Scanning and AD-11 Import step 5 gain `rescanAfterRestore`. |
| UX | None. "Already in your Inbox." and "Already imported." are unchanged. |
| Schema | One additive `AppSettings` bool, `rescanAfterRestore` (default false). No table or column changes; claiming reuses `sourceHash`. |
| Other | `epics.md` AD-9 and AD-11 summaries; `implementation-readiness.md` resolution notes. |

## 3. Recommended Approach

**Direct adjustment** of existing stories and the spine.

- **Rule.** Content match (same `senderKey` + normalized body) applies only to:
  1. a paste against any existing row (null `senderKey` → `sourceHash` only);
  2. an inbox message against an unclaimed paste row;
  3. an inbox message during the post-restore rescan, against an `origin = sms` row whose `occurredAt` is in the window and whose `sourceHash` matches no message in that window.
- **Claiming.** A match in case 2 or 3 replaces the row's `sourceHash` with the inbox message's, so each row absorbs at most one message and retries find it by hash. A paste row is unclaimed while its `sourceHash` equals the paste hash recomputed from `sender` and `rawBody`.
- **Ownership.** Story 3.5 owns cases 1 and 2 (testable without a device). Story 3.9 owns case 3, the `rescanAfterRestore` flag, and the sender backfill moved from Story 3.7.

| | |
| --- | --- |
| Effort | Low (document edits only) |
| Risk | Low |
| Timeline | No change |
| Rejected | Rollback (nothing built); MVP review (scope unaffected); reordering Story 3.7 after 3.9 (would block a non-device story behind device stories) |

## 4. Detailed Change Proposals

### 4.1 Stories

#### Story 3.5: Paste an SMS (acceptance criteria, replace lines 200–203)

OLD:

```
**Given** the same text from the same sender is pasted twice, or the message was already imported from the inbox
**When** the second paste is submitted
**Then** no second row is created (the duplicate check in Story 3.9 applies to pastes too)
**And** the user is told "Already in your Inbox." when the existing row is in review, or "Already imported." otherwise
```

NEW:

```
**Given** a pasted message with a valid `senderKey`
**When** an existing row of any origin and status has the same `senderKey` and the same normalized body
**Then** no row is created, and the user is told "Already in your Inbox." when that row is in review, or "Already imported." otherwise
**And** a paste with a null `senderKey` is matched by `sourceHash` only, so pasting the same text from the same sender twice still creates one row

**Given** an inbox message reaches `importSms` (`origin = sms`) with a new `sourceHash`
**When** an unclaimed paste row has the same `senderKey` and normalized body
**Then** no row is created, and the paste row is claimed: its `sourceHash` is replaced with the inbox message's `sourceHash`, so one paste absorbs at most one inbox message
**And** a paste row is unclaimed while its `sourceHash` still equals the paste hash recomputed from its `sender` and `rawBody`

**Given** two inbox messages with the same `senderKey` and body but different `receivedAtMs`
**When** they are imported outside a post-restore rescan
**Then** two rows are created; `sourceHash` is the only duplicate check between inbox messages (the post-restore exception is in Story 3.9)
**And** `importSms` tests, which call it directly without the SMS channel, cover: paste twice; paste after an inbox import; an inbox import after a paste; two identical inbox messages after one paste (one is absorbed, one becomes a new row); two identical inbox messages with no paste (two rows); and an ignored row that stays ignored
```

Rationale: fixes finding 1 for normal operation and removes Story 3.5's forward dependency on Story 3.9.

#### Story 3.9: Scan the SMS inbox

Header (line 356), OLD:

```
**Shared files:** `lib/state/sms/sms_import_notifier.dart`, `transaction_repository.dart` (`importSms`), Inbox app bar, Home and Inbox pull-to-refresh
```

NEW:

```
**Shared files:** `lib/state/sms/sms_import_notifier.dart` (including the optional `senderKeys` filter on `scan`), `transaction_repository.dart` (`importSms` post-restore match), `AppSettings` (`rescanAfterRestore`), Inbox app bar, Home and Inbox pull-to-refresh, Senders screen add action (backfill hook)
```

Acceptance criteria (replace lines 384–387), OLD:

```
**Given** a message about to be imported (from the inbox or a paste)
**When** an existing row of any status has the same `senderKey` and the same normalized body (Story 3.5)
**Then** `importSms` skips it, even though its `sourceHash` differs
**And** tests cover paste then full scan, a restore then full scan where the restored device's messages have shifted `receivedAtMs`, and an ignored row that stays ignored in both cases
```

NEW:

```
**Given** an inbox message
**When** it is imported
**Then** `importSms` applies Story 3.5's checks (`sourceHash`, then the paste-row claim) and nothing more, except in a post-restore rescan

**Given** `rescanAfterRestore` is set (by Story 6.4)
**When** a scan runs
**Then** it runs as a full scan, reads every page of the window before importing, and skips an inbox message with a new `sourceHash` when an existing `origin = sms` row (any status) has the same `senderKey` and normalized body, an `occurredAt` inside the window, a `sourceHash` that matches no message in this window, and no claim yet from an earlier message in this rescan
**And** the match claims that row by replacing its `sourceHash` with the message's, so each restored row absorbs at most one message, and a retry finds it by `sourceHash`
**And** `rescanAfterRestore` is cleared only when the scan commits with no failed message
**And** `rescanAfterRestore` is a new `AppSettings` bool (default false) added by this story
**And** tests cover: a restore then a full scan where the device's messages have shifted `receivedAtMs`; two identical restored rows matched to two identical device messages; a third identical device message, newer than the backup, that becomes a new row; an ignored restored row that stays ignored; and a failed message whose retry still matches

**Given** a sender has just been added or re-enabled on the Senders screen (Story 3.7)
**When** SMS is `available`
**Then** `scan(full: true, senderKeys: [key])` runs a 90-day scan limited to that `senderKey`, without changing `lastScanAt`, so its history is imported (incremental scans alone would only see messages after `lastScanAt`)
```

Rationale: keeps content match only where `receivedAtMs` can legitimately shift; one-to-one claiming protects payments newer than the backup; retries stay in post-restore mode; takes over Story 3.7's backfill.

#### Story 3.7: Senders screen

Header (line 273), OLD:

```
**Shared files:** You section registration, `lib/ui/screens/senders/**`, `lib/state/sms/sms_import_notifier.dart` (optional `senderKeys` filter on `scan`)
```

NEW:

```
**Shared files:** You section registration, `lib/ui/screens/senders/**`
```

Acceptance criteria (replace lines 294–296), OLD:

```
**Given** a sender has just been added or re-enabled
**When** SMS is `available`
**Then** `scan(full: true, senderKeys: [key])` runs a 90-day scan limited to that `senderKey`, without changing `lastScanAt`, so its history is imported (incremental scans alone would only see messages after `lastScanAt`)
```

NEW:

```
**Given** a sender has just been added or re-enabled
**When** the add action completes
**Then** the screen exposes a single post-add hook, which Story 3.9 uses to import that sender's history; this story ships with the hook doing nothing
```

Rationale: removes the dependency on a scanner built later (finding 2).

#### Story 6.4: Restore a backup

Step 6 (line 148), OLD:

```
6. Reconcile `readSms` with the actual permission and flavor, clear `lastScanAt`, and run `SenderRepository.applyRegistry()`.
```

NEW:

```
6. Reconcile `readSms` with the actual permission and flavor, clear `lastScanAt`, set `rescanAfterRestore`, and run `SenderRepository.applyRegistry()`.
```

Line 154, OLD:

```
**And** because `lastScanAt` is cleared, the next scan is a full 90-day scan, and Story 3.9's duplicate check keeps it from re-adding restored or ignored messages
```

NEW:

```
**And** because `lastScanAt` is cleared and `rescanAfterRestore` is set, the next scan is a full 90-day post-restore rescan, and Story 3.9's post-restore match keeps it from re-adding restored or ignored messages, while a message newer than the backup is still imported
```

Rationale: Story 6.4 is the single setter of the flag; wording matches the narrowed rule.

### 4.2 Architecture (ARCHITECTURE-SPINE.md)

- **AD-9 Importing:** insert after the "Both store `rawBody`…" bullet:

  ```
      - **Content match** (same `senderKey` and normalized body, ignoring `sourceHash`) applies only in three cases:
        1. A paste against any existing row. A paste with a null `senderKey` uses `sourceHash` only.
        2. An inbox message against an unclaimed paste row.
        3. An inbox message during the post-restore rescan, against an `origin = sms` row whose `occurredAt` is in the window and whose `sourceHash` matches no message in that window.
        A match in case 2 or 3 claims the row by replacing its `sourceHash` with the inbox message's, so each row absorbs at most one message. Between inbox messages, `sourceHash` is otherwise the only duplicate key, so identical messages at different times stay separate rows.
  ```

- **AD-9 Scanning:** append "While `rescanAfterRestore` is set, every scan is full and post-restore; the flag is cleared only when a scan commits with no failed message."
- **AD-11 Import, step 5:** "clear `lastScanAt`, and run…" → "clear `lastScanAt`, set `rescanAfterRestore`, and run…".

Rationale: the spine decides on conflict, so the stories must not refine it silently. This resolves the "content-based dedupe" row of readiness finding 3 only. The rest of finding 3 is left for the planned `bmad-architecture` update.

### 4.3 Other documents

- **epics.md** AD-9 summary (line 148): append "Content match (`senderKey` + normalized body) only for a paste, an inbox message vs an unclaimed paste row, and the post-restore rescan; a match claims the row (takes over its `sourceHash`), so one row absorbs one message."
- **epics.md** AD-11 summary: "clear `lastScanAt`" → "clear `lastScanAt`, set `rescanAfterRestore`".
- **implementation-readiness.md:** add "Resolved 2026-10-16" notes under findings 1 and 2, and mark the 3.9 content-dedupe row of finding 3 "(resolved — spine updated)". Verdict stays **CONCERNS** (rest of finding 3 and finding 4 still open).

## 5. Implementation Handoff

**Scope: Minor.** Document edits only; no code exists yet.

| Who | Responsibility |
| --- | --- |
| Developer agent (or Shiva directly) | Apply sections 4.1–4.3 to the epic files, spine, `epics.md`, and readiness report. |
| `bmad-architecture` (update) | Resolve the rest of readiness finding 3 (normalized paste hash, `afterId`, `permanentlyDenied`, `lastScanAt = min(...)`, export file name, restore marker, settings fields). |
| `bmad-sprint-planning` | Rerun after finding 3 and finding 4 are settled. |

**Success criteria**

- No story or spine rule compares content between inbox messages outside the post-restore rescan.
- Every content match outside a paste claims its row, so no row absorbs more than one message.
- Story 3.5 and Story 3.7 reference no later story for behavior they need.
- Story 6.4 and AD-11 both set `rescanAfterRestore`; Story 3.9 and AD-9 both define when it clears.
- The epic files still parse cleanly (55 stories).
