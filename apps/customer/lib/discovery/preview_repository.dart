import 'dart:async';

import 'repository.dart';

/// Local visual fixture, selected only with --dart-define=SAHA_PREVIEW_SAMPLE=true.
/// It is never used when the app is connected to the customer's Supabase project.
class PreviewDiscoveryRepository implements DiscoveryRepository {
  PreviewDiscoveryRepository({
    this.previewState = const String.fromEnvironment('SAHA_PREVIEW_STATE'),
  });

  final String previewState;
  static const _market = Market(
    id: 'IQ',
    nameEn: 'Iraq',
    nameAr: 'العراق',
    nameTr: 'Irak',
    currency: 'IQD',
    timezone: 'Asia/Baghdad',
  );
  static const _city = City(
    'preview-baghdad',
    'Baghdad',
    nameAr: 'بغداد',
    nameTr: 'Bağdat',
  );
  static const _eveningPhoto = 'assets/venue-preview/night-stadium.jpg';
  static const _brightPhoto = 'assets/venue-preview/bright-stadium.jpg';

  static const _field = Field(
    id: 'preview-arena-99',
    name: 'Arena 99',
    market: 'IQ',
    cityId: 'preview-baghdad',
    price: 25000,
    description: 'Floodlit turf pitch near Imam Ali Street.',
    address: 'Imam Ali Street, Baghdad, Baghdad Governorate, Iraq',
    latitude: 33.313225,
    longitude: 44.344520,
    photo: _brightPhoto,
    photos: [_brightPhoto, _eveningPhoto, _brightPhoto],
    features: [
      '7v7',
      'artificial_turf',
      'scoreboard',
      'spectator_seating',
      'toilets',
    ],
  );
  static const _fieldTwo = Field(
    id: 'preview-baghdad-stadium',
    name: 'Baghdad Stadium',
    market: 'IQ',
    cityId: 'preview-baghdad',
    price: 30000,
    description: 'A neighborhood pitch with evening lights.',
    address: 'Baghdad, Iraq',
    photo: _eveningPhoto,
    features: ['5v5', 'natural_grass', 'scoreboard'],
  );
  static const _fieldThree = Field(
    id: 'preview-karrada-field',
    name: 'Karrada Field',
    market: 'IQ',
    cityId: 'preview-baghdad',
    price: 20000,
    address: 'Karrada, Baghdad, Iraq',
    photo: _brightPhoto,
    features: ['5v5', 'turf', 'lights'],
  );
  static const _fieldFour = Field(
    id: 'preview-al-mansour-arena',
    name: 'Al Mansour Arena',
    market: 'IQ',
    cityId: 'preview-baghdad',
    price: 27500,
    address: 'Al Mansour, Baghdad, Iraq',
    photo: _eveningPhoto,
    photos: [_eveningPhoto, _brightPhoto, _eveningPhoto],
    features: ['7v7', 'natural_grass', 'lights'],
  );

  @override
  bool get signedIn => false;
  @override
  Future<List<Market>> markets() async => [_market];
  @override
  Future<List<City>> cities(String market) async => [_city];
  @override
  Future<List<Field>> fields(String market) async {
    if (previewState == 'loading') return Completer<List<Field>>().future;
    if (previewState == 'empty') return [];
    return [_field, _fieldTwo, _fieldThree, _fieldFour];
  }

  @override
  Future<List<Slot>> slots(String venue, DateTime day) async {
    final local = DateTime(day.year, day.month, day.day);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final offset = local.difference(today).inDays;
    if (offset == 1) return Completer<List<Slot>>().future;
    if (offset == 2) throw StateError('preview availability error');
    if (offset == 3) return [];
    return List<Slot>.generate(9, (index) {
      final localHour = 15 + index;
      final startUtc = DateTime.utc(
        local.year,
        local.month,
        local.day,
        localHour - 3,
      );
      final held = index == 0 || index == 2 || index == 5;
      return Slot(startUtc, !held);
    });
  }

  @override
  Future<List<Map<String, dynamic>>> bookings() async => [];

  @override
  Future<String?> customerAvatarId() async => null;

  @override
  Future<void> saveCustomerAvatarId(String avatarId) async {
    throw StateError('customer_auth_required');
  }
}
