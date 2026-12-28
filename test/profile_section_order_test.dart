import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/screens/profile/profile_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/widgets/common/profile_option.dart';

/// Hand-written fake of the owner-facing port: these placement tests never
/// open a shared-access screen, so no Supabase client or network is used.
class _FakeAccessApi implements SharedAccessApi {
  @override
  Future<AccessList> listAccess(int sessionId) async {
    throw UnimplementedError('Not used by these placement tests.');
  }

  @override
  Future<IncubationMember> inviteMonitor(int sessionId, String email) async {
    throw UnimplementedError('Not used by these placement tests.');
  }

  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async {
    throw UnimplementedError('Not used by these placement tests.');
  }

  @override
  Future<void> markNotification(String id, NotificationState state) async {
    throw UnimplementedError('Not used by these placement tests.');
  }

  @override
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) async {
    throw UnimplementedError('Not used by these placement tests.');
  }

  @override
  Future<void> revokeMonitor(String membershipId) async {
    throw UnimplementedError('Not used by these placement tests.');
  }

  @override
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) async {
    throw UnimplementedError('Not used by these placement tests.');
  }
}

/// In-memory stand-in for [SupabaseService]: only the batch read used by the
/// "Invite a monitor" entry is needed here.
class _FakeService extends SupabaseService {
  _FakeService(this.sessions);

  final List<Map<String, dynamic>> sessions;

  @override
  String? getDisplayName() => 'Kath';

  @override
  Future<List<Map<String, dynamic>>> getSessions() async => sessions;

  @override
  Future<List<Map<String, dynamic>>> getPresets() async =>
      const <Map<String, dynamic>>[];
}

Map<String, dynamic> _session(int id, {String eggType = 'Chicken'}) {
  return <String, dynamic>{
    'id': id,
    'egg_type': eggType,
    'start_date': '2026-11-01',
    'status': 'Active',
    '_access_role': 'owner',
  };
}

Future<void> _pumpProfile(
  WidgetTester tester, {
  List<Map<String, dynamic>> sessions = const <Map<String, dynamic>>[],
}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: ProfileScreen(
        service: _FakeService(sessions),
        accessApi: _FakeAccessApi(),
        currentUserId: 'owner-user-id',
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _top(WidgetTester tester, Finder finder) {
  expect(finder, findsOneWidget);
  return tester.getTopLeft(finder).dy;
}

double _bottom(WidgetTester tester, Finder finder) {
  expect(finder, findsOneWidget);
  return tester.getBottomLeft(finder).dy;
}

void main() {
  testWidgets('Invitations sits in SHARED ACCESS before Shared access', (
    tester,
  ) async {
    await _pumpProfile(tester, sessions: [_session(11)]);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('profile-invitations')), findsOneWidget);
    expect(find.text('Invitations'), findsOneWidget);
    expect(
      find.text('Accept and open incubations shared with you'),
      findsOneWidget,
    );

    // Section order: ACCOUNT, then SHARED ACCESS.
    expect(
      _top(tester, find.text('ACCOUNT')),
      lessThan(_top(tester, find.text('Edit Profile'))),
    );
    expect(
      _top(tester, find.text('Edit Profile')),
      lessThan(_top(tester, find.text('Account'))),
    );
    expect(
      _top(tester, find.text('Account')),
      lessThan(_top(tester, find.text('SHARED ACCESS'))),
    );

    // Invitations belongs to SHARED ACCESS, before the owner-facing entries.
    final sharedLabelTop = _top(tester, find.text('SHARED ACCESS'));
    final invitationsTop = _top(
      tester,
      find.byKey(const Key('profile-invitations')),
    );
    final sharedAccessTop = _top(tester, find.text('Shared access'));
    final inviteMonitorTop = _top(
      tester,
      find.byKey(const Key('profile-invite-monitor')),
    );
    final settingsTop = _top(tester, find.text('SETTINGS'));

    expect(sharedLabelTop, lessThan(invitationsTop));
    expect(invitationsTop, lessThan(sharedAccessTop));
    expect(sharedAccessTop, lessThan(inviteMonitorTop));
    expect(inviteMonitorTop, lessThan(settingsTop));
  });

  testWidgets('Invitations is not in ACCOUNT', (tester) async {
    await _pumpProfile(tester, sessions: [_session(11)]);

    final invitationsTop = _top(
      tester,
      find.byKey(const Key('profile-invitations')),
    );
    final accountLabelTop = _top(tester, find.text('ACCOUNT'));
    final accountTileBottom = _bottom(tester, find.text('Account'));

    // Well below the ACCOUNT heading and its last tile, and after the
    // SHARED ACCESS heading rather than inside the account list.
    expect(invitationsTop, greaterThan(accountLabelTop));
    expect(invitationsTop, greaterThan(accountTileBottom));
    expect(
      invitationsTop,
      greaterThan(_top(tester, find.text('SHARED ACCESS'))),
    );
  });

  testWidgets('Invitations stays before the empty share notice', (
    tester,
  ) async {
    await _pumpProfile(tester, sessions: const <Map<String, dynamic>>[]);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('profile-invite-monitor')), findsNothing);
    expect(
      _top(tester, find.byKey(const Key('profile-invitations'))),
      lessThan(_top(tester, find.text('Shared access'))),
    );
    expect(
      _top(tester, find.text('Shared access')),
      lessThan(_top(tester, find.text('No batch to share yet'))),
    );
  });

  testWidgets('removed placeholder options no longer appear in Profile', (
    tester,
  ) async {
    await _pumpProfile(tester, sessions: [_session(11)]);

    expect(tester.takeException(), isNull);
    for (final label in <String>[
      'Dark Mode',
      'Language',
      'Temperature Unit',
      'Help & Support',
      'Privacy Policy',
    ]) {
      expect(find.text(label), findsNothing, reason: '$label was removed');
    }
    // The placeholder copy those entries relied on is gone too.
    expect(find.textContaining('not available yet'), findsNothing);
    expect(find.textContaining('future version'), findsNothing);
  });

  testWidgets('remaining Profile options keep the intended order', (
    tester,
  ) async {
    await _pumpProfile(tester, sessions: [_session(11)]);

    expect(tester.takeException(), isNull);
    // Edit Profile, Account, Invitations, Shared access, Invite a monitor,
    // Notifications and App Version.
    expect(find.byType(ProfileOption), findsNWidgets(7));

    expect(
      _top(tester, find.text('SHARED ACCESS')),
      lessThan(_top(tester, find.text('SETTINGS'))),
    );
    expect(
      _top(tester, find.text('SETTINGS')),
      lessThan(_top(tester, find.text('Notifications'))),
    );
    expect(
      _top(tester, find.text('Notifications')),
      lessThan(_top(tester, find.text('ABOUT'))),
    );
    expect(
      _top(tester, find.text('ABOUT')),
      lessThan(_top(tester, find.text('App Version'))),
    );
    // The divider separates the options from the sign-out action.
    final divider = find.byType(Divider);
    expect(divider, findsOneWidget);
    expect(
      _top(tester, find.text('App Version')),
      lessThan(_top(tester, divider)),
    );
  });
}
