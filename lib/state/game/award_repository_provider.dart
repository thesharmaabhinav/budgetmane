import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/award_repository.dart';
import '../database_provider.dart';

/// The [AwardRepository] over [databaseProvider].
final awardRepositoryProvider = Provider<AwardRepository>(
  (ref) => AwardRepository(ref.watch(databaseProvider)),
);
