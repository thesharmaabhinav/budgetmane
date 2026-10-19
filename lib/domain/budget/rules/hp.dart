import '../../money/model/money.dart';

/// A budget's HP for a period (AD-5): [maxHp] minus [netSpend]. It goes
/// negative (debt) once spend passes max HP.
///
/// Throws `CurrencyMismatchError` when the currencies differ and
/// `MoneyOverflowError` when the result does not fit in 64 bits.
Money hp(Money maxHp, Money netSpend) => maxHp - netSpend;
