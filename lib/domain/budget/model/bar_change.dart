import '../../money/model/money.dart';
import 'hp_band.dart';

/// Who caused a ledger change: the user (a manual entry, or an edit, delete
/// or restore they made) or a background scan. Only [user] changes are
/// announced to TalkBack.
enum ChangeOrigin { user, scan }

/// One spending hit on a bar: [amount] of damage that left the bar at
/// [hpAfter] ([ratioAfter] of its max HP). Derived by `barChanges` in
/// `domain/budget/rules/bar_changes.dart` and never stored (AD-2).
final class DamageHit {
  const DamageHit({
    required this.amount,
    required this.hpAfter,
    required this.ratioAfter,
    required this.crossesBelowZero,
    required this.origin,
  });

  /// The damage dealt; always above 0.
  final Money amount;

  /// HP once this hit has landed.
  final Money hpAfter;

  /// `hpRatio(hpAfter, maxHp)`.
  final double ratioAfter;

  /// Whether HP was at or above 0 before this hit and is below 0 after it.
  final bool crossesBelowZero;

  final ChangeOrigin origin;

  @override
  bool operator ==(Object other) =>
      other is DamageHit &&
      other.amount == amount &&
      other.hpAfter == hpAfter &&
      other.ratioAfter == ratioAfter &&
      other.crossesBelowZero == crossesBelowZero &&
      other.origin == origin;

  @override
  int get hashCode =>
      Object.hash(amount, hpAfter, ratioAfter, crossesBelowZero, origin);

  @override
  String toString() =>
      'DamageHit($amount -> $hpAfter ($ratioAfter)'
      '${crossesBelowZero ? ', below 0' : ''}, ${origin.name})';
}

/// How one active bar's HP moved between two consecutive game snapshots,
/// within the period starting at [periodStartUtcMs]. Derived by
/// `barChanges` and merged by `mergeBarChanges`; held in memory only
/// (AD-2).
///
/// A drop carries its spending [hits] in play order, or none when nothing
/// was spent (a limit, carry or period change): see [isTrailOnly].
final class BarChange {
  BarChange({
    required this.budgetId,
    required this.periodStartUtcMs,
    required this.fromHp,
    required this.toHp,
    required this.maxHp,
    required this.fromRatio,
    required this.toRatio,
    required this.fromBand,
    required this.toBand,
    required Iterable<DamageHit> hits,
    required this.damage,
    required this.userMade,
  }) : hits = List.unmodifiable(hits);

  final String budgetId;

  /// The start of the period [toHp] belongs to.
  final int periodStartUtcMs;

  final Money fromHp;
  final Money toHp;

  /// Max HP after the change.
  final Money maxHp;

  final double fromRatio;
  final double toRatio;
  final HpBand fromBand;
  final HpBand toBand;

  /// The spending hits, oldest first, at most `kMaxComboHits`; empty unless
  /// [isDrop].
  final List<DamageHit> hits;

  /// The sum of the [hits]' amounts (0 without hits): the one total shown
  /// when animations are off.
  final Money damage;

  /// Whether any ledger row behind the change was changed by the user.
  final bool userMade;

  /// Whether HP went down.
  bool get isDrop => toHp < fromHp;

  /// A drop with no spending behind it: it plays only the trail.
  bool get isTrailOnly => isDrop && hits.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is BarChange &&
      other.budgetId == budgetId &&
      other.periodStartUtcMs == periodStartUtcMs &&
      other.fromHp == fromHp &&
      other.toHp == toHp &&
      other.maxHp == maxHp &&
      other.fromRatio == fromRatio &&
      other.toRatio == toRatio &&
      other.fromBand == fromBand &&
      other.toBand == toBand &&
      _sameHits(other.hits, hits) &&
      other.damage == damage &&
      other.userMade == userMade;

  @override
  int get hashCode => Object.hash(
    budgetId,
    periodStartUtcMs,
    fromHp,
    toHp,
    maxHp,
    fromRatio,
    toRatio,
    fromBand,
    toBand,
    Object.hashAll(hits),
    damage,
    userMade,
  );

  @override
  String toString() =>
      'BarChange($budgetId, $fromHp -> $toHp of $maxHp, '
      '${hits.length} hits, damage $damage'
      '${userMade ? ', user' : ''})';
}

bool _sameHits(List<DamageHit> a, List<DamageHit> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
