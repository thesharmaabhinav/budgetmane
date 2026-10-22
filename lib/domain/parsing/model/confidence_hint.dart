/// How sure the parser is about a review row, re-derived from its raw SMS
/// and never stored (AD-2). Advisory: it follows the current parser.
enum ConfidenceHint {
  /// The parse reaches `autoAddThreshold`.
  high,

  /// Anything below it, or no parse at all.
  low,
}
