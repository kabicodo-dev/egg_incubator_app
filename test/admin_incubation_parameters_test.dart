import 'package:egg_incubator_app/models/incubation_settings.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/models/shared_workspace.dart';
import 'package:egg_incubator_app/screens/admin/incubation_parameters_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/owned_administration_screen.dart';
import 'package:egg_incubator_app/services/shared_workspace_service.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAdminService extends SupabaseService {
  bool admin = true;
  bool throwGate = false;
  bool throwOnPresets = false;
  bool applySaves = true;
  bool throwOnUpsert = false;
  List<Map<String, dynamic>> presets = [];
  int gateCalls = 0;
  int presetReads = 0;
  int upsertCalls = 0;
  String? lastEggType;
  IncubationSettings? lastSettings;
  String? lastDeviceCode;
  String? lastReason;

  @override
  Future<bool> isIncubationAdmin({String scope = 'catalog'}) async {
    gateCalls++;
    if (throwGate) throw StateError('gate unavailable');
    return admin;
  }

  @override
  Future<List<Map<String, dynamic>>> getPresets() async {
    presetReads++;
    if (throwOnPresets) throw StateError('presets unavailable');
    return [for (final row in presets) Map<String, dynamic>.from(row)];
  }

  @override
  Future<void> upsertIncubatorPreset({
    required String eggType,
    required IncubationSettings settings,
    String? deviceCode,
    required String reason,
  }) async {
    upsertCalls++;
    lastEggType = eggType;
    lastSettings = settings;
    lastDeviceCode = deviceCode;
    lastReason = reason;
    if (throwOnUpsert) throw StateError('not authorized');
    if (!applySaves) return;
    final effective = eggType == 'Quail'
        ? settings.copyWith(incubationDays: 18)
        : settings;
    final row = {
      'id': presets.length + 1,
      'egg_type': eggType,
      ...effective.toMap(),
      'device_code': (deviceCode ?? '').trim().isEmpty ? null : deviceCode,
    };
    presets = [
      for (final existing in presets)
        if (existing['egg_type'] != eggType) existing,
      row,
    ];
  }
}

class _Reader implements SharedWorkspaceReader {
  @override
  SupabaseClient get client => throw UnimplementedError('No client in tests');

  @override
  Future<SharedWorkspace> load() async => const SharedWorkspace(
    accountId: 'owner',
    canManageOwned: true,
    sessions: [],
  );

  @override
  Future<SharedWorkspaceSession> session(SharedSessionId id) async =>
      throw UnimplementedError('Not used');

  int disposed = 0;

