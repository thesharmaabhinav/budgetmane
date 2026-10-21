---
status: resolved
---

# BMad Build Auto Result

Status: blocked
Blocking condition: unresolved intent: the Story 3.2 bank list cannot be fixed from the intent and RBI sources (step-01, 2026-10-21)

## Unresolved questions

1. **Foreign banks.** The AC says to include "foreign banks with Indian retail operations", and also that the bank count equals the source list's entry count. The RBI lists 44 foreign banks and marks none as retail; the only split is 42 branches and 2 wholly owned subsidiaries (DBS Bank India, SBM Bank India). Should the registry hold all 44, or a filtered subset? If filtered, by which source and rule, and what count goes in the header?
2. **Source list and its date.** Neither RBI page states an "as on" date. One is "Banks in India" (rbi.org.in/commonman/English/Scripts/BanksInIndia.aspx). The other is "List of Scheduled Commercial Banks" (rbi.org.in/scripts/bs_viewcontent.aspx?Id=3657, which links a PDF with no date verified). Which document is canonical, and what date should the header record (for example, the PDF's date, or a retrieval date)?
3. **Jio Payments Bank.** It is in the Banks in India address section, but not in the List of SCBs or the Banks in India summary. Include it or not?
4. **Local area banks.** Coastal LAB and Krishna Bhima Samruddhi LAB are scheduled commercial banks, but not in the AC's category list. Include them or not?
5. **Sender-key sources.** Do sender IDs from TRAI/DLT header lists or third-party compilations count as a "bank's published sender IDs"? Or only the bank's own website or a real redacted sample? This decides how many of the roughly 92 banks get keys, and so which banks Story 3.4 seeds for capture.

## Evidence

- Story 3.2 ACs: `planning-artifacts/epics/epic-3-import-from-bank-sms.md` lines 108–140. AD-9 Bank registry is in the spine, line 183. SPEC.md line 87 defines "every Indian bank".
- RBI List of SCBs (Id=3657) gives 12 public sector, 21 private, 11 small finance, 4 payments and 44 foreign, 92 in total; it does not list RRBs or local area banks.
- RBI Banks in India adds 2 local area banks and Jio Payments Bank (address section only), plus 28 RRBs.
- Kharcha has no bank registry, only three hardcoded senders in `kharcha/mobile/src/lib/model.ts`: `HDFCBK`, `VM-SBIUPI` and `AX-ICICIT`.

## Not affected

The rest of Story 3.2 has no gap: `FormatRow`, the model fields, the duplicate-key test and the verified-fixture coverage test are all clear. The work can resume once the list scope and the sender-key source rule are decided.

## Resolution (2026-10-21)

Shiva answered:
1. Include all 44 foreign banks.
2. Use the date from the PDF linked from the List of SCBs page. It prints none, so the header uses its metadata date, 2026-10-13.
3. Jio Payments Bank is in.
4. The local area banks are in.
5. The agent decides the sender-key source rule.

The run resumed and finished in `spec-3-2-bank-registry.md`.
