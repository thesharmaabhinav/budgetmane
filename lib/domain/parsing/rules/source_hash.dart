import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'normalize_body.dart';

/// The `sourceHash` of a pasted SMS (AD-9): lowercase hex of
/// `sha256(utf8("paste\n" + rawSender.trim().toUpperCase() + "\n" +
/// normalizeBody(body)))`.
///
/// It uses the raw sender, not the `senderKey`, so a paste with an empty or
/// invalid sender still dedupes on its text.
String pasteSourceHash(String rawSender, String body) => _sha256Hex(
  'paste\n${rawSender.trim().toUpperCase()}\n${normalizeBody(body)}',
);

/// The `sourceHash` of a captured SMS (AD-9): lowercase hex of
/// `sha256(utf8("sms\n" + senderKey + "\n" + normalizeBody(body) + "\n" +
/// receivedAtMs))`.
String capturedSourceHash(String senderKey, String body, int receivedAtMs) =>
    _sha256Hex('sms\n$senderKey\n${normalizeBody(body)}\n$receivedAtMs');

String _sha256Hex(String input) =>
    sha256.convert(utf8.encode(input)).toString();