  @override
  void dispose() => disposed++;
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 420,
  double scale = 1,
  double height = 2600,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

Future<void> _openEditor(WidgetTester tester, String species) async {
  final target = find.byKey(Key('admin-preset-$species'));
  await tester.scrollUntilVisible(
    target,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(find.text('$species preset'), findsOneWidget);
}

Future<void> _confirmSave(WidgetTester tester) async {
  await tester.tap(find.byKey(IncubationPresetEditorScreen.saveButton));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Save preset'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a non-admin never sees the catalog or its values', (
    tester,
  ) async {
    final service = _FakeAdminService()..admin = false;
    await _pump(tester, IncubationParametersScreen(service: service));

    expect(service.gateCalls, 1);
    expect(service.presetReads, 0);
    expect(
      find.byKey(IncubationParametersScreen.denyNoticeKey),
      findsOneWidget,
    );
    expect(find.text('Catalog administration not confirmed'), findsOneWidget);
    expect(find.text('Chicken'), findsNothing);
    expect(find.text('37.5 °C'), findsNothing);
  });

  testWidgets('a failed admin check fails closed', (tester) async {
    final service = _FakeAdminService()..throwGate = true;
    await _pump(tester, IncubationParametersScreen(service: service));

    expect(service.presetReads, 0);
    expect(find.text('Catalog administration not confirmed'), findsOneWidget);
    expect(
      find.textContaining('could not confirm admin access'),
      findsOneWidget,
    );
    expect(find.text('Chicken'), findsNothing);
  });

  testWidgets('an empty catalog still offers all three species defaults', (
    tester,
  ) async {
    final service = _FakeAdminService();
    await _pump(tester, IncubationParametersScreen(service: service));

    expect(service.admin, isTrue);
    expect(service.presetReads, 1);
    expect(find.text('No saved species presets yet'), findsOneWidget);
    expect(find.text('Chicken'), findsOneWidget);
    expect(find.text('Duck'), findsOneWidget);
    expect(find.text('Quail'), findsOneWidget);
    expect(find.text('Not saved yet'), findsNWidgets(3));
    expect(find.text('Saved · not applied'), findsNothing);
    expect(
      find.text('Bundled default · open to seed the catalog'),
      findsNWidgets(3),
    );
  });

  testWidgets('a bundled Chicken default can be filled and seeded', (
    tester,
  ) async {
    final service = _FakeAdminService();
    await _pump(tester, IncubationParametersScreen(service: service));
    await _openEditor(tester, 'Chicken');

    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('admin-preset-temperature')),
          )
          .controller!
          .text,
      '37.5',
    );
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('admin-preset-lockdown')),
          )
          .controller!
          .text,
      '18',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('admin-preset-turning')))
          .controller!
          .text,
      '',
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(IncubationPresetEditorScreen.saveButton),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(
      find.byKey(const ValueKey('admin-preset-turning')),
      '4',
    );
    await tester.enterText(
      find.byKey(const ValueKey('admin-preset-device-code')),
      'smarthatch-test-device',
    );
    await tester.enterText(
      find.byKey(IncubationPresetEditorScreen.reasonField),
      'Seed the verified Chicken preset',
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(IncubationPresetEditorScreen.saveButton),
          )
          .onPressed,
      isNotNull,
    );

    await _confirmSave(tester);

    expect(service.upsertCalls, 1);
    expect(service.lastEggType, 'Chicken');
    expect(service.lastSettings!.targetTemperature, 37.5);
    expect(service.lastSettings!.targetHumidity, 55);
    expect(service.lastSettings!.incubationDays, 21);
    expect(service.lastSettings!.turningIntervalHours, 4);
    expect(service.lastSettings!.lockdownDay, 18);
    expect(service.lastDeviceCode, 'smarthatch-test-device');
    expect(service.lastReason, 'Seed the verified Chicken preset');
    expect(find.text('Preset saved'), findsOneWidget);
    expect(find.textContaining('not applied'), findsWidgets);
    expect(find.textContaining('read back and matches'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the save reason must reach ten characters', (tester) async {
    final service = _FakeAdminService();
    await _pump(tester, IncubationParametersScreen(service: service));
    await _openEditor(tester, 'Chicken');
    await tester.enterText(
      find.byKey(const ValueKey('admin-preset-turning')),
      '4',
    );
    await tester.enterText(
      find.byKey(IncubationPresetEditorScreen.reasonField),
      'short',
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Enter at least 10 characters for the audit reason.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(IncubationPresetEditorScreen.saveButton),
          )
          .onPressed,
      isNull,
    );
    expect(service.upsertCalls, 0);
  });

  testWidgets('Quail days stay read-only at 18 and the save keeps 18', (
    tester,
  ) async {
    final service = _FakeAdminService();
    await _pump(tester, IncubationParametersScreen(service: service));
    await _openEditor(tester, 'Quail');

    final days = tester.widget<TextField>(
      find.byKey(const ValueKey('admin-preset-days')),
    );
    expect(days.readOnly, isTrue);
    expect(days.controller!.text, '18');
    expect(
      find.textContaining('Quail incubation is confirmed at 18 days'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('admin-preset-turning')),
      '4',
    );
    await tester.enterText(
      find.byKey(IncubationPresetEditorScreen.reasonField),
      'Seed the verified Quail preset',
    );
    await tester.pumpAndSettle();
    await _confirmSave(tester);

    expect(service.lastSettings!.incubationDays, 18);
    expect(find.text('Preset saved'), findsOneWidget);
  });

  testWidgets('an unconfirmed readback never claims a preset save', (
    tester,
  ) async {
    final service = _FakeAdminService()..applySaves = false;
    await _pump(tester, IncubationParametersScreen(service: service));
    await _openEditor(tester, 'Chicken');
    await tester.enterText(
      find.byKey(const ValueKey('admin-preset-turning')),
      '4',
    );
    await tester.enterText(
      find.byKey(IncubationPresetEditorScreen.reasonField),
      'Attempt without a stored row',
    );
    await tester.pumpAndSettle();
    await _confirmSave(tester);

    expect(service.upsertCalls, 1);
    expect(find.text('Preset not confirmed'), findsOneWidget);
    expect(find.text('Preset saved'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a failed catalog read is explained and offers a reload', (
    tester,
  ) async {
    final service = _FakeAdminService()..throwOnPresets = true;
    await _pump(tester, IncubationParametersScreen(service: service));

    expect(find.text('Presets not loaded'), findsOneWidget);
    expect(find.textContaining('No catalog value was changed'), findsOneWidget);
    expect(find.text('Reload presets'), findsWidgets);
  });

  testWidgets('the admin editor renders at 320 px and 2x text', (tester) async {
    final service = _FakeAdminService();
    await _pump(
      tester,
      IncubationParametersScreen(service: service),
      width: 320,
      scale: 2,
    );
    expect(tester.takeException(), isNull);
    await _openEditor(tester, 'Chicken');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the catalog entry appears only when the server says admin', (
    tester,
  ) async {
    final allowed = _FakeAdminService();
    await _pump(
      tester,
      OwnedAdministrationScreen(
        key: const ValueKey('admin-entry-allowed'),
        service: _Reader(),
        settingsService: allowed,
      ),
    );
    expect(
      find.byKey(const Key('owned-admin-incubation-parameters')),
      findsOneWidget,
    );

    final denied = _FakeAdminService()..admin = false;
    await _pump(
      tester,
      OwnedAdministrationScreen(
        key: const ValueKey('admin-entry-denied'),
        service: _Reader(),
        settingsService: denied,
      ),
    );
    expect(
      find.byKey(const Key('owned-admin-incubation-parameters')),
      findsNothing,
    );

    final failing = _FakeAdminService()..throwGate = true;
    await _pump(
      tester,
      OwnedAdministrationScreen(
        key: const ValueKey('admin-entry-failed'),
        service: _Reader(),
        settingsService: failing,
      ),
    );
    expect(
      find.byKey(const Key('owned-admin-incubation-parameters')),
      findsNothing,
    );
  });
}
