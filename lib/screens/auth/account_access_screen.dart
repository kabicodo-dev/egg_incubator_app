import 'package:flutter/material.dart';
import 'package:egg_incubator_app/models/farmer_notice.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';
import 'package:egg_incubator_app/widgets/common/warm_background.dart';

// ══════════════════════════════════════════════
// ACCOUNT ACCESS SCREEN
// ══════════════════════════════════════════════

/// Email/password sign-in and sign-up for the approved account flow.
///
/// Hosted email confirmation, redirect configuration and Android callbacks
/// still need integration verification. Signing in never assigns incubator
/// records, starts incubation or connects to hardware.
///
/// Presentation only: warm branded backdrop, headline hierarchy and rounded
/// inputs. Every field key, notice, validation path and navigation callback
/// below is unchanged from the original screen.
///
/// This is the single account area for the app: both the ordinary entry and
/// [adminEntry] render the same full-bleed form without a toolbar, rather than
/// a separate "Admin sign in" surface. Ordinary mode offers a small "Admin"
/// link below the account actions; it swaps the same form into the
/// [adminEntry] wording and back again, so no page is pushed.
class AccountAccessScreen extends StatefulWidget {
  const AccountAccessScreen({
    super.key,
    required this.authenticator,
    this.onSignedIn,
    this.adminEntry = false,
  });

  final AccountAuthenticator authenticator;
  final VoidCallback? onSignedIn;
  final bool adminEntry;

  @override
  State<AccountAccessScreen> createState() => _AccountAccessScreenState();
}

enum _AccessMode { signIn, signUp }

