import 'package:flutter/material.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/common/warm_background.dart';

// ══════════════════════════════════════════════
// LANDING PAGE
// ══════════════════════════════════════════════

/// Public welcome/onboarding flow.
///
/// Presentation only: warm branded backdrop, illustration area, headline
/// hierarchy and pill action. The slide copy, Skip/Next/Get Started/Admin
/// entries, page indicator and navigation behaviour are unchanged.
class LandingPage extends StatefulWidget {
  const LandingPage({
    super.key,
    this.workspaceBuilder,
    this.adminWorkspaceBuilder,
  });

  /// Production supplies the account gate; public browsing never opens records.
  final WidgetBuilder? workspaceBuilder;
  final WidgetBuilder? adminWorkspaceBuilder;

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const _slides = [
    _OnboardingSlide(
      icon: Icons.egg_outlined,
      title: 'Smarter Hatching, Better Results.',
      body:
          'SmartHatch helps you monitor and manage your egg incubation with ease.',
    ),
    _OnboardingSlide(
      icon: Icons.monitor_heart_outlined,
      title: 'Track Your Incubation',
      body:
          'Keep track of your eggs, incubation progress, temperature, and expected hatch date in one place.',
    ),
    _OnboardingSlide(
      icon: Icons.inventory_2_outlined,
      title: 'Manage Your Batches',
      body:
          'Review previous incubation batches and easily check your results anytime.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goHome() => _openWorkspace(widget.workspaceBuilder);

  void _openWorkspace(WidgetBuilder? builder) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder:
            builder ??
            (_) => const Scaffold(
              body: Center(child: Text('Account service unavailable.')),
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.peach,
      body: WarmBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight:
                    MediaQuery.of(context).size.height -
                    MediaQuery.of(context).padding.top -
                    MediaQuery.of(context).padding.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Skip button — top-right
                  Align(
                    alignment: Alignment.topRight,
                    child: TextButton(
                      onPressed: _goHome,
                      child: Text(
                        'Skip',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryDarkPressed,
                        ),
                      ),
                    ),
                  ),
                  if (widget.adminWorkspaceBuilder != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () =>
                            _openWorkspace(widget.adminWorkspaceBuilder),
                        child: const Text('Admin sign in'),
                      ),
                    ),

                  // Page view — the illustration + copy area.
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.55,
                    child: PageView.builder(
                      controller: _pageController,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _slides.length,
                      onPageChanged: (index) {
                        setState(() => _currentPage = index);
                      },
                      itemBuilder: (context, index) {
                        final slide = _slides[index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          // Scrollable so a slide never clips its text at very
                          // large accessibility text sizes; when the content
                          // fits it renders centered exactly as before.
                          child: Center(
                            child: SingleChildScrollView(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  // Illustration area — a soft peach halo with
                                  // a white brand disc; slide 1 carries the
                                  // SmartHatch logo, the rest their icons.
                                  Container(
                                    width: 132,
                                    height: 132,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          AppColors.primary.withValues(
                                            alpha: 0.16,
                                          ),
                                          AppColors.peach,
                                        ],
                                      ),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.primaryDark.withValues(
                                          alpha: 0.12,
                                        ),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.primaryDark
                                              .withValues(alpha: 0.10),
                                          blurRadius: 28,
                                          offset: const Offset(0, 10),
                                        ),
                                      ],
                                    ),
                                    child: Center(
                                      child: index == 0
                                          ? Container(
                                              width: 98,
                                              height: 98,
                                              decoration: const BoxDecoration(
                                                color: Colors.white,
                                                shape: BoxShape.circle,
                                              ),
                                              child: Center(
                                                child: Semantics(
                                                  image: true,
                                                  label: 'SmartHatch logo',
                                                  excludeSemantics: true,
                                                  child: SizedBox(
                                                    width: 84,
                                                    height: 84,
                                                    child: Image.asset(
                                                      'assets/logo.png',
                                                      fit: BoxFit.contain,
                                                      errorBuilder:
                                                          (
                                                            context,
                                                            error,
                                                            stackTrace,
                                                          ) => Icon(
                                                            slide.icon,
                                                            size: 56,
                                                            color: AppColors
                                                                .primaryDark,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            )
                                          : Icon(
                                              slide.icon,
                                              size: 60,
                                              color: AppColors.primaryDark,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 40),

                                  // Title - kept on one line whenever the
                                  // natural width fits, natural word wrap
                                  // otherwise. No hardcoded line breaks, no
                                  // shrinking, no clipping.
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final style = const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryDark,
                                        height: 1.3,
                                        letterSpacing: -0.2,
                                      );
                                      // Measure with the current text scale so
                                      // accessibility sizing decides correctly.
                                      final double fontSize =
                                          MediaQuery.textScalerOf(
                                            context,
                                          ).scale(style.fontSize!);
                                      final painter = TextPainter(
                                        text: TextSpan(
                                          text: slide.title,
                                          style: style.copyWith(
                                            fontSize: fontSize,
                                          ),
                                        ),
                                        textDirection: TextDirection.ltr,
                                      )..layout();
                                      final bool oneLine =
                                          painter.width <= constraints.maxWidth;
                                      painter.dispose();
                                      return Text(
                                        slide.title,
                                        textAlign: TextAlign.center,
                                        maxLines: oneLine ? 1 : null,
                                        style: style,
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 14),

                                  // Body
                                  Text(
                                    slide.body,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      color: AppColors.textSecondary,
                                      height: 1.55,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // Bottom controls
                  Padding(
                    padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
                    child: Column(
                      children: [
                        // Page indicator dots
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(_slides.length, (i) {
                            final isActive = i == _currentPage;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              width: isActive ? 24 : 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: isActive
                                    ? AppColors.primaryDark
                                    : AppColors.borderWarm,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 28),

                        // Main action button — full-width readable pill with a
                        // soft brand shadow; the height grows with large text.
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () {
                              if (_currentPage < _slides.length - 1) {
                                _pageController.nextPage(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                );
                              } else {
                                _goHome();
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryDark,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(48, 54),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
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
                            child: Text(
                              _currentPage < _slides.length - 1
                                  ? 'Next'
                                  : 'Get Started',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Account access is required after the public overview.
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingSlide {
  final IconData icon;
  final String title;
  final String body;

  const _OnboardingSlide({
    required this.icon,
    required this.title,
    required this.body,
  });
}
