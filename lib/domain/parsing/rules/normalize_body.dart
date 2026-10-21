final RegExp _whitespaceRun = RegExp(r'\s+');

/// [body] as both SMS hashes and every content match compare it (AD-9 Body
/// normalisation): trimmed, with `\r\n` and `\r` turned into `\n`, and every
/// whitespace run, newlines included, collapsed to one space.
///
/// Only for comparing; `rawBody` keeps the raw text. Pure; never throws.
String normalizeBody(String body) => body
    .trim()
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceAll(_whitespaceRun, ' ');
