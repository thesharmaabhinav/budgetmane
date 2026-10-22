import 'dart:async';

import 'package:drift/drift.dart';

import '../../domain/errors/model/domain_error.dart';
import '../../domain/errors/model/sender_errors.dart';
import '../../domain/parsing/model/bank.dart';
import '../../domain/parsing/model/banks.dart';
import '../../domain/parsing/model/sender_rule.dart';
import '../../domain/parsing/rules/reconcile_sender_rules.dart';
import '../../domain/parsing/rules/sender.dart';
import '../../domain/time/model/clock.dart';
import '../db/app_database.dart';
import '../errors/data_error.dart';
import '../errors/sender_errors.dart';

/// The only writer of the `sender_rules` table (AD-3, AD-9).
///
/// Every write runs inside one `db.transaction`. Refusals are typed
/// `DomainError`s; storage failures are [DataError]s.
class SenderRepository {
  SenderRepository(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  /// Every rule, disabled ones included, sorted by `senderKey`.
  Future<List<SenderRule>> all() => _guard(_all);

  /// [all], re-emitted whenever `sender_rules` changes. A storage failure
  /// reaches subscribers as a [DataError], like every other call here.
  Stream<List<SenderRule>> watchAll() => _db
      .select(_db.senderRules)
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

  /// Inserts a `registry` rule for every [registry] key that has no rule yet
  /// (see [reconcileSenderRules]) and returns how many it inserted. It is
  /// idempotent, and never re-enables a removed rule.
  ///
  /// It only adds missing keys: an existing rule keeps its `bankId`, and a
  /// key dropped from the registry keeps its rule. New registry keys reach
  /// users through this call, never through a drift migration. Today it runs
  /// at app start (`bootstrap`); onboarding (Story 3.10) and backup import
  /// (Story 6.4) will call it too.
  Future<int> applyRegistry([List<Bank> registry = banks]) => _guard(
    () => _db.transaction(() async {
      final additions = reconcileSenderRules(registry, await _all());
      if (additions.isEmpty) return 0;
      await _db.batch((batch) {
        batch.insertAll(_db.senderRules, [
          for (final rule in additions) _insertCompanion(rule),
        ]);
      });
      return additions.length;
    }),
  );

  /// Removes [senderKey] by setting `disabledAt` to now. A rule with exactly
  /// [senderKey] is found first; otherwise the key is looked up as
  /// `normalizeSender(senderKey) ?? senderKey`, so a raw header such as
  /// `JD-HDFCBK-S` finds `HDFCBK`. An already removed rule keeps its first
  /// `disabledAt`.
  ///
  /// Throws a [DataError] of [SenderRuleNotFound] when no rule has the key.
  Future<void> remove(String senderKey) => _guard(
    () => _db.transaction(() async {
      // An exact match wins: normalizeSender is not idempotent (a stored
      // `AB-HDFCBK` would re-normalize to `HDFCBK`).
      final rule =
          await _find(senderKey) ??
          await _find(normalizeSender(senderKey) ?? senderKey);
      if (rule == null) throw DataError(SenderRuleNotFound(senderKey));
      if (!rule.isActive) return;
      await _setDisabledAt(rule.senderKey, _clock.nowUtcMs());
    }),
  );

  /// Adds the sender [rawSender], normalized with [normalizeSender].
  ///
  /// With no rule for the key it inserts a `user` rule, with the `bankId` of
  /// the registry bank owning the key (or null), and returns
  /// [AddSenderResult.added]. A removed rule is re-enabled with its origin
  /// kept ([AddSenderResult.reEnabled]); an active one is left as is
  /// ([AddSenderResult.alreadyAdded]).
  ///
  /// Throws [InvalidSenderError] when [rawSender] does not normalize to a
  /// valid key; nothing is written then.
  Future<AddSenderResult> addUser(String rawSender) => _guard(() {
    final key = normalizeSender(rawSender);
    if (key == null) throw InvalidSenderError(rawSender);
    return _db.transaction(() async {
      final existing = await _find(key);
      if (existing == null) {
        await _db
            .into(_db.senderRules)
            .insert(
              _insertCompanion(
                SenderRule(
                  senderKey: key,
                  bankId: _registryBankId(key),
                  origin: SenderRuleOrigin.user,
                ),
              ),
            );
        return AddSenderResult.added;
      }
      if (existing.isActive) return AddSenderResult.alreadyAdded;
      await _setDisabledAt(key, null);
      return AddSenderResult.reEnabled;
    });
  });

  static String? _registryBankId(String key) {
    for (final bank in banks) {
      if (bank.senderKeys.contains(key)) return bank.bankId;
    }
    return null;
  }

  Future<SenderRule?> _find(String senderKey) async {
    final row = await (_db.select(
      _db.senderRules,
    )..where((r) => r.senderKey.equals(senderKey))).getSingleOrNull();
    return row == null ? null : _toModel(row);
  }

  Future<void> _setDisabledAt(String senderKey, int? atUtcMs) =>
      (_db.update(_db.senderRules)..where((r) => r.senderKey.equals(senderKey)))
          .write(SenderRulesCompanion(disabledAt: Value(atUtcMs)));

  Future<List<SenderRule>> _all() async =>
      _sorted(await _db.select(_db.senderRules).get());

  static SenderRulesCompanion _insertCompanion(SenderRule rule) =>
      SenderRulesCompanion.insert(
        senderKey: rule.senderKey,
        bankId: Value(rule.bankId),
        origin: rule.origin.name,
        disabledAt: Value(rule.disabledAt),
      );

  static List<SenderRule> _sorted(List<SenderRuleRow> rows) {
    final list = [for (final r in rows) _toModel(r)];
    list.sort((a, b) => a.senderKey.compareTo(b.senderKey));
    return list;
  }

  static SenderRule _toModel(SenderRuleRow r) => SenderRule(
    senderKey: r.senderKey,
    bankId: r.bankId,
    origin: SenderRuleOrigin.values.byName(r.origin),
    disabledAt: r.disabledAt,
  );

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
