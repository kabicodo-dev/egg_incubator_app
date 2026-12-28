import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:egg_incubator_app/models/farmer_notice.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/models/shared_workspace.dart';
import 'package:egg_incubator_app/navigation/main_navigation.dart';
import 'package:egg_incubator_app/screens/history/history_screen.dart';
import 'package:egg_incubator_app/screens/home/home_screen.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/services/shared_workspace_request_guard.dart';
import 'package:egg_incubator_app/services/shared_workspace_service.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _account = '00000000-0000-0000-0000-000000000001';

/// A verified local account whose status stream can be re-emitted exactly like
/// Supabase's TOKEN_REFRESHED event: same status, same user id.
class _RefreshAuth implements AccountAuthenticator, AccountSessionIdentity {
  final events = StreamController<AccountAuthStatus>.broadcast(sync: true);

  @override
  AccountAuthStatus status = AccountAuthStatus.signedIn;

  @override
  String? accountIdentity = _account;

  @override
  Stream<AccountAuthStatus> get statusChanges => events.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reader implements SharedWorkspaceReader {
  _Reader(this._load);

  final Future<SharedWorkspace> Function(int call) _load;
  int loads = 0;

  @override
  Future<SharedWorkspace> load() {
    loads++;
    return _load(loads);
  }

  @override
  SupabaseClient get client => throw UnimplementedError();

  @override
  Future<SharedWorkspaceSession> session(SharedSessionId id) =>
      throw UnimplementedError();

  @override
  void dispose() {}
}

/// Uses the production guard around an in-memory read, so the screen test
/// exercises the real account-session boundary without HTTP.
class _GuardedReader implements SharedWorkspaceReader {
  _GuardedReader(AccountAuthenticator auth, this._request)
    : _guard = SharedWorkspaceRequestGuard(auth);

  final SharedWorkspaceRequestGuard _guard;
  final Future<SharedWorkspace> Function() _request;

  @override
  Future<SharedWorkspace> load() => _guard.read(_request);

  @override
  SupabaseClient get client => throw UnimplementedError();

  @override
  Future<SharedWorkspaceSession> session(SharedSessionId id) =>
      throw UnimplementedError();

  @override
  void dispose() => _guard.dispose();
}

class _Service extends SupabaseService {
  _Service(this._read);

  final Future<List<Map<String, dynamic>>> Function(int call) _read;
  int reads = 0;

  @override
  Future<List<Map<String, dynamic>>> getSessions() {
    reads++;
    return _read(reads);
  }

