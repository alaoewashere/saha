import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saha_customer/l10n/app_localizations.dart';
import 'package:saha_customer/main.dart';

void main() {
  testWidgets('shows localized foundation and selectors', (tester) async {
    ThemeMode? selectedTheme;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: FoundationScreen(
          language: 'system',
          supabaseConfigured: false,
          themeMode: ThemeMode.system,
          onLanguageChanged: (_) {},
          onThemeChanged: (value) => selectedTheme = value,
        ),
      ),
    );
    expect(find.text('تطبيق ساحة'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('تطبيق ساحة'))),
      TextDirection.rtl,
    );
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<ThemeMode>), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<ThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('داكن').last);
    expect(selectedTheme, ThemeMode.dark);
  });
}
