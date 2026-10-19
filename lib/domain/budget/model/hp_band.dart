/// The health band of a bar's `hpRatio`, which picks its color and the band
/// word TalkBack reads. Computed only by `hpBandOf` in
/// `domain/budget/rules/display.dart`.
enum HpBand {
  /// `hpRatio >= 0.4`.
  healthy,

  /// `0 <= hpRatio < 0.4`.
  low,

  /// `hpRatio < 0`: HP is below zero.
  debt,
}
