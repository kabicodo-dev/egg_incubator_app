import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:egg_incubator_app/app.dart';
import 'package:egg_incubator_app/config/supabase_config.dart';
import 'package:egg_incubator_app/screens/startup/missing_config_screen.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/screens/startup/startup_failure_screen.dart';
import 'config/shared_account_target.dart';

export 'app_exports.dart';

// ──────────────────────────────────────────────
// App Entry Point
// ──────────────────────────────────────────────

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Public settings arrive as build-time definitions, never as a bundled asset.
  final config = SupabaseConfig.fromEnvironment();
  final missing = missingSupabaseConfigKeys(
    url: config.url,
    anonKey: config.anonKey,
  );

  if (missing.isNotEmpty) {
    // Explain the missing settings instead of crashing or starting a
    // half-configured cloud session.
    runApp(SmartHatchApp(home: MissingConfigScreen(missingKeys: missing)));
    return;
  }

  try {
    // MAIN only, unless this APK was deliberately built for the test project
    // with SMARTHATCH_ALLOW_TEST_TARGET=true. No URL or key is rendered.
    if (!isAllowedAccountProject(
      config.normalizedUrl,
      allowTestTarget: allowTestAccountTarget,
    )) {
      throw StateError('Account project not allowed for this build');
    }
    await Supabase.initialize(
      url: config.normalizedUrl,
      publishableKey: config.normalizedAnonKey,
    );
    final authenticator = AccountAuthService.forClient(
      Supabase.instance.client,
    );
    // Discard unusable legacy credentials, never convert an anonymous account
    // or reassign its records. Verified restored accounts keep their session.
    if (Supabase.instance.client.auth.currentSession != null &&
        authenticator.status != AccountAuthStatus.signedIn) {
      await authenticator.signOut();
    }
    runApp(SmartHatchApp(authenticator: authenticator));
  } catch (_) {
    // Never render provider exceptions, URLs, keys or persisted credentials.
    runApp(const SmartHatchApp(home: StartupFailureScreen()));
  }
}
