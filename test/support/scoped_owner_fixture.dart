import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

const fixtureOwnerId = '00000000-0000-4000-8000-000000000001';

/// Verified TEST assignments from the 2026-12-10 read-only preflight.
/// Test-only facts: production code never hardcodes this email or session id.
const fixtureAdminEmail = 'admin@gmail.com';
const fixtureAdminUserId = '4520064b-d0ee-4b0b-8547-a0150a5df7cf';
const fixtureDemoSessionId = 13;

/// Local SDK identity fixture, not proof of a valid signature or hosted Auth.
/// UI/data tests explicitly opt into a verified non-anonymous owner account.
Future<void> useVerifiedFixtureOwner(SupabaseClient client) async {
  String part(Map<String, Object> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final expires = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
  await client.auth.recoverSession(
    jsonEncode({
      'access_token':
          '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
          '${part({'sub': fixtureOwnerId, 'exp': expires})}.fixture-signature',
      'refresh_token': 'fixture-refresh-token',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': expires,
      'user': {
        'id': fixtureOwnerId,
        'aud': 'authenticated',
        'email': 'owner@example.invalid',
        'created_at': '2026-11-06T00:00:00Z',
        'email_confirmed_at': '2026-11-06T00:00:00Z',
        'is_anonymous': false,
        'app_metadata': {},
        'user_metadata': {},
      },
    }),
  );
}

/// Supplements legacy REST fakes with explicit owned IDs. It grants no arbitrary
/// session: each test supplies its own known record IDs. All requests remain
/// in-process. Dedicated security tests assert request scopes independently.
class ScopedOwnerFixture extends http.BaseClient {
  ScopedOwnerFixture(this.inner, {required this.ownedIds});
  final http.Client inner;
  final Iterable<int> Function() ownedIds;
  final List<http.BaseRequest> scopeRequests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final table = request.url.pathSegments.last;
    if (const [
      'incubation_ownership',
      'incubation_memberships',
      'incubation_results',
    ].contains(table)) {
      scopeRequests.add(request);
      final rows =
          table == 'incubation_ownership' &&
              request.url.queryParameters['owner_user_id'] ==
                  'eq.$fixtureOwnerId'
          ? [
              for (final id in ownedIds().toSet()) {'session_id': id},
            ]
          : [];
      return http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(rows))),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    }
    return inner.send(request);
  }
}
