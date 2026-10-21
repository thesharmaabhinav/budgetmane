# Bank SMS fixtures

One `<bankId>.yaml` per `verified` bank (AD-9); `test/domain/parsing/bank_coverage_test.dart` fails a `verified` bank without a valid one.
Top level: `bankId` (equal to the file name) and `suffixes`, a non-empty subset of `[T, S]` (the header suffixes the bank uses).
`cases`: a list of `{sender, body, amountMinor, currency, direction, band}`; `amountMinor` is an int > 0, `direction` is `debit` or `credit`, `band` is `auto` or `review`.
Needs at least one `debit` case, one `credit` case, and one case whose `sender` ends in `-<suffix>` for each declared suffix.
Bodies are real messages with account numbers, names and references redacted.
`generic.yaml` holds the generic-pattern fixtures run by `test/domain/parsing/parse_sms_test.dart`: `cases`, a list of `{name, format: upi|card|neft_imps|atm|other, sender?, body, amountMinor, currency, direction, band, merchant?, category?, confidence?}` (`merchant`, `category` and `confidence` are asserted when present), and `rejects`, a list of `{name, body}` that must parse to null.
