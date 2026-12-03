import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saha_customer/discovery/welcome_screen.dart';
import 'package:saha_customer/l10n/app_localizations.dart';

void main() {
  Future<void> mount(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    bool reduced = false,
    VoidCallback? guest,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: reduced);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    });
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.green,
            brightness: brightness,
          ),
        ),
        home: WelcomeScreen(
          language: language,
          themeMode: ThemeMode.system,
          authConfigured: false,
          onLanguageChanged: (_) {},
          onThemeChanged: (_) {},
          onBrowseGuest: guest ?? () {},
          onSignedIn: () {},
          onOtpRequested: (_, _) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final bubble = find.byKey(const ValueKey('welcome-glass-bubble'));
  final enter = find.byKey(const ValueKey('welcome-enter'));

  testWidgets(
    'short swipe resets, full swipe reveals sign-in, bubble remains movable',
    (tester) async {
      await mount(tester);
      expect(find.text('Continue with Google'), findsNothing);
      final initial = tester.getCenter(bubble);
      await tester.drag(bubble, const Offset(0, -35));
      await tester.pumpAndSettle();
      expect(tester.getCenter(bubble).dy, closeTo(initial.dy, 1));
      expect(find.text('Continue with Google'), findsNothing);
      await tester.drag(bubble, const Offset(0, -230));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Continue with Google'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Continue with Apple'), findsOneWidget);
      expect(find.text('Continue with email'), findsNothing);
      final before = tester.getCenter(bubble);
      await tester.drag(bubble, const Offset(45, -20));
      await tester.pumpAndSettle();
      expect(tester.getCenter(bubble).dx, greaterThan(before.dx));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final language in ['en', 'tr', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        '$language $brightness SE reduced motion and guest action',
        (tester) async {
          var browsed = false;
          await mount(
            tester,
            language: language,
            brightness: brightness,
            size: const Size(320, 568),
            reduced: true,
            guest: () => browsed = true,
          );
          await tester.ensureVisible(enter);
          await tester.tap(enter);
          await tester.pumpAndSettle();
          final t = AppLocalizations.of(tester.element(bubble))!;
          expect(find.text(t.continue_google), findsOneWidget);
          expect(find.text(t.continue_email), findsNothing);
          expect(
            Directionality.of(tester.element(bubble)),
            language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          await tester.ensureVisible(find.text(t.continue_google));
          await tester.tap(find.text(t.continue_google));
          await tester.pumpAndSettle();
          expect(find.text(t.authTemporarilyUnavailable), findsOneWidget);
          await tester.ensureVisible(find.text(t.browse_guest));
          await tester.tap(find.text(t.browse_guest));
          expect(browsed, isTrue);
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );
    }
  }

  testWidgets(
    'leaving during reveal cancels animation safely',
    (tester) async {
      await mount(tester);
      await tester.tap(enter);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
