import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/sender_repository.dart';
import '../clock_provider.dart';
import '../database_provider.dart';

/// The [SenderRepository] over [databaseProvider] and [clockProvider].
final senderRepositoryProvider = Provider<SenderRepository>(
  (ref) =>
      SenderRepository(ref.watch(databaseProvider), ref.watch(clockProvider)),
);
