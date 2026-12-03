import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:saha_customer/main.dart';

void main() {
  testWidgets('splash routes guests to auth and guest browsing opens Home', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      const ProviderScope(child: SahaApp(supabaseConfigured: false)),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Swipe up to enter'), findsOneWidget);
    expect(find.text('Find your field'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('welcome-enter')));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with email'), findsNothing);
    await tester.ensureVisible(find.text('Browse as guest'));
    await tester.tap(find.text('Browse as guest'));
    await tester.pumpAndSettle();
    expect(find.text('Find your field'), findsOneWidget);
    expect(find.text('Profile'), findsNothing);
  });
}
