import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:egg_incubator_app/app.dart';
import 'package:egg_incubator_app/config/supabase_config.dart';
import 'package:egg_incubator_app/screens/startup/missing_config_screen.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';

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
    // half-configured cloud session. Bypass the account gate so this
    // explanation is shown directly.
    runApp(
      SmartHatchApp(
        home: MissingConfigScreen(missingKeys: missing),
        bypassAuthGate: true,
      ),
    );
    return;
  }

  await Supabase.initialize(
    url: config.normalizedUrl,
    publishableKey: config.normalizedAnonKey,
  );

  // Wired authenticator for verified-account gating. No automatic anonymous
  // sign-in: an unauthenticated or anonymous visitor is held on
  // AccountAccessScreen until they sign in; the landing page is reachable only
  // by a verified, non-anonymous account.
  final authenticator = AccountAuthService(Supabase.instance.client.auth);

  runApp(SmartHatchApp(authenticator: authenticator));
}
