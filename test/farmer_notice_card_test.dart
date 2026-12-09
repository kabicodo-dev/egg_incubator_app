import 'package:egg_incubator_app/models/farmer_notice.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _titleKey = ValueKey('notice-title');

FarmerNotice noticeFor(FarmerNoticeTone tone) => FarmerNotice(
  title: 'Example status',
  message: 'What happened. What to do next.',
  tone: tone,
);

Future<void> show(
  WidgetTester tester,
  FarmerNotice notice, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 1200),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: FarmerNoticeCard(notice: notice, titleKey: _titleKey),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Nearest card surface around the heading (the icon chip is not an ancestor).
BoxDecoration decorationOf(WidgetTester tester) {
  final container = tester.widget<Container>(
    find
        .ancestor(of: find.byKey(_titleKey), matching: find.byType(Container))
        .first,
  );
  return container.decoration! as BoxDecoration;
}

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) /
      (la > lb ? lb + 0.05 : la + 0.05);
}

/// True when [color] is visibly warm/red rather than neutral.
bool isRedTinted(Color color) =>
    color.r - color.g > 0.05 && color.r - color.b > 0.05;

void main() {
  group('one notice per tone gets its own colour family', () {
    for (final tone in FarmerNoticeTone.values) {
      testWidgets('$tone renders its tone palette, never a shared grey box', (
        tester,
      ) async {
        final style = FarmerNoticeStyle.of(tone);
        await show(tester, noticeFor(tone));

        expect(decorationOf(tester).color, style.surfaceColor);
        expect(
          (decorationOf(tester).border! as Border).top.color,
          style.borderColor,
        );
        expect(
          tester.widget<Text>(find.byKey(_titleKey)).style!.color,
          style.titleColor,
        );
        expect(
          tester.widget<Icon>(find.byIcon(style.icon)).color,
          style.iconColor,
        );
        final chip = tester.widget<Container>(
          find
              .ancestor(
                of: find.byIcon(style.icon),
                matching: find.byType(Container),
              )
              .first,
        );
        expect(
          (chip.decoration! as BoxDecoration).color,
          style.iconSurfaceColor,
        );
        expect(
          tester
              .widget<Text>(find.text('What happened. What to do next.'))
              .style!
              .color,
          AppColors.textPrimary,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('error is red: red icon, red-tinted surface, red heading', (
      tester,
    ) async {
      await show(tester, noticeFor(FarmerNoticeTone.error));
      final style = FarmerNoticeStyle.of(FarmerNoticeTone.error);

      expect(style.iconColor, AppColors.danger);
      expect(style.titleColor, AppColors.danger);
      expect(isRedTinted(style.surfaceColor), isTrue);
      expect(isRedTinted(style.iconSurfaceColor), isTrue);
      expect(style.icon, Icons.error_outline);
    });

    testWidgets('warning is amber, not red', (tester) async {
      await show(tester, noticeFor(FarmerNoticeTone.warning));
      final style = FarmerNoticeStyle.of(FarmerNoticeTone.warning);

      expect(style.icon, Icons.warning_amber_rounded);
      // Amber: red > green > blue and warm rather than pink.
      expect(style.titleColor.r, greaterThan(style.titleColor.g));
      expect(style.titleColor.g, greaterThan(style.titleColor.b));
      expect(style.titleColor.g - style.titleColor.b, greaterThan(0.2));
      expect(isRedTinted(style.surfaceColor), isFalse);
    });

    testWidgets('success is green, not red', (tester) async {
      await show(tester, noticeFor(FarmerNoticeTone.success));
      final style = FarmerNoticeStyle.of(FarmerNoticeTone.success);

      expect(style.icon, Icons.check_circle_outline);
      expect(style.titleColor.g, greaterThan(style.titleColor.r));
      expect(style.titleColor.g, greaterThan(style.titleColor.b));
      expect(isRedTinted(style.surfaceColor), isFalse);
    });

    testWidgets(
      'information stays neutral so "not available yet" is not an error',
      (tester) async {
        await show(
          tester,
          const FarmerNotice(
            title: 'Help & Support is not available yet',
            message: 'Help & Support will be available in a future version.',
            tone: FarmerNoticeTone.information,
          ),
        );
        final style = FarmerNoticeStyle.of(FarmerNoticeTone.information);
        final surface = style.surfaceColor;

        expect(style.icon, Icons.info_outline);
        expect(style.iconColor, AppColors.textSecondary);
        expect(style.titleColor, AppColors.textPrimary);
        expect(style.titleColor, isNot(AppColors.danger));
        expect(isRedTinted(surface), isFalse);
        // Low-chroma warm neutral, not the old muted grey card tint.
        expect(
          [surface.r, surface.g, surface.b].reduce((a, b) => a > b ? a : b) -
              [surface.r, surface.g, surface.b].reduce((a, b) => a < b ? a : b),
          lessThan(0.06),
        );
        expect(find.text('Help & Support is not available yet'), findsOneWidget);
        expect(find.byIcon(Icons.error_outline), findsNothing);
      },
    );
  });

  group('notice contrast on the cream theme', () {
    for (final tone in FarmerNoticeTone.values) {
      test('$tone heading and message pass WCAG AA', () {
        final style = FarmerNoticeStyle.of(tone);

        expect(
          contrast(style.titleColor, style.surfaceColor),
          greaterThanOrEqualTo(4.5),
          reason: '$tone heading on its surface',
        );
        expect(
          contrast(AppColors.textPrimary, style.surfaceColor),
          greaterThanOrEqualTo(4.5),
          reason: '$tone message on its surface',
        );
        expect(
          contrast(style.iconColor, style.iconSurfaceColor),
          greaterThanOrEqualTo(3),
          reason: '$tone icon is a meaningful graphic',
        );
      });
    }

    test('every tone surface is distinct from the cream background', () {
      for (final tone in FarmerNoticeTone.values) {
        final style = FarmerNoticeStyle.of(tone);
        expect(
          contrast(style.surfaceColor, AppColors.background),
          isNot(1.0),
          reason: '$tone needs a visible card edge on the cream page',
        );
        expect(style.borderColor, isNot(AppColors.background));
      }
    });
  });

  group('320px at 2.0 text scale', () {
    for (final tone in FarmerNoticeTone.values) {
      testWidgets('$tone wraps without overflow', (tester) async {
        final notice = FarmerNotice(
          title: 'A long ${tone.name} heading that has to wrap safely',
          message:
              'A long explanation that still names the safe next step for the '
              'farmer without clipping or overflowing the card.',
          tone: tone,
        );
        await show(tester, notice, width: 320, scale: 2);

        expect(tester.takeException(), isNull);
        expect(find.text(notice.title), findsOneWidget);
        expect(find.text(notice.message), findsOneWidget);
        expect(
          tester.getSize(find.byType(FarmerNoticeCard)).width,
          lessThanOrEqualTo(320),
        );
      });
    }
  });
}
