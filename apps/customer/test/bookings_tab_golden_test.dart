import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:saha_customer/discovery/bookings_tab_widgets.dart';
import 'package:saha_customer/discovery/customer_shell.dart';
import 'package:saha_customer/discovery/repository.dart';
import 'package:saha_customer/l10n/app_localizations.dart';
import 'package:saha_customer/theme/saha_theme.dart';

class _BookingsFixtureRepository implements DiscoveryRepository {
  _BookingsFixtureRepository({
    this.rows = const [],
    this.loading = false,
    this.fail = false,
  });

  final List<Map<String, dynamic>> rows;
  final bool loading;
  final bool fail;
  static const _markets = [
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
  bool get signedIn => true;

  @override
  Future<List<Market>> markets() async => _markets;

  @override
  Future<List<City>> cities(String market) async => [
    City('$market-city', 'Baghdad', nameAr: 'بغداد', nameTr: 'Bağdat'),
  ];

  @override
  Future<List<Field>> fields(String market) async =>
      [_arena, _stars].where((field) => field.market == market).toList();

  @override
  Future<List<Slot>> slots(String venue, DateTime day) async => const [];

  @override
  Future<List<Map<String, dynamic>>> bookings() {
    if (loading) return Completer<List<Map<String, dynamic>>>().future;
    if (fail) return Future.error(StateError('fixture failure'));
    return Future.value(rows);
  }

  @override
  Future<String?> customerAvatarId() async => null;

  @override
  Future<void> saveCustomerAvatarId(String avatarId) async {}

  static const _arena = Field(
    id: 'fixture-arena-99',
    name: 'Arena 99',
    market: 'IQ',
    cityId: 'IQ-city',
    price: 25000,
  );
  static const _stars = Field(
    id: 'fixture-stars',
    name: 'Stars Field',
    market: 'IQ',
    cityId: 'IQ-city',
    price: 30000,
    photo: 'assets/venue-preview/bright-stadium.jpg',
  );

  static Map<String, dynamic> booking({
    required String id,
    required String venueId,
    required String status,
    required String start,
    required String end,
    required Field field,
    int amount = 12500,
    int? verifiedAmount,
    String paymentOption = 'deposit_50',
    String? holdExpires,
    String? retryDeadline,
  }) => {
    'id': id,
    'venue_id': venueId,
    'market_id': 'IQ',
    'market_timezone': 'Asia/Baghdad',
    'venue_name': field.name,
    'field': field,
    'status': status,
    'slot_start': start,
    'slot_end': end,
    'currency_code': 'IQD',
    'price_minor': field.price,
    'payment_option': paymentOption,
    'amount_due_minor': amount,
    'amount_to_send_minor': amount,
    'verified_amount_minor': verifiedAmount,
    'hold_expires_at': holdExpires,
    'retry_deadline': retryDeadline,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixedNow = DateTime.utc(2026, 11, 27, 12);

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
  });

  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .clearAccessibilityFeaturesTestValue();
  });

  setUpAll(_loadGoldenFonts);

  testWidgets(
    'Bookings tab visual states in English, Turkish, and Arabic, light and dark',
    (tester) async {
      const locales = ['en', 'tr', 'ar'];
      const modes = [ThemeMode.light, ThemeMode.dark];
      const devices = {
        'iphone_se': Size(375, 667),
        'iphone_15': Size(393, 852),
      };
      const cases = [
        'upcoming',
        'past_no_review_flow',
        'cancelled',
        'empty_upcoming',
        'empty_past',
        'empty_cancelled',
        'loading',
        'error',
        'waiting_for_receipt',
        'rejected_retry',
      ];

      for (final deviceEntry in devices.entries) {
        final pixelRatio = deviceEntry.key == 'iphone_se' ? 2.0 : 3.0;
        tester.view.devicePixelRatio = pixelRatio;
        tester.view.physicalSize = Size(
          deviceEntry.value.width * pixelRatio,
          deviceEntry.value.height * pixelRatio,
        );
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final locale in locales) {
          for (final mode in modes) {
            for (final testCase in cases) {
              final fixture = _fixture(testCase, fixedNow);
              await tester.pumpWidget(
                MaterialApp(
                  locale: Locale(locale),
                  supportedLocales: AppLocalizations.supportedLocales,
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  theme: SahaTheme.light,
                  darkTheme: SahaTheme.dark,
                  themeMode: mode,
                  home: CustomerShell(
                    key: ValueKey(
                      '${deviceEntry.key}-$locale-${mode.name}-$testCase',
                    ),
                    repository: fixture,
                    language: locale,
                    themeMode: mode,
                    initialTab: 2,
                    bookingNow: fixedNow,
                    onLanguageChanged: (_) {},
                    onThemeChanged: (_) {},
                  ),
                ),
              );
              await _pumpFrames(tester);

              final segment = switch (testCase) {
                'past_no_review_flow' || 'empty_past' => 1,
                'cancelled' || 'empty_cancelled' => 2,
                _ => 0,
              };
              if (segment != 0) {
                await tester.tap(
                  find.byKey(ValueKey('booking-segment-$segment')),
                );
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 150));
              }
              expect(
                tester
                    .widget<BookingSegmentControl>(
                      find.byType(BookingSegmentControl),
                    )
                    .selectedIndex,
                segment,
              );

              final themeName = mode == ThemeMode.light ? 'light' : 'dark';
              final goldenPath =
                  'goldens/bookings_tab/${deviceEntry.key}/$locale/$themeName/$testCase.png';
              await expectLater(
                find.byType(Scaffold),
                matchesGoldenFile(goldenPath),
              );
            }
          }
        }
      }
    },
  );
}

