import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/screens/shared_access/monitor_incubation_view.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/widgets/shared_access/monitor_banner.dart';
import 'package:egg_incubator_app/widgets/shared_access/monitor_result_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hand-written fake of the shared-access port. No Supabase, credentials or
/// network are used; result submission is passed into the card directly.
class _FakeSharedAccessApi implements SharedAccessApi {
  _FakeSharedAccessApi({
    this.ownerUserId = 'owner-user-id',
    this.ownerUserIdRedacted = false,
  });

  final String? ownerUserId;
  final bool ownerUserIdRedacted;
  final int activeMonitorCount = 1;
  Object? accessFailure;
  int listAccessCalls = 0;

  @override
  Future<AccessList> listAccess(int sessionId) async {
    listAccessCalls += 1;
    if (accessFailure != null) throw accessFailure!;
    return AccessList(
      ownerUserId: ownerUserId,
      ownerUserIdRedacted: ownerUserIdRedacted,
      members: const [
        IncubationMember(
          membershipId: 'm1',
          email: 'monitor@example.com',
          role: AccessRole.monitor,
          status: MembershipStatus.active,
        ),
      ],
      activeMonitorCount: activeMonitorCount,
      monitorLimit: 5,
    );
  }

  @override
  Future<IncubationMember> inviteMonitor(int sessionId, String email) async {
    throw UnimplementedError('Not used by the monitor view.');
  }

  @override
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) async {
    return IncubationResultSummary(
      resultId: 'result-1',
      sessionId: sessionId,
      submittedBy: 'monitor-user-id',
      eggsHatched: eggsHatched,
      status: ResultStatus.pendingOwnerConfirmation,
    );
  }

  @override
  Future<void> revokeMonitor(String membershipId) async {
    throw UnimplementedError('Not used by the monitor view.');
  }

  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async {
    throw UnimplementedError('Not used by the monitor view.');
  }

  @override
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) async {
    throw UnimplementedError('Not used by the monitor view.');
  }

  @override
  Future<void> markNotification(String id, NotificationState state) async {
    throw UnimplementedError('Not used by the monitor view.');
  }
}

Future<void> _pumpHome(
  WidgetTester tester,
  Widget home, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(MaterialApp(home: home));
  await tester.pumpAndSettle();
}

Future<void> _pumpCard(
  WidgetTester tester, {
  required int originalQuantity,
  int? existingCount,
  bool readOnly = false,
  String? returnedNote,
  Future<void> Function(int)? onSubmit,
  VoidCallback? onOpenResult,
  double width = 390,
  double scale = 1,
}) {
  return _pumpHome(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: MonitorResultCard(
          key: UniqueKey(),
          originalQuantity: originalQuantity,
          existingCount: existingCount,
          readOnly: readOnly,
          returnedNote: returnedNote,
          onSubmit: onSubmit ?? (_) async {},
          onOpenResult: onOpenResult,
        ),
      ),
    ),
    width: width,
    scale: scale,
  );
}

Future<void> _pumpView(
  WidgetTester tester, {
  required _FakeSharedAccessApi api,
  required bool isMonitor,
  int originalQuantity = 10,
  String ownerLabel = 'Kath',
  int? existingCount,
  String? returnedNote,
  Future<void> Function(int)? onSubmitResult,
  double width = 390,
  double scale = 1,
}) {
  return _pumpHome(
    tester,
    MonitorIncubationView(
      api: api,
      sessionId: 7,
      originalQuantity: originalQuantity,
      ownerLabel: ownerLabel,
      onBack: () {},
      isMonitor: isMonitor,
      existingCount: existingCount,
      returnedNote: returnedNote,
      onSubmitResult: onSubmitResult,
    ),
    width: width,
    scale: scale,
  );
}

bool _submitEnabled(WidgetTester tester) {
  final button = tester.widget<ElevatedButton>(
    find.byKey(const Key('monitor-result-submit')),
  );
  return button.onPressed != null;
}

Finder get _countField => find.byKey(const Key('monitor-result-count'));

Finder get _submitButton => find.byKey(const Key('monitor-result-submit'));