  @override
  Future<Map<String, dynamic>?> getSessionById(int id) async => null;
}

Map<String, dynamic> _row({int id = 7, String role = 'owner'}) => {
  'id': id,
  'egg_type': 'Chicken',
  'egg_quantity': 8,
  'start_date': '2026-12-01T00:00:00.000',
  'eggs_hatched': null,
  'status': 'Active',
  '_access_role': role,
};

SharedWorkspace _workspace() => SharedWorkspace.parse(
  jsonDecode(File('test/fixtures/shared_workspace_v1.json').readAsStringSync()),
  accountId: _account,
);

void _tallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pump(WidgetTester tester, Widget screen) async {
  _tallSurface(tester);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

/// Wraps a screen in the tab shell so a test can trigger the same reload a
/// farmer gets when returning to the tab, without replacing the screen state.
Future<void> _pumpReloadable(
  WidgetTester tester,
  Widget screen,
  ValueNotifier<bool> active,
) async {
  _tallSurface(tester);
  await tester.pumpWidget(
    MaterialApp(
      home: ValueListenableBuilder<bool>(
        valueListenable: active,
        builder: (context, value, child) =>
            TabShell(active: value, child: child!),
        child: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Home renders records on first load while a same-account token refresh happens',
    (tester) async {
      final auth = _RefreshAuth();
      final response = Completer<SharedWorkspace>();
      final reader = _GuardedReader(auth, () => response.future);
      addTearDown(() async {
        reader.dispose();
        await auth.events.close();
      });

      _tallSurface(tester);
      await tester.pumpWidget(
        MaterialApp(home: HomeScreen(workspaceReader: reader)),
      );
      await tester.pump();

      // TOKEN_REFRESHED: same account, new token. It must not invalidate the
      // read that was already in flight.
      auth.events.add(AccountAuthStatus.signedIn);
      response.complete(_workspace());
      await tester.pumpAndSettle();

      expect(find.textContaining('could not be loaded'), findsNothing);
      // The shared fixture keeps its exact bigint label; any rendered batch
      // row proves the first load succeeded.
      expect(find.textContaining('Batch #'), findsWidgets);
      expect(
        find.textContaining('Showing your batches and incubations shared'),
        findsNothing,
      );
    },
  );

  for (final tab in ['Home', 'History']) {
    testWidgets(
      '$tab retries once after a transient auth/network failure and renders records',
      (tester) async {
        final reader = _Reader((call) async {
          if (call == 1) {
            throw const SharedWorkspaceUnavailable(transient: true);
          }
          return _workspace();
        });
        final service = _Service(
          (call) async =>
              throw const SharedWorkspaceUnavailable(transient: true),
        );
        final screen = tab == 'Home'
            ? HomeScreen(workspaceReader: reader, service: service)
            : HistoryScreen(workspaceReader: reader, service: service);

        _tallSurface(tester);
        await tester.pumpWidget(MaterialApp(home: screen));
        // Let the first workspace read and its fallback attempt fail.
        await tester.pump();
        await tester.pump();
        expect(reader.loads, 1);
        expect(service.reads, 1);

        // The single short retry then reads successfully.
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        expect(reader.loads, 2);
        expect(find.textContaining('Batch #'), findsWidgets);
        expect(find.textContaining('could not be loaded'), findsNothing);
      },
    );

    testWidgets('$tab clears the red error when a later load succeeds', (
      tester,
    ) async {
      final reader = _Reader((call) async {
        if (call == 1) throw StateError('first load failed');
        return _workspace();
      });
      final service = _Service(
        (call) async => throw StateError('fallback failed'),
      );
      final active = ValueNotifier<bool>(false);
      addTearDown(active.dispose);
      final screen = tab == 'Home'
          ? HomeScreen(workspaceReader: reader, service: service)
          : HistoryScreen(workspaceReader: reader, service: service);

      await _pumpReloadable(tester, screen, active);
      expect(find.textContaining('could not be loaded'), findsOneWidget);
      expect(reader.loads, 1);
      expect(service.reads, 1);

      // Returning to the tab performs the normal later load.
      active.value = true;
      await tester.pumpAndSettle();

      expect(find.textContaining('could not be loaded'), findsNothing);
      expect(find.textContaining('Batch #'), findsWidgets);
      expect(reader.loads, 2);
    });

    testWidgets(
      '$tab shows a neutral fallback notice only after the fallback actually ran',
      (tester) async {
        final reader = _Reader(
          (call) async => throw const WorkspaceRpcMissing(),
        );
        final service = _Service((call) async => [_row()]);

        await _pump(
          tester,
          tab == 'Home'
              ? HomeScreen(workspaceReader: reader, service: service)
              : HistoryScreen(workspaceReader: reader, service: service),
        );

        expect(service.reads, 1);
        expect(find.textContaining('Batch #1'), findsWidgets);
        expect(find.text('Shared workspace unavailable'), findsNothing);
        expect(find.textContaining('could not be loaded'), findsNothing);
        final noticeCard = tester.widget<FarmerNoticeCard>(
          find.ancestor(
            of: find.text(
              'Showing your batches and incubations shared with you.',
            ),
            matching: find.byType(FarmerNoticeCard),
          ),
        );
        expect(noticeCard.notice.tone, FarmerNoticeTone.information);
        expect(noticeCard.notice.title, 'Batches');
      },
    );
  }

  testWidgets('a successful workspace read shows no fallback notice', (
    tester,
  ) async {
    final reader = _Reader((call) async => _workspace());
    final service = _Service(
      (call) async => throw StateError('fallback must not run'),
    );

    await _pump(tester, HomeScreen(workspaceReader: reader, service: service));

    expect(find.textContaining('Batch #'), findsWidgets);
    expect(
      find.textContaining('Showing your batches and incubations shared'),
      findsNothing,
    );
    expect(service.reads, 0);
  });
}
