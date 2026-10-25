import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../data/db/app_database.dart';

/// The open [AppDatabase]. `main()` overrides it through
/// [databaseSlotOverrides] and tests usually with an in-memory database;
/// reading it without an override throws.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

/// The database instance the app runs on, which a backup restore swaps
/// (AD-11): it closes [current], puts a freshly opened one in its place and
/// invalidates [databaseProvider].
final class DatabaseSlot {
  DatabaseSlot(this.current, {required this.open});

  /// The instance [databaseProvider] hands out after its next rebuild.
  AppDatabase current;

  /// Opens a new instance over the on-device file.
  final AppDatabase Function() open;
}

/// The app's [DatabaseSlot]. Reading it without an override throws.
final databaseSlotProvider = Provider<DatabaseSlot>(
  (ref) => throw UnimplementedError('databaseSlotProvider must be overridden'),
);

/// Overrides [databaseSlotProvider] with [slot] and [databaseProvider] with
/// the slot's current instance, so `ref.invalidate(databaseProvider)` picks
/// up a swapped one.
List<Override> databaseSlotOverrides(DatabaseSlot slot) => [
  databaseSlotProvider.overrideWithValue(slot),
  databaseProvider.overrideWith(
    (ref) => ref.watch(databaseSlotProvider).current,
  ),
];
