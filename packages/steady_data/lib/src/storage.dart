import 'dart:io';

import 'package:steady_core/steady_core.dart';

import 'database.dart';
import 'glucose_repository.dart';
import 'log_repository.dart';
import 'stores.dart';

/// Marks a directory so its contents are not copied to iCloud or Android
/// cloud backup. Supplied by the app, which can reach the platform APIs;
/// this package stays pure Dart.
typedef ExcludeFromBackup = Future<void> Function(Directory directory);

/// Every storage port, backed by one SQLite database. The composition root
/// in `app/lib/app/` opens it once and hands the ports to the features.
final class SteadyStorage {
  SteadyStorage._(
    this.database,
    this.settings,
    this.reads,
    this.workoutImport,
    this.sleepImport,
    this.stepsImport,
    this.glucoseExport,
    List<SourceId> priority,
  ) : glucose = SqlGlucoseRepository(database, priority: priority),
      logs = SqlLogRepository(database),
      activity = SqlActivityRepository(database),
      derived = SqlDerivedCache(database),
      syncState = SqlSyncStateStore(database);

  /// The file name inside the directory given to [open].
  static const fileName = 'steady.sqlite';

  /// Opens (or creates) the database in [directory] on a background
  /// isolate.
  ///
  /// Give the database a directory of its own: the database, its WAL and
  /// its shared-memory file all live there, and [excludeFromBackup] is
  /// applied to the whole directory before the database opens.
  static Future<SteadyStorage> open(
    Directory directory, {
    ExcludeFromBackup? excludeFromBackup,
    List<SourceId> priority = SourceId.defaultPriority,
    bool background = true,
  }) async {
    await directory.create(recursive: true);
    await excludeFromBackup?.call(directory);
    final file = File('${directory.path}/$fileName');
    final db = background
        ? SteadyDatabase.file(file)
        : SteadyDatabase.fileOnThisIsolate(file);
    return _withDatabase(db, priority);
  }

  /// A fresh database in memory, for tests and the demo build.
  static Future<SteadyStorage> inMemory({
    List<SourceId> priority = SourceId.defaultPriority,
  }) => _withDatabase(SteadyDatabase.memory(), priority);

  static Future<SteadyStorage> _withDatabase(
    SteadyDatabase db,
    List<SourceId> priority,
  ) async {
    final settings = await SqlSettingsStore.open(db);
    final reads = await SqlReadProgressStore.open(db);
    final workoutImport = await SqlWorkoutImportStore.open(db);
    final sleepImport = await SqlWorkoutImportStore.open(
      db,
      key: SqlWorkoutImportStore.sleepKey,
    );
    final stepsImport = await SqlWorkoutImportStore.open(
      db,
      key: SqlWorkoutImportStore.stepsKey,
    );
    final glucoseExport = await SqlWorkoutImportStore.open(
      db,
      key: SqlWorkoutImportStore.glucoseExportKey,
    );
    return SteadyStorage._(
      db,
      settings,
      reads,
      workoutImport,
      sleepImport,
      stepsImport,
      glucoseExport,
      priority,
    );
  }

  final SteadyDatabase database;
  final SqlGlucoseRepository glucose;
  final SqlLogRepository logs;
  final SqlActivityRepository activity;
  final SqlDerivedCache derived;
  final SqlSettingsStore settings;
  final SqlReadProgressStore reads;
  final SqlWorkoutImportStore workoutImport;

  /// Whether sleep is read from the health store.
  final SqlWorkoutImportStore sleepImport;

  /// Whether steps are read from the health store.
  final SqlWorkoutImportStore stepsImport;

  /// Whether glucose is saved to the health store, and what was saved.
  final SqlWorkoutImportStore glucoseExport;
  final SqlSyncStateStore syncState;

  Future<void> close() async {
    await glucose.close();
    await logs.close();
    await activity.close();
    await settings.close();
    await reads.close();
    await workoutImport.close();
    await sleepImport.close();
    await stepsImport.close();
    await glucoseExport.close();
    await database.close();
  }
}
