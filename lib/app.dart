import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/screens/onboarding/landing_page.dart';
import 'package:egg_incubator_app/screens/startup/auth_gate.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/navigation/main_navigation.dart';
import 'screens/shared_access/owned_administration_screen.dart';

// ──────────────────────────────────────────────
// Root Widget
// ──────────────────────────────────────────────

class SmartHatchApp extends StatelessWidget {
  const SmartHatchApp({super.key, this.home, this.authenticator});

  /// Optional isolated UI surface; normal startup still opens the landing page.
  final Widget? home;
  final AccountAuthenticator? authenticator;

  @override
  Widget build(BuildContext context) {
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
      home:
          home ??
          LandingPage(
            adminWorkspaceBuilder: (_) => authenticator == null
                ? const Scaffold(
                    body: Center(child: Text('Account service unavailable.')),
                  )
                : AuthGate(
                    authenticator: authenticator!,
                    adminEntry: true,
                    child: const OwnedAdministrationScreen(),
                  ),
            workspaceBuilder: (_) => authenticator == null
                ? const Scaffold(
                    body: Center(child: Text('Account service unavailable.')),
                  )
                : AuthGate(
                    authenticator: authenticator!,
                    child: const MainNavigation(),
                  ),
          ),
    );
  }
}
