import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:steady_features/steady_features.dart';

import 'helpers/fakes.dart';
import 'helpers/pump_app.dart';

void main() {
  SourceOption sensor() => SourceOption(
    source: FakeGlucoseSource(
      id: SourceId.libre3Ble,
      readings: [
        for (var m = 5; m <= 30; m += 5)
          GlucoseReading(
            time: testNow.subtract(Duration(minutes: m)),
            mgdl: 110,
            source: SourceId.libre3Ble,
          ),
      ],
    ),
    name: 'Sensor',
    description: 'Direct connection, as a test stand-in.',
  );

  Future<void> openSettings(
    WidgetTester tester, {
    required SourceId active,
    GlucoseExportTarget? target,
  }) async {
    await useTallSurface(tester);
    await tester.pumpSteadyApp(
      dependencies: fakeDependencies(
        settings: onboarded.copyWith(activeSource: () => active),
        extraSources: [sensor()],
        exportTarget: target,
      ),
    );
    await tester.tapKey('tab.settings');
  }

  testWidgets('no save row with sample data as the source', (tester) async {
    await openSettings(
      tester,
      active: SourceId.demo,
      target: FakeGlucoseExportTarget(),
    );
    expect(find.byKey(const Key('settings.export')), findsNothing);
    await tester.unmountApp();
  });

  testWidgets('no save row without a health store', (tester) async {
    await openSettings(tester, active: SourceId.libre3Ble);
    expect(find.byKey(const Key('settings.export')), findsNothing);
    await tester.unmountApp();
  });

  testWidgets('turning it on saves the readings; a declined sheet says '
      'where to allow it', (tester) async {
    final target = FakeGlucoseExportTarget(grant: false);
    await openSettings(tester, active: SourceId.libre3Ble, target: target);
    expect(find.text('Save to Apple Health'), findsOneWidget);
    expect(find.text('Glucose from Sensor'), findsOneWidget);

    await tester.tapKey('settings.export');
    expect(target.accessRequests, 1);
    expect(
      tester
          .widget<CupertinoSwitch>(find.byKey(const Key('settings.export')))
          .value,
      isFalse,
    );
    expect(
      find.text(GlucoseExportCopy.declined('Apple Health')),
      findsOneWidget,
    );

    target.grant = true;
    await tester.tapKey('settings.export');
    expect(target.saved, hasLength(6));
    expect(find.text(GlucoseExportCopy.footer('Apple Health')), findsOneWidget);
    await tester.unmountApp();
  });
}
