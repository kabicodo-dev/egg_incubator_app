import 'package:flutter/widgets.dart';
import '../screens/startup/auth_gate.dart';
import 'shared_workspace_service.dart';
import 'account_auth_service.dart';

/// Only a verified account scope can construct the production reader. Tests
/// inject the reader directly; missing scope never enables legacy/global reads.
SharedWorkspaceReader? sharedWorkspaceReaderFor(BuildContext context) {
  final auth = AccountSessionScope.maybeOf(context);
  if (auth is! AccountBackendClient) return null;
  final client = (auth as AccountBackendClient).accountClient;
  return client == null ? null : SharedWorkspaceService(client, auth!);
}
