import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:saha_customer/l10n/app_localizations.dart';
import 'package:saha_customer/discovery/avatar_selection_screen.dart';
import 'package:saha_customer/discovery/customer_avatars.dart';
import 'package:saha_customer/discovery/customer_shell.dart';
import 'package:saha_customer/discovery/repository.dart';
import 'package:saha_customer/discovery/widgets.dart';
import 'package:saha_customer/theme/saha_theme.dart';

class TestDiscovery implements DiscoveryRepository {
  int bookingReads = 0;
  bool fail = false;
  bool customerSignedIn = false;
  String? avatarId;
  @override
  bool get signedIn => customerSignedIn;
  @override
  Future<List<Market>> markets() async => const [
    Market(
      id: 'IQ',
      nameEn: 'Iraq',
      nameAr: 'العراق',
      nameTr: 'Irak',
      currency: 'IQD',
      timezone: 'Asia/Baghdad',
    ),
    Market(
      id: 'TR',
      nameEn: 'Türkiye',
      nameAr: 'تركيا',
      nameTr: 'Türkiye',
      currency: 'TRY',
      timezone: 'Europe/Istanbul',
    ),
  ];
  @override
  Future<List<City>> cities(String market) async => [
    City('$market-city', 'Test city'),
  ];
  @override
  Future<List<Field>> fields(String market) async {
    if (fail) throw StateError('test failure');
    return [
      Field(
        id: '$market-field',
        name: 'Test $market field',
        market: market,
        cityId: '$market-city',
        price: market == 'IQ' ? 10000 : 150000,
      ),
    ];
  }

  @override
  Future<List<Slot>> slots(String venue, DateTime day) async => [
    Slot(DateTime.utc(day.year, day.month, day.day, 12), true),
  ];
  @override
  Future<List<Map<String, dynamic>>> bookings() async {
    bookingReads++;
    return [];
  }

  @override
  Future<String?> customerAvatarId() async => avatarId;

  @override
  Future<void> saveCustomerAvatarId(String avatarId) async {
    if (!signedIn) throw StateError('customer_auth_required');
    this.avatarId = avatarId;
  }
}

Widget app(TestDiscovery repo, {String locale = 'en'}) => MaterialApp(
  locale: Locale(locale),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: SahaTheme.light,
  darkTheme: SahaTheme.dark,
  home: CustomerShell(
    repository: repo,
    language: locale,
    themeMode: ThemeMode.system,
    onLanguageChanged: (_) {},
    onThemeChanged: (_) {},
  ),
);

