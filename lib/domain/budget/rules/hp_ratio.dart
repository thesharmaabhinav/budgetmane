import '../../errors/model/currency_mismatch_error.dart';
import '../../money/model/money.dart';

/// The only HP ratio (AD-7): `hp / maxHp` clamped to [-1, 1].
///
/// When [maxHp] is not above 0 there is no bar to fill: the ratio is -1 if
/// [hp] is negative, else 0. Throws [CurrencyMismatchError] when [hp] and
/// [maxHp] are in different currencies.
double hpRatio(Money hp, Money maxHp) {
  if (hp.currency != maxHp.currency) {
    throw CurrencyMismatchError(hp.currency, maxHp.currency);
  }
  if (maxHp.amountMinor <= 0) return hp.amountMinor < 0 ? -1 : 0;
  return (hp.amountMinor / maxHp.amountMinor).clamp(-1.0, 1.0);
}
