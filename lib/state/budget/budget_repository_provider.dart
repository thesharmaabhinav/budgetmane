import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../data/repositories/budget_repository.dart';
import '../clock_provider.dart';
import '../database_provider.dart';

/// The [BudgetRepository] over [databaseProvider], stamping writes with
/// [clockProvider]'s "now".
final budgetRepositoryProvider = Provider<BudgetRepository>(
  (ref) => BudgetRepository(
    ref.watch(databaseProvider),
    const Uuid(),
    ref.watch(clockProvider),
  ),
);
