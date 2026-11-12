import 'dart:async';

import '../../domain/errors/model/domain_error.dart';
import '../../domain/ledger/model/merchant_rule.dart';
import '../../domain/time/model/clock.dart';
import '../db/app_database.dart';
import '../errors/data_error.dart';

/// The only writer of the `merchant_rules` table (AD-3).
///
/// Deleting a category removes its rules through the foreign key's
/// `ON DELETE CASCADE`, so `CategoryRepository` never writes this table.
/// Storage failures are [DataError]s.
class MerchantRuleRepository {
  MerchantRuleRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  /// Every rule, sorted by case-insensitive merchant, then key.
  Future<List<MerchantRule>> getAll() =>
      _guard(() async => _sorted(await _db.select(_db.merchantRules).get()));

  /// [getAll], re-emitted whenever `merchant_rules` changes. A storage
  /// failure reaches subscribers as a [DataError], like every other call
  /// here.
  Stream<List<MerchantRule>> watchAll() => _db
      .select(_db.merchantRules)
      .watch()
      .map(_sorted)
      .transform(
        StreamTransformer.fromHandlers(
          handleError: (error, stackTrace, sink) => sink.addError(
            error is Exception && error is! DataError && error is! DomainError
                ? DataError(error, stackTrace)
                : error,
            stackTrace,
          ),
        ),
      );

  /// Stores that [merchantKey] lands in [categoryId], learned from
  /// [merchant], dated now by the clock. An existing rule for the key is
  /// replaced. Throws a [DataError] when the write fails, for example when
  /// [categoryId] is not a category.
  Future<void> upsert({
    required String merchantKey,
    required String merchant,
    required String categoryId,
  }) => _guard(() async {
    await _db
        .into(_db.merchantRules)
        .insertOnConflictUpdate(
          MerchantRulesCompanion.insert(
            merchantKey: merchantKey,
            merchant: merchant,
            categoryId: categoryId,
            updatedAt: _clock.nowUtcMs(),
          ),
        );
  });

  /// Deletes the rule for [merchantKey]. Transactions keep their category.
  /// Throws a [DataError] when no rule has the key or the write fails.
  Future<void> remove(String merchantKey) => _guard(() async {
    final deleted = await (_db.delete(
      _db.merchantRules,
    )..where((r) => r.merchantKey.equals(merchantKey))).go();
    if (deleted == 0) {
      throw DataError(StateError('No merchant rule $merchantKey'));
    }
  });

  static List<MerchantRule> _sorted(List<MerchantRuleRow> rows) {
    final list = [
      for (final r in rows)
        MerchantRule(
          merchantKey: r.merchantKey,
          merchant: r.merchant,
          categoryId: r.categoryId,
          updatedAt: r.updatedAt,
        ),
    ];
    list.sort((a, b) {
      final byName = a.merchant.toLowerCase().compareTo(
        b.merchant.toLowerCase(),
      );
      return byName != 0 ? byName : a.merchantKey.compareTo(b.merchantKey);
    });
    return list;
  }

  /// Runs [body], rethrowing storage exceptions as [DataError]. Dart
  /// [Error]s (bugs) pass through unwrapped.
  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DomainError {
      rethrow;
    } on DataError {
      rethrow;
    } on Exception catch (error, stackTrace) {
      throw DataError(error, stackTrace);
    }
  }
}