Future<void> _loadGoldenFonts() async {
  for (final entry in const {
    'Inter': 'test/assets/fonts/Inter-Variable.ttf',
    'Noto Sans Arabic': 'test/assets/fonts/NotoSansArabic-Variable.ttf',
  }.entries) {
    final bytes = File(entry.value).readAsBytesSync();
    await (FontLoader(
      entry.key,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
  final roboto = FontLoader('Roboto');
  for (final file in const [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
  ]) {
    final bytes = File('test/assets/fonts/$file').readAsBytesSync();
    roboto.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await roboto.load();
  final icons = File(
    'test/assets/fonts/MaterialIcons-Regular.otf',
  ).readAsBytesSync();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(Future.value(ByteData.sublistView(icons)))).load();
}

_BookingsFixtureRepository _fixture(String testCase, DateTime now) {
  final arena = _BookingsFixtureRepository._arena;
  final stars = _BookingsFixtureRepository._stars;
  final tomorrowStart = DateTime.utc(2026, 11, 28, 15).toIso8601String();
  final tomorrowEnd = DateTime.utc(2026, 11, 28, 16).toIso8601String();
  final saturdayStart = DateTime.utc(2026, 11, 29, 17).toIso8601String();
  final saturdayEnd = DateTime.utc(2026, 11, 29, 18).toIso8601String();
  final pastStart = DateTime.utc(2026, 11, 26, 15).toIso8601String();
  final pastEnd = DateTime.utc(2026, 11, 26, 16).toIso8601String();
  switch (testCase) {
    case 'upcoming':
      return _BookingsFixtureRepository(
        rows: [
          _BookingsFixtureRepository.booking(
            id: 'fixture-reviewing',
            venueId: arena.id,
            status: 'receipt_submitted',
            start: tomorrowStart,
            end: tomorrowEnd,
            field: arena,
            amount: 12500,
          ),
          _BookingsFixtureRepository.booking(
            id: 'fixture-confirmed',
            venueId: stars.id,
            status: 'confirmed',
            start: saturdayStart,
            end: saturdayEnd,
            field: stars,
            amount: 30000,
            verifiedAmount: 30000,
            paymentOption: 'full',
          ),
        ],
      );
    case 'past_no_review_flow':
      return _BookingsFixtureRepository(
        rows: [
          _BookingsFixtureRepository.booking(
            id: 'fixture-completed',
            venueId: arena.id,
            status: 'confirmed',
            start: pastStart,
            end: pastEnd,
            field: arena,
            amount: 12500,
            verifiedAmount: 12500,
          ),
        ],
      );
    case 'cancelled':
      return _BookingsFixtureRepository(
        rows: [
          _BookingsFixtureRepository.booking(
            id: 'fixture-cancelled',
            venueId: arena.id,
            status: 'cancelled',
            start: pastStart,
            end: pastEnd,
            field: arena,
          ),
          _BookingsFixtureRepository.booking(
            id: 'fixture-expired',
            venueId: stars.id,
            status: 'expired',
            start: tomorrowStart,
            end: tomorrowEnd,
            field: stars,
          ),
          _BookingsFixtureRepository.booking(
            id: 'fixture-rejected-final',
            venueId: arena.id,
            status: 'rejected',
            start: pastStart,
            end: pastEnd,
            field: arena,
            retryDeadline: now
                .subtract(const Duration(minutes: 5))
                .toIso8601String(),
          ),
        ],
      );
    case 'waiting_for_receipt':
      return _BookingsFixtureRepository(
        rows: [
          _BookingsFixtureRepository.booking(
            id: 'fixture-held',
            venueId: arena.id,
            status: 'held',
            start: tomorrowStart,
            end: tomorrowEnd,
            field: arena,
            holdExpires: now.add(const Duration(minutes: 17)).toIso8601String(),
          ),
        ],
      );
    case 'rejected_retry':
      return _BookingsFixtureRepository(
        rows: [
          _BookingsFixtureRepository.booking(
            id: 'fixture-rejected-retry',
            venueId: arena.id,
            status: 'rejected',
            start: tomorrowStart,
            end: tomorrowEnd,
            field: arena,
            retryDeadline: now
                .add(const Duration(minutes: 47))
                .toIso8601String(),
          ),
        ],
      );
    case 'loading':
      return _BookingsFixtureRepository(loading: true);
    case 'error':
      return _BookingsFixtureRepository(fail: true);
    default:
      return _BookingsFixtureRepository();
  }
}

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 8; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