void main() {
  testWidgets(
    'empty and out-of-range counts keep submit disabled and make no call',
    (tester) async {
      final calls = <int>[];
      await _pumpCard(
        tester,
        originalQuantity: 10,
        onSubmit: (count) async => calls.add(count),
      );

      expect(_submitEnabled(tester), isFalse);
      expect(
        find.text('Enter the number of eggs that hatched.'),
        findsOneWidget,
      );

      await tester.enterText(_countField, '');
      await tester.pump();
      expect(_submitEnabled(tester), isFalse);

      await tester.enterText(_countField, 'abc');
      await tester.pump();
      expect(_submitEnabled(tester), isFalse);
      expect(
        find.text('Enter the number of eggs that hatched.'),
        findsOneWidget,
      );

      await tester.enterText(_countField, '11');
      await tester.pump();
      expect(find.text('Enter a number between 0 and 10.'), findsOneWidget);
      expect(_submitEnabled(tester), isFalse);

      await tester.tap(_submitButton);
      await tester.pump();

      expect(calls, isEmpty);
    },
  );

  testWidgets('both boundaries are accepted and one more is rejected', (
    tester,
  ) async {
    final zeroCalls = <int>[];
    await _pumpCard(
      tester,
      originalQuantity: 10,
      onSubmit: (count) async => zeroCalls.add(count),
    );
    await tester.enterText(_countField, '0');
    await tester.pump();
    expect(_submitEnabled(tester), isTrue);
    await tester.tap(_submitButton);
    await tester.pumpAndSettle();
    expect(zeroCalls, [0]);

    final maxCalls = <int>[];
    await _pumpCard(
      tester,
      originalQuantity: 10,
      onSubmit: (count) async => maxCalls.add(count),
    );
    await tester.enterText(_countField, '10');
    await tester.pump();
    expect(_submitEnabled(tester), isTrue);
    await tester.tap(_submitButton);
    await tester.pumpAndSettle();
    expect(maxCalls, [10]);

    final tooManyCalls = <int>[];
    await _pumpCard(
      tester,
      originalQuantity: 10,
      onSubmit: (count) async => tooManyCalls.add(count),
    );
    await tester.enterText(_countField, '11');
    await tester.pump();
    expect(_submitEnabled(tester), isFalse);
    await tester.tap(_submitButton);
    await tester.pump();
    expect(tooManyCalls, isEmpty);
  });

  testWidgets('success shows the info notice and never says Completed', (
    tester,
  ) async {
    final calls = <int>[];
    await _pumpCard(
      tester,
      originalQuantity: 10,
      onSubmit: (count) async => calls.add(count),
    );

    await tester.enterText(_countField, '7');
    await tester.pump();
    await tester.tap(_submitButton);
    await tester.pumpAndSettle();

    expect(calls, [7]);
    expect(find.text('Sent to the owner for confirmation.'), findsOneWidget);
    expect(find.text('Waiting for owner confirmation'), findsOneWidget);
    expect(
      find.text('7 eggs recorded. It is not final until the owner approves.'),
      findsOneWidget,
    );
    expect(find.textContaining('Completed'), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    expect(_submitButton, findsNothing);
  });

  testWidgets('a failed submission keeps the form and shows safe wording', (
    tester,
  ) async {
    await _pumpCard(
      tester,
      originalQuantity: 10,
      onSubmit: (_) async {
        throw const SharedAccessException(SharedAccessFailure.rejected);
      },
    );

    await tester.enterText(_countField, '4');
    await tester.pump();
    await tester.tap(_submitButton);
    await tester.pumpAndSettle();

    expect(find.text('Result not sent'), findsOneWidget);
    expect(
      find.text('We could not complete that request. Please try again.'),
      findsOneWidget,
    );
    expect(_countField, findsOneWidget);
  });

  testWidgets('a returned note is amber and allows a corrected resubmission', (
    tester,
  ) async {
    final calls = <int>[];
    await _pumpCard(
      tester,
      originalQuantity: 10,
      existingCount: 8,
      returnedNote: 'Count looks too high',
      onSubmit: (count) async => calls.add(count),
    );

    expect(
      find.text('The owner returned this count: Count looks too high'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(_countField, findsOneWidget);

    await tester.enterText(_countField, '6');
    await tester.pump();
    expect(_submitEnabled(tester), isTrue);
    await tester.tap(_submitButton);
    await tester.pumpAndSettle();

    expect(calls, [6]);
    expect(find.text('Sent to the owner for confirmation.'), findsOneWidget);
  });

  testWidgets('read-only hides the form and shows only status', (tester) async {
    final calls = <int>[];
    await _pumpCard(
      tester,
      originalQuantity: 10,
      existingCount: 4,
      readOnly: true,
      onSubmit: (count) async => calls.add(count),
    );

    expect(find.byType(TextField), findsNothing);
    expect(_submitButton, findsNothing);
    expect(find.text('Waiting for owner confirmation'), findsOneWidget);
    expect(find.textContaining('4 eggs recorded'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('a non-monitor sees the neutral unavailable state', (
    tester,
  ) async {
    final api = _FakeSharedAccessApi();
    await _pumpView(tester, api: api, isMonitor: false);

    expect(
      find.text('This incubation is not shared with this account.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(_submitButton, findsNothing);
    expect(find.byType(MonitorBanner), findsNothing);
    expect(api.listAccessCalls, 0);
  });

  testWidgets('a monitor sees the banner, heading and provisional form', (
    tester,
  ) async {
    final api = _FakeSharedAccessApi();
    final calls = <int>[];
    await _pumpView(
      tester,
      api: api,
      isMonitor: true,
      onSubmitResult: (count) async => calls.add(count),
    );

    expect(api.listAccessCalls, 1);
    expect(find.byType(MonitorBanner), findsOneWidget);
    expect(find.textContaining("Kath's incubator"), findsOneWidget);
    expect(find.byKey(const Key('monitor-view-heading')), findsOneWidget);
    expect(find.text('Batch #7'), findsOneWidget);
    expect(_submitButton, findsOneWidget);
    expect(
      find.text(
        'This will be sent to the owner for confirmation. '
        'It is not final until the owner approves.',
      ),
      findsOneWidget,
    );

    await tester.enterText(_countField, '5');
    await tester.pump();
    await tester.tap(_submitButton);
    await tester.pumpAndSettle();

    expect(calls, [5]);
    expect(find.text('Sent to the owner for confirmation.'), findsOneWidget);
  });

  testWidgets('a redacted owner id still renders with a neutral label', (
    tester,
  ) async {
    final api = _FakeSharedAccessApi(
      ownerUserId: null,
      ownerUserIdRedacted: true,
    );
    await _pumpView(tester, api: api, isMonitor: true, ownerLabel: '');

    expect(tester.takeException(), isNull);
    expect(api.listAccessCalls, 1);
    expect(find.byType(MonitorBanner), findsOneWidget);
    expect(find.textContaining("Owner's incubator"), findsOneWidget);
    expect(find.text('Shared by Owner.'), findsOneWidget);
    expect(find.text('Owner'), findsWidgets);
    expect(_submitButton, findsOneWidget);
  });

  testWidgets('a raw account id is never shown as the owner label', (
    tester,
  ) async {
    const accountId = '0b9f0c4e-6f8a-4d3e-9a11-2c7d6e5f4a3b';
    final api = _FakeSharedAccessApi();
    await _pumpView(tester, api: api, isMonitor: true, ownerLabel: accountId);

    expect(tester.takeException(), isNull);
    expect(find.textContaining(accountId), findsNothing);
    expect(find.textContaining("Owner's incubator"), findsOneWidget);
  });

  testWidgets('an access failure shows safe wording and no result form', (
    tester,
  ) async {
    final api = _FakeSharedAccessApi()
      ..accessFailure = const SharedAccessException(
        SharedAccessFailure.unavailable,
      );
    await _pumpView(tester, api: api, isMonitor: true);

    expect(find.text('Shared incubation not loaded'), findsOneWidget);
    expect(
      find.text(
        'The shared access service is unavailable. Please try again later.',
      ),
      findsOneWidget,
    );
    expect(_submitButton, findsNothing);
    expect(find.byKey(const Key('monitor-view-retry')), findsOneWidget);
  });

  testWidgets('the monitor view renders at 320 px and 2x text without error', (
    tester,
  ) async {
    final api = _FakeSharedAccessApi();
    await _pumpView(
      tester,
      api: api,
      isMonitor: true,
      existingCount: 8,
      returnedNote: 'Please recount the eggs',
      width: 320,
      scale: 2,
    );

    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      _submitButton,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_submitButton, findsOneWidget);

    await _pumpCard(
      tester,
      originalQuantity: 10,
      existingCount: 5,
      readOnly: true,
      width: 320,
      scale: 2,
    );
    expect(tester.takeException(), isNull);
  });
}
