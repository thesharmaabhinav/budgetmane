import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/app_database.dart';

/// The open [AppDatabase]. `main()` overrides it with the on-device file and
/// tests with an in-memory database; reading it without an override throws.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);
