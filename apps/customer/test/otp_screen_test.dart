import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saha_customer/discovery/otp_screen.dart';
import 'package:saha_customer/l10n/app_localizations.dart';
import 'package:saha_customer/theme/saha_theme.dart';

void main() {
  testWidgets(
    'OTP screen shows six accessible cells and localized resend state',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: SahaTheme.light,
          darkTheme: SahaTheme.dark,
          home: OtpScreen(
            phone: '+9647700000000',
            shouldCreateUser: false,
            authConfigured: false,
            onBack: () {},
            onVerified: () {},
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(TextField), findsNWidgets(6));
      expect(find.text('أدخل الرمز'), findsOneWidget);
      expect(find.bySemanticsLabel('الرقم 1'), findsOneWidget);
      expect(find.textContaining('يمكنك طلب رمز جديد بعد'), findsOneWidget);
    },
  );

  testWidgets('OTP paste never creates a local success without Auth', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: SahaTheme.light,
        home: OtpScreen(
          phone: '+9647700000000',
          shouldCreateUser: false,
          authConfigured: false,
          onBack: () {},
          onVerified: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.pump();

    expect(find.text('You’re verified!'), findsNothing);
    expect(
      find.text(
        'Sign-in is temporarily unavailable. You can still browse as a guest.',
      ),
      findsOneWidget,
    );
  });
}
