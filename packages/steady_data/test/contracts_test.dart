import 'package:steady_core/contracts.dart';
import 'package:steady_data/steady_data.dart';

void main() {
  Future<void> close(SteadyStorage s) => s.close();
  final open = <SteadyStorage>[];
  Future<SteadyStorage> fresh() async {
    final s = await SteadyStorage.inMemory();
    open.add(s);
    return s;
  }

  Future<void> closeAll(Object _) async {
    for (final s in open) {
      await close(s);
    }
    open.clear();
  }

  glucoseRepositoryContract(
    name: 'SqlGlucoseRepository',
    create: () async => (await fresh()).glucose,
    dispose: closeAll,
  );
  logRepositoryContract(
    name: 'SqlLogRepository',
    create: () async => (await fresh()).logs,
    dispose: closeAll,
  );
  activityRepositoryContract(
    name: 'SqlActivityRepository',
    create: () async => (await fresh()).activity,
    dispose: closeAll,
  );
  derivedCacheContract(
    name: 'SqlDerivedCache',
    create: () async => (await fresh()).derived,
    dispose: closeAll,
  );
  settingsStoreContract(
    name: 'SqlSettingsStore',
    create: () async => (await fresh()).settings,
    dispose: closeAll,
  );
  workoutImportStoreContract(
    name: 'SqlWorkoutImportStore',
    create: () async => (await fresh()).workoutImport,
    dispose: closeAll,
  );
}
