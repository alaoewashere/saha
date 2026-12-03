import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saha_customer/theme/palette.dart';
import 'package:saha_customer/theme/saha_theme.dart';

void main() {
  testWidgets('system theme follows platform; manual mode overrides it', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    Future<void> render(ThemeMode mode) => tester.pumpWidget(
      MaterialApp(
        theme: SahaTheme.light,
        darkTheme: SahaTheme.dark,
        themeMode: mode,
        home: const Scaffold(body: Text('SAHA')),
      ),
    );
    await render(ThemeMode.system);
    await tester.pumpAndSettle();
    var theme = Theme.of(tester.element(find.text('SAHA')));
    expect(theme.scaffoldBackgroundColor, SahaColors.dark['background']);
    expect(theme.colorScheme.primary, SahaColors.dark['primary']);
    expect(theme.colorScheme.secondary, SahaColors.dark['primary']);
    expect(theme.colorScheme.onPrimary, SahaColors.dark['on-primary']);
    await render(ThemeMode.light);
    await tester.pumpAndSettle();
    theme = Theme.of(tester.element(find.text('SAHA')));
    expect(theme.scaffoldBackgroundColor, SahaColors.light['background']);
    expect(theme.colorScheme.primary, SahaColors.light['primary']);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await render(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('SAHA'))).brightness,
      Brightness.dark,
    );
  });
}
