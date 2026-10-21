/// The operator prefix a DLT sender header may carry, such as `VM-`.
final RegExp _operatorPrefix = RegExp(r'^[A-Z]{2}-');

/// The TRAI category suffix a DLT sender header may carry, such as `-T`.
final RegExp _categorySuffix = RegExp(r'-[PSTG]$');

/// A valid `senderKey` (AD-9): 3 to 25 of `A-Z`, `0-9` and `-`. A defensive
/// cap; TRAI does not fix the header length.
final RegExp senderKeyPattern = RegExp(r'^[A-Z0-9-]{3,25}$');

/// The `senderKey` for a raw SMS header or notification title (AD-9
/// Normalisation), or null when the result is not a valid key (for example a
/// phone number).
///
/// It trims, uppercases, strips the operator prefix `^[A-Z]{2}-` and then the
/// TRAI category suffix `-[PSTG]$` (each at most once), so `VM-HDFCBK-T`
/// becomes `HDFCBK`, and keeps the result only when it matches
/// [senderKeyPattern]. It never throws.
///
/// The Kotlin port (`SenderKeys.normalize`) must agree with it. The shared
/// vector `test/fixtures/sender_normalisation.yaml`, run by
/// `test/domain/parsing/sender_test.dart` and the Kotlin JVM test, proves they
/// agree on every case in it. Agreement is not proven for non-ASCII input:
/// Dart and Kotlin trim and uppercase some characters differently (U+FEFF,
/// U+0085, U+001C-U+001F, `ß`).
///
/// Any change here ships with a migration that re-normalises and merges
/// `sender_rules`.
String? normalizeSender(String raw) {
  final key = raw
      .trim()
      .toUpperCase()
      .replaceFirst(_operatorPrefix, '')
      .replaceFirst(_categorySuffix, '');
  return senderKeyPattern.hasMatch(key) ? key : null;
}

/// Whether [raw], trimmed and uppercased, ends in `-P` (a TRAI promotional
/// header, AD-9). Dart drops these before parsing; Kotlin never filters them.
/// Independent of validity: `VM-123456-P` is promotional. Pass the raw header,
/// never a `senderKey`: a key has already lost its `-P` suffix, so the answer
/// would be false for a promotional header.
bool isPromotional(String raw) => raw.trim().toUpperCase().endsWith('-P');