Future<void> pumpChangingScreens(WidgetTester tester) async {
  // The home avatar ring intentionally loops, so pump transitions for a
  // bounded interval rather than waiting for every animation to settle.
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('avatar catalog contains stable IDs for all exported assets', () {
    expect(CustomerAvatars.all, hasLength(45));
    expect(
      CustomerAvatars.all.map((avatar) => avatar.id).toSet(),
      hasLength(45),
    );
    expect(CustomerAvatars.all.first.id, 'avatar_01');
    expect(CustomerAvatars.all.last.id, 'avatar_45');
    for (final avatar in CustomerAvatars.all) {
      expect(avatar.assetPath, endsWith('${avatar.id.substring(7)}.png'));
    }
  });

  testWidgets('all exported avatar PNGs are bundled and loadable', (
    tester,
  ) async {
    for (final avatar in CustomerAvatars.all) {
      final data = await rootBundle.load(avatar.assetPath);
      expect(data.lengthInBytes, greaterThan(0), reason: avatar.id);
    }
  });

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
  });
  tearDown(
    () => TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .clearAccessibilityFeaturesTestValue(),
  );
  testWidgets(
    'anonymous market browsing, search, favorites and private booking guard',
    (tester) async {
      final repo = TestDiscovery();
      await tester.pumpWidget(app(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.explore_outlined).last);
      await tester.pumpAndSettle();
      expect(find.text('Test IQ field'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Türkiye'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'View all'));
      await tester.pumpAndSettle();
      expect(find.text('Test TR field'), findsOneWidget);
      expect(find.text('Test IQ field'), findsNothing);
      await tester.enterText(find.byType(SearchBar), 'not a matching field');
      await tester.pumpAndSettle();
      expect(find.textContaining('No published fields'), findsOneWidget);
      await tester.enterText(find.byType(SearchBar), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.calendar_month_outlined).last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Phone sign-in is not enabled'),
        findsOneWidget,
      );
      expect(repo.bookingReads, 0);
    },
  );
  testWidgets('field availability opens the booking flow entry point', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = TestDiscovery();
    await tester.pumpWidget(app(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.explore_outlined).last);
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test IQ field'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('15:00'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
    await tester.tap(find.text('15:00'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Book now'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Book now'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Book now'));
    await tester.pumpAndSettle();
    expect(
      find.text('Booking is not available for this field yet.'),
      findsOneWidget,
    );
  });
  testWidgets('Arabic discovery is RTL and handles a failed repository', (
    tester,
  ) async {
    final repo = TestDiscovery()..fail = true;
    await tester.pumpWidget(app(repo, locale: 'ar'));
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.byType(CustomerShell))),
      TextDirection.rtl,
    );
    await tester.scrollUntilVisible(
      find.text('حاول مجددًا'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
    expect(find.text('حاول مجددًا'), findsOneWidget);
  });
  testWidgets(
    'currency formatting keeps IQD integers and converts TRY minor units',
    (tester) async {
      late String iqd, tryPrice;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              iqd = fieldMoney(context, 15000, 'IQD');
              tryPrice = fieldMoney(context, 150000, 'TRY');
              return const SizedBox();
            },
          ),
        ),
      );
      expect(iqd, contains('15,000'));
      expect(tryPrice, contains('1,500.00'));
    },
  );
  testWidgets('compact dark Turkish discovery has no layout overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = TestDiscovery();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: SahaTheme.light,
        darkTheme: SahaTheme.dark,
        themeMode: ThemeMode.dark,
        home: CustomerShell(
          repository: repo,
          language: 'tr',
          themeMode: ThemeMode.dark,
          onLanguageChanged: (_) {},
          onThemeChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sahanı bul'), findsOneWidget);
    expect(find.text('Rezervasyonlar'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  testWidgets('home header greets guests and opens the city picker', (
    tester,
  ) async {
    final repo = TestDiscovery();
    await tester.pumpWidget(app(repo));
    await tester.pumpAndSettle();
    expect(find.text('Hi there'), findsOneWidget);
    expect(find.text('Find your field'), findsOneWidget);
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    expect(find.text('Test city'), findsWidgets);
    await tester.tap(find.text('Test city').first);
    await tester.pumpAndSettle();
    expect(find.text('Choose your city'), findsOneWidget);
    expect(find.text('Iraq'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signed-in customer selects avatar and header updates at once', (
    tester,
  ) async {
    final repo = TestDiscovery()..customerSignedIn = true;
    await tester.pumpWidget(app(repo));
    await pumpChangingScreens(tester);

    expect(find.byKey(const ValueKey('home-selected-avatar')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('home-profile-button')));
    await pumpChangingScreens(tester);
    await tester.tap(find.text('Profile picture'));
    await pumpChangingScreens(tester);

    expect(find.text('Choose an avatar'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('avatar-option-avatar_01')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('avatar-preview-image')), findsNothing);
    expect(find.byType(Scrollable), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('avatar-option-avatar_02')));
    await pumpChangingScreens(tester);
    expect(find.byKey(const ValueKey('avatar-preview-image')), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save avatar'));
    await pumpChangingScreens(tester);

    expect(repo.avatarId, 'avatar_02');
    expect(find.byKey(const ValueKey('home-selected-avatar')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-selected-avatar')),
      findsOneWidget,
    );
    expect(find.text('Profile picture'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved avatar reloads and Arabic picker is RTL in dark mode', (
    tester,
  ) async {
    final repo = TestDiscovery()
      ..customerSignedIn = true
      ..avatarId = 'avatar_03';
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: SahaTheme.light,
        darkTheme: SahaTheme.dark,
        themeMode: ThemeMode.dark,
        home: CustomerShell(
          repository: repo,
          language: 'ar',
          themeMode: ThemeMode.dark,
          onLanguageChanged: (_) {},
          onThemeChanged: (_) {},
        ),
      ),
    );
    await pumpChangingScreens(tester);
    expect(find.byKey(const ValueKey('home-selected-avatar')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-profile-button')));
    await pumpChangingScreens(tester);
    await tester.tap(find.text('الصورة الشخصية'));
    await pumpChangingScreens(tester);

    expect(find.text('اختر صورة رمزية'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(AvatarSelectionScreen))),
      TextDirection.rtl,
    );
    expect(
      find.byKey(const ValueKey('avatar-option-avatar_03')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest keeps the default icon and cannot open avatar picker', (
    tester,
  ) async {
    final repo = TestDiscovery();
    await tester.pumpWidget(app(repo));
    await pumpChangingScreens(tester);
    expect(find.byKey(const ValueKey('home-selected-avatar')), findsNothing);
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-profile-button')));
    await pumpChangingScreens(tester);
    expect(find.text('Profile picture'), findsNothing);
    expect(find.text('Welcome, guest'), findsOneWidget);
  });

  testWidgets('guest profile avatar opens its bottom sheet', (tester) async {
    final repo = TestDiscovery();
    await tester.pumpWidget(app(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Profile').first);
    await tester.pumpAndSettle();
    expect(find.text('Welcome, guest'), findsOneWidget);
    expect(
      find.text('Sign in to keep your bookings and updates together.'),
      findsOneWidget,
    );
  });

  testWidgets('profile sheet language and appearance controls update live', (
    tester,
  ) async {
    final repo = TestDiscovery();
    await tester.pumpWidget(app(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Profile').first);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'ع'));
    await tester.pumpAndSettle();
    expect(find.text('أهلاً بك كضيف'), findsOneWidget);
    expect(find.text('تسجيل الدخول بالبريد الإلكتروني'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.dark_mode_rounded));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Material &&
            widget.borderRadius ==
                const BorderRadius.vertical(top: Radius.circular(28)) &&
            widget.color == SahaTheme.dark.colorScheme.surface,
      ),
      findsOneWidget,
    );

    await tester.tap(find.byIcon(Icons.light_mode_rounded));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Material &&
            widget.borderRadius ==
                const BorderRadius.vertical(top: Radius.circular(28)) &&
            widget.color == SahaTheme.light.colorScheme.surface,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