class _AccountAccessScreenState extends State<AccountAccessScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  _AccessMode _mode = _AccessMode.signIn;
  late bool _adminEntry = widget.adminEntry;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _submitting = false;
  FarmerNotice? _notice;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  bool get _isSignUp => _mode == _AccessMode.signUp;

  void _switchMode(_AccessMode mode) {
    if (_submitting || mode == _mode) return;
    setState(() {
      _mode = mode;
      _notice = null;
      _confirmController.clear();
    });
  }

  /// Swaps this same form between the ordinary and admin wording. Admin mode
  /// stays sign-in-only, mirroring the [AccountAccessScreen.adminEntry] entry,
  /// so leaving sign-up is handled by the existing mode switch rules.
  void _setAdminMode(bool admin) {
    if (_submitting || admin == _adminEntry) return;
    setState(() {
      _adminEntry = admin;
      if (admin) _mode = _AccessMode.signIn;
      _notice = null;
      _confirmController.clear();
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;

    if (_isSignUp && _passwordController.text != _confirmController.text) {
      setState(
        () => _notice = const FarmerNotice(
          title: 'Passwords do not match',
          message: 'Re-enter the same password in both fields.',
          tone: FarmerNoticeTone.warning,
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
      _notice = null;
    });

    try {
      final result = _isSignUp
          ? await widget.authenticator.signUp(
              email: _emailController.text,
              password: _passwordController.text,
            )
          : await widget.authenticator.signIn(
              email: _emailController.text,
              password: _passwordController.text,
            );
      if (!mounted) return;

      if (result == AccountAuthStatus.verificationRequired) {
        setState(() {
          _submitting = false;
          _notice = const FarmerNotice(
            title: 'Verify your email',
            message:
                'Open the verification link we sent to your email address, '
                'then come back and sign in.',
            tone: FarmerNoticeTone.information,
          );
        });
        return;
      }

      if (result != AccountAuthStatus.signedIn) {
        throw const AccountAuthException(AccountAuthFailure.unavailable);
      }
      setState(() {
        _submitting = false;
        _notice = const FarmerNotice(
          title: 'Signed in',
          message:
              'Your account is ready. Incubator records appear only after the '
              'team assigns them to this account.',
          tone: FarmerNoticeTone.success,
        );
        _passwordController.clear();
        _confirmController.clear();
      });
      widget.onSignedIn?.call();
    } on AccountAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _notice = FarmerNotice(
          title: _isSignUp
              ? 'Account was not created'
              : 'Sign-in was not completed',
          message: error.message,
          tone: FarmerNoticeTone.error,
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _notice = const FarmerNotice(
          title: 'Account service unavailable',
          message: 'Please check your connection and try again.',
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  Future<void> _clearSession() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.authenticator.signOut();
      if (!mounted) return;
      setState(() {
        _passwordController.clear();
        _confirmController.clear();
        _notice = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _notice = const FarmerNotice(
          title: 'Account service unavailable',
          message: 'Please try again before signing in with another account.',
          tone: FarmerNoticeTone.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final actionLabel = _isSignUp ? 'Create account' : 'Sign in';
    // One account area for every entry. The admin entry keeps the ordinary
    // sign-in form; it only notes the owner-assignment limit and stays
    // sign-in-only. The explanatory subtitles keep their original,
    // meaning-bearing wording verbatim.
    final headline = _isSignUp ? 'Create your account' : 'Welcome back';
    final subtitle = _adminEntry
        ? 'Use the same SmartHatch account as the website. '
              'Administration is limited to incubations assigned '
              'to you as owner; signing in does not grant access.'
        : _isSignUp
        ? 'Create an account with your email address. The team '
              'assigns your incubator records afterwards.'
        : 'Sign in to see the incubator records assigned to '
              'your account.';

    // The root entry has no toolbar, so the warm backdrop fills the whole
    // window. Pushed entries get a fixed back row above the scroll area: the
    // control stays visible and form content never scrolls underneath it.
    final showBack = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;

    return Scaffold(
      backgroundColor: AppColors.peach,
      body: WarmBackground(
        child: SafeArea(
          child: Column(
            children: [
              if (showBack)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 4, 0),
                    child: BackButton(color: AppColors.primaryDarkPressed),
                  ),
                ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _BrandMark(),
                          const SizedBox(height: 20),
                          Text(
                            headline,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  fontSize: 30,
                                  height: 1.2,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                  color: AppColors.primaryDark,
                                ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontSize: 14.5,
                                  height: 1.55,
                                  color: AppColors.textSecondary,
                                ),
                          ),
                          if (_notice != null) ...[
                            const SizedBox(height: 24),
                            FarmerNoticeCard(notice: _notice!),
                          ],
                          const SizedBox(height: 24),
                          TextField(
                            key: const Key('account-email'),
                            controller: _emailController,
                            enabled: !_submitting,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            autofillHints: const [AutofillHints.email],
                            decoration: _decoration(
                              label: 'Email address',
                              icon: Icons.mail_outline,
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            key: const Key('account-password'),
                            controller: _passwordController,
                            enabled: !_submitting,
                            obscureText: _obscurePassword,
                            textInputAction: _isSignUp
                                ? TextInputAction.next
                                : TextInputAction.done,
                            autofillHints: [
                              _isSignUp
                                  ? AutofillHints.newPassword
                                  : AutofillHints.password,
                            ],
                            onSubmitted: (_) {
                              if (!_isSignUp) _submit();
                            },
                            decoration:
                                _decoration(
                                  label: 'Password',
                                  icon: Icons.lock_outline,
                                ).copyWith(
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword
                                        ? 'Show password'
                                        : 'Hide password',
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                    onPressed: _submitting
                                        ? null
                                        : () => setState(
                                            () => _obscurePassword =
                                                !_obscurePassword,
                                          ),
                                  ),
                                ),
                          ),
                          if (_isSignUp) ...[
                            const SizedBox(height: 16),
                            TextField(
                              key: const Key('account-confirm'),
                              controller: _confirmController,
                              enabled: !_submitting,
                              obscureText: _obscureConfirmPassword,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.newPassword],
                              onSubmitted: (_) => _submit(),
                              decoration:
                                  _decoration(
                                    label: 'Confirm password',
                                    icon: Icons.lock_outline,
                                  ).copyWith(
                                    suffixIcon: IconButton(
                                      tooltip: _obscureConfirmPassword
                                          ? 'Show confirm password'
                                          : 'Hide confirm password',
                                      icon: Icon(
                                        _obscureConfirmPassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: _submitting
                                          ? null
                                          : () => setState(
                                              () => _obscureConfirmPassword =
                                                  !_obscureConfirmPassword,
                                            ),
                                    ),
                                  ),
                            ),
                          ],
                          const SizedBox(height: 28),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              key: const Key('account-submit'),
                              onPressed: _submitting ? null : _submit,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryDark,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: AppColors.primaryDark,
                                disabledForegroundColor: Colors.white,
                                minimumSize: const Size(48, 54),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 14,
                                ),
                                elevation: 3,
                                shadowColor: AppColors.primaryDark.withValues(
                                  alpha: 0.35,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                              ),
                              child: _submitting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      actionLabel,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                          if (!_adminEntry) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              key: const Key('account-switch-mode'),
                              onPressed: _submitting
                                  ? null
                                  : () => _switchMode(
                                      _isSignUp
                                          ? _AccessMode.signIn
                                          : _AccessMode.signUp,
                                    ),
                              child: Text(
                                _isSignUp
                                    ? 'I already have an account'
                                    : 'Create an account',
                                style: const TextStyle(
                                  color: AppColors.primaryDarkPressed,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          // Small, secondary link that swaps this same form
                          // into the admin wording; it never pushes a page or
                          // adds a toolbar.
                          const SizedBox(height: 8),
                          TextButton(
                            key: const Key('account-admin-toggle'),
                            onPressed: _submitting
                                ? null
                                : () => _setAdminMode(!_adminEntry),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: AppColors.textSecondary,
                              textStyle: const TextStyle(fontSize: 13),
                            ),
                            child: Text(
                              _adminEntry
                                  ? 'Not an admin? Sign in normally'
                                  : 'Admin',
                            ),
                          ),
                          const SizedBox(height: 4),
                          TextButton(
                            onPressed: _submitting ? null : _clearSession,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.textSecondary,
                              textStyle: const TextStyle(fontSize: 13),
                            ),
                            child: const Text('Reset sign-in on this device'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration({required String label, required IconData icon}) {
    const radius = BorderRadius.all(Radius.circular(AppRadius.control));
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: AppColors.textSecondary,
      ),
      floatingLabelStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppColors.primaryDark,
      ),
      prefixIcon: Icon(icon, size: 22, color: AppColors.textSecondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      filled: true,
      fillColor: AppColors.cream,
      border: const OutlineInputBorder(borderRadius: radius),
      enabledBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.borderWarm, width: 1.2),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.primaryDark, width: 1.8),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.danger, width: 1.4),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.danger, width: 1.8),
      ),
    );
  }
}

/// White circular brand mark carrying the existing SmartHatch logo asset,
/// with an egg-icon fallback when the asset cannot load.
class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 88,
        height: 88,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryDark.withValues(alpha: 0.18),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Center(
          child: Semantics(
            image: true,
            label: 'SmartHatch logo',
            excludeSemantics: true,
            child: SizedBox(
              width: 62,
              height: 62,
              child: Image.asset(
                'assets/logo.png',
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.egg_outlined,
                  size: 44,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
