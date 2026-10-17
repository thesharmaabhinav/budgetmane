import 'package:budgetmane/data/db/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';

/// Opens a fresh in-memory [AppDatabase] for repository and schema tests.
AppDatabase openTestDatabase() => AppDatabase(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);
