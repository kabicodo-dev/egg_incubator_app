import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/screens/onboarding/landing_page.dart';
import 'package:egg_incubator_app/screens/startup/auth_gate.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';

// ──────────────────────────────────────────────
// Root Widget
// ──────────────────────────────────────────────

class SmartHatchApp extends StatelessWidget {
  const SmartHatchApp({
    super.key,
    this.home,
    this.authenticator,
    this.bypassAuthGate = false,
  });

  /// Optional isolated UI surface; normal startup still opens the landing page.
  final Widget? home;

  /// Account authenticator used by [AuthGate] to gate verified-user access.
  /// Defaults to a signed-out fallback for isolated/test previews.
  final AccountAuthenticator? authenticator;

  /// When true, [home] is shown directly without the [AuthGate]. Used by the
  /// missing-configuration startup path so its explanation is never hidden
  /// behind the account screen.
  final bool bypassAuthGate;

  @override
  Widget build(BuildContext context) {
    final effectiveAuthenticator =
        authenticator ?? const SignedOutAuthenticator();
    final Widget content = home ?? const LandingPage();

    return MaterialApp(
      title: 'SmartHatch',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: AppColors.background,
        useMaterial3: true,
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryDark,
            foregroundColor: Colors.white,
            disabledBackgroundColor: AppColors.borderWarm,
            disabledForegroundColor: AppColors.textSecondary,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primaryDark,
            side: const BorderSide(color: AppColors.borderWarm),
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primaryDark,
            minimumSize: const Size(48, 48),
          ),
        ),
        textTheme: GoogleFonts.poppinsTextTheme(),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          elevation: 0,
          centerTitle: true,
        ),
      ),
      home: bypassAuthGate
          ? content
          : AuthGate(authenticator: effectiveAuthenticator, child: content),
    );
  }
}
