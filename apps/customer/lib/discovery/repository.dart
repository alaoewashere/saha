import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'customer_avatars.dart';

const _mediaScanApiUrl = String.fromEnvironment('SAHA_MEDIA_SCAN_API_URL');

class City {
  const City(
    this.id,
    this.name, {
    this.nameAr,
    this.nameTr,
    this.isEnabled = true,
  });
  final String id;
  final String name;
  final String? nameAr;
  final String? nameTr;
  final bool isEnabled;

  String localized(String languageCode) => switch (languageCode) {
    'ar' => nameAr ?? name,
    'tr' => nameTr ?? name,
    _ => name,
  };
}

class Market {
  const Market({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.nameTr,
    required this.currency,
    required this.timezone,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String nameTr;
  final String currency;
  final String timezone;

  String localized(String languageCode) => switch (languageCode) {
    'ar' => nameAr,
    'tr' => nameTr,
    _ => nameEn,
  };
}

class Field {
  const Field({
    required this.id,
    required this.name,
    required this.market,
    required this.cityId,
    this.price,
    this.description,
    this.address,
    this.latitude,
    this.longitude,
    this.photo,
    this.photos = const [],
    this.features = const [],
  });
  final String id, name, market, cityId;
  final int? price;
  final double? latitude, longitude;
  final String? description, address, photo;
  final List<String> photos, features;
  List<String> get photoGallery => photos.isNotEmpty
      ? photos
      : photo == null || photo!.isEmpty
      ? const []
      : [photo!];
  String get currency => market == 'IQ' ? 'IQD' : 'TRY';
  String get timezone => market == 'IQ' ? 'Asia/Baghdad' : 'Europe/Istanbul';
  // Both supported markets currently use UTC+03. All reservations retain UTC.
  DateTime local(DateTime utc) => utc.toUtc().add(const Duration(hours: 3));
}

class Slot {
  const Slot(this.start, this.available);
  final DateTime start;
  final bool available;
}

abstract class DiscoveryRepository {
  Future<List<Market>> markets();
  Future<List<City>> cities(String market);
  Future<List<Field>> fields(String market);
  Future<List<Slot>> slots(String venue, DateTime day);
  Future<List<Map<String, dynamic>>> bookings();
  Future<String?> customerAvatarId();
  Future<void> saveCustomerAvatarId(String avatarId);
  bool get signedIn;
}

class SupabaseDiscoveryRepository implements DiscoveryRepository {
  SupabaseDiscoveryRepository(this.client);
  final SupabaseClient client;

  /// Use the verified public object URL directly. The Storage transform route
  /// is not enabled consistently on every Development deployment.
  String thumbnailUrl(String publicUrl) => publicUrl;

  /// Gallery photos use the same public source as discovery cards.
  String detailPhotoUrl(String publicUrl) => publicUrl;

  @override
  bool get signedIn => client.auth.currentSession != null;
  @override
  Future<List<Market>> markets() async {
    final rows = await client
        .from('markets')
        .select('id,name_en,name_ar,name_tr,currency_code,timezone_name')
        .eq('is_enabled', true)
        .order('id');
    return rows
        .map(
          (r) => Market(
            id: r['id'] as String,
            nameEn: r['name_en'] as String,
            nameAr: r['name_ar'] as String,
            nameTr: r['name_tr'] as String,
            currency: r['currency_code'] as String,
            timezone: r['timezone_name'] as String,
          ),
        )
        .toList();
  }

  @override
  Future<List<City>> cities(String market) async {
    final rows = await client
        .from('cities')
        .select('id,name_en,name_ar,name_tr,is_enabled')
        .eq('market_id', market)
        .order('name_en');
    return rows
        .map(
          (r) => City(
            r['id'] as String,
            r['name_en'] as String,
            nameAr: r['name_ar'] as String,
            nameTr: r['name_tr'] as String,
            isEnabled: r['is_enabled'] as bool? ?? true,
          ),
        )
        .toList();
  }

  @override
  Future<List<Field>> fields(String market) async {
    final rows = <Map<String, dynamic>>[];
    for (var offset = 0; ; offset += 1000) {
      final page = await client
          .from('venues')
          .select(
            'id,display_name,market_id,city_id,hourly_price_minor,latitude,longitude',
          )
          .eq('market_id', market)
          .eq('publication_status', 'published')
          .order('display_name')
          .range(offset, offset + 999);
      rows.addAll(page);
      if (page.length < 1000) break;
    }
    if (rows.isEmpty) return [];

    final details = <Map<String, dynamic>>[];
    final ids = rows.map((row) => row['id'] as String).toList();
    try {
      for (var offset = 0; offset < ids.length; offset += 100) {
        details.addAll(
          await client
              .from('venue_public_details')
              .select(
                'venue_id,description,public_address,cover_photo_url,features',
              )
              .inFilter('venue_id', ids.skip(offset).take(100).toList()),
        );
      }
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST205') rethrow;
      // Descriptive metadata is optional; keep published fields discoverable.
    }
    final byId = {for (final row in details) row['venue_id']: row};
    final publicPhotos = <Map<String, dynamic>>[];
    try {
      for (var offset = 0; offset < ids.length; offset += 100) {
        publicPhotos.addAll(
          await client
              .from('venue_public_media')
              .select('venue_id,public_url,position')
              .inFilter('venue_id', ids.skip(offset).take(100).toList())
              .order('position'),
        );
      }
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST205') rethrow;
      // Older Development schemas may not yet have public media metadata.
    }
    final photosById = <String, List<String>>{};
    for (final row in publicPhotos) {
      final venueId = row['venue_id'] as String;
      final url = row['public_url'] as String;
      (photosById[venueId] ??= <String>[]).add(url);
    }
    return rows.map((r) {
      final d = byId[r['id']];
      final gallery = photosById[r['id'] as String] ?? const <String>[];
      final cover =
          d?['cover_photo_url'] as String? ??
          (gallery.isEmpty ? null : gallery.first);
      return Field(
        id: r['id'] as String,
        name: r['display_name'] as String,
        market: r['market_id'] as String,
        cityId: r['city_id'] as String,
        price: (r['hourly_price_minor'] as num?)?.toInt(),
        latitude: (r['latitude'] as num?)?.toDouble(),
        longitude: (r['longitude'] as num?)?.toDouble(),
        description: d?['description'] as String?,
        address: d?['public_address'] as String?,
        photo: cover,
        photos: gallery,
        features: List<String>.from(d?['features'] ?? []),
      );
    }).toList();
  }

  @override
  Future<List<Slot>> slots(String venue, DateTime day) async {
    final value =
        '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    final rows = await client.rpc(
      'browse_venue_slots',
      params: {'p_venue': venue, 'p_day': value},
    );
    return (rows as List)
        .map(
          (r) => Slot(
            DateTime.parse(r['slot_start'] as String).toUtc(),
            r['available'] == true,
          ),
        )
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> bookings() async {
    if (!signedIn) return [];
    // Customer row access is enforced by RLS; the session heartbeat is for
    // staff roles and returns false for ordinary customer accounts.
    final rows = <Map<String, dynamic>>[];
    for (var offset = 0; ; offset += 1000) {
      final page = await client
          .from('bookings')
          .select(
            'id,venue_id,market_id,status,slot_start,slot_end,currency_code,price_minor,payment_option,amount_due_minor,hold_expires_at',
          )
          .eq('customer_id', client.auth.currentUser!.id)
          .order('slot_start', ascending: false)
          .order('id')
          .range(offset, offset + 999);
      rows.addAll(page);
      if (page.length < 1000) break;
    }
    final dismissedRows = await client
        .from('customer_booking_dismissals')
        .select('booking_id')
        .eq('customer_id', client.auth.currentUser!.id);
    final dismissedIds = dismissedRows
        .map((row) => row['booking_id'] as String)
        .toSet();
    final visibleRows = rows
        .where((row) => !dismissedIds.contains(row['id'] as String))
        .toList();
    if (visibleRows.isEmpty) return [];

    final bookingIds = visibleRows.map((row) => row['id'] as String).toList();
    final venueIds = visibleRows
        .map((row) => row['venue_id'] as String)
        .toSet()
        .toList();

    final venueRows = <Map<String, dynamic>>[];
    for (var offset = 0; offset < venueIds.length; offset += 100) {
      venueRows.addAll(
        await client
            .from('venues')
            .select(
              'id,display_name,market_id,city_id,hourly_price_minor,latitude,longitude',
            )
            .eq('publication_status', 'published')
            .inFilter('id', venueIds.skip(offset).take(100).toList()),
      );
    }

    final venueDetails = <Map<String, dynamic>>[];
    try {
      for (var offset = 0; offset < venueIds.length; offset += 100) {
        venueDetails.addAll(
          await client
              .from('venue_public_details')
              .select(
                'venue_id,description,public_address,cover_photo_url,features',
              )
              .inFilter('venue_id', venueIds.skip(offset).take(100).toList()),
        );
      }
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST205') rethrow;
    }
    final detailsByVenue = {
      for (final row in venueDetails) row['venue_id'] as String: row,
    };

    final mediaRows = <Map<String, dynamic>>[];
    try {
      for (var offset = 0; offset < venueIds.length; offset += 100) {
        mediaRows.addAll(
          await client
              .from('venue_public_media')
              .select('venue_id,public_url,position')
              .inFilter('venue_id', venueIds.skip(offset).take(100).toList())
              .order('position'),
        );
      }
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST205') rethrow;
    }
    final mediaByVenue = <String, List<String>>{};
    for (final row in mediaRows) {
      (mediaByVenue[row['venue_id'] as String] ??= <String>[]).add(
        row['public_url'] as String,
      );
    }
    final fieldsById = <String, Field>{};
    for (final row in venueRows) {
      final venueId = row['id'] as String;
      final details = detailsByVenue[venueId];
      final gallery = mediaByVenue[venueId] ?? const <String>[];
      fieldsById[venueId] = Field(
        id: venueId,
        name: row['display_name'] as String,
        market: row['market_id'] as String,
        cityId: row['city_id'] as String,
        price: (row['hourly_price_minor'] as num?)?.toInt(),
        latitude: (row['latitude'] as num?)?.toDouble(),
        longitude: (row['longitude'] as num?)?.toDouble(),
        description: details?['description'] as String?,
        address: details?['public_address'] as String?,
        photo:
            details?['cover_photo_url'] as String? ??
            (gallery.isEmpty ? null : gallery.first),
        photos: gallery,
        features: List<String>.from(details?['features'] ?? const []),
      );
    }

    final payments = <Map<String, dynamic>>[];
    for (var offset = 0; offset < bookingIds.length; offset += 100) {
      payments.addAll(
        await client
            .from('booking_payments')
            .select(
              'booking_id,payment_option,price_minor,chosen_amount_minor,amount_to_send_minor,remaining_amount_minor,verified_amount_minor',
            )
            .inFilter('booking_id', bookingIds.skip(offset).take(100).toList()),
      );
    }
    final paymentsByBooking = {
      for (final row in payments) row['booking_id'] as String: row,
    };

    final receiptRows = <Map<String, dynamic>>[];
    for (var offset = 0; offset < bookingIds.length; offset += 100) {
      receiptRows.addAll(
        await client
            .from('booking_receipts')
            .select(
              'booking_id,attempt_number,review_status,reason,retry_deadline',
            )
            .inFilter('booking_id', bookingIds.skip(offset).take(100).toList())
            .order('attempt_number', ascending: false),
      );
    }
    final receiptsByBooking = <String, Map<String, dynamic>>{};
    for (final row in receiptRows) {
      receiptsByBooking.putIfAbsent(row['booking_id'] as String, () => row);
    }

    final marketRows = await client
        .from('markets')
        .select('id,timezone_name')
        .inFilter(
          'id',
          visibleRows.map((row) => row['market_id'] as String).toSet().toList(),
        );
    final timezoneByMarket = {
      for (final row in marketRows)
        row['id'] as String: row['timezone_name'] as String,
    };

    final missingVenueRows = visibleRows
        .where((row) => !fieldsById.containsKey(row['venue_id'] as String))
        .toList();
    final privateStates = await Future.wait(
      missingVenueRows.map((row) async {
        try {
          return await bookingState(row['id'] as String);
        } catch (_) {
          return null;
        }
      }),
    );
    final stateByBooking = <String, Map<String, dynamic>>{};
    for (var index = 0; index < missingVenueRows.length; index++) {
      final state = privateStates[index];
      if (state != null) {
        stateByBooking[missingVenueRows[index]['id'] as String] = state;
      }
    }

    return visibleRows.map((row) {
      final bookingId = row['id'] as String;
      final field = fieldsById[row['venue_id'] as String];
      final state = stateByBooking[bookingId];
      final payment = paymentsByBooking[bookingId];
      final receipt = receiptsByBooking[bookingId];
      return <String, dynamic>{
        ...row,
        'field': field,
        'venue_name': field?.name ?? state?['venue_name'],
        'market_timezone':
            timezoneByMarket[row['market_id']] ??
            (row['market_id'] == 'IQ' ? 'Asia/Baghdad' : 'Europe/Istanbul'),
        'payment_option': payment?['payment_option'] ?? row['payment_option'],
        'amount_to_send_minor':
            payment?['amount_to_send_minor'] ?? row['amount_due_minor'],
        'verified_amount_minor': payment?['verified_amount_minor'],
        'receipt_status': receipt?['review_status'],
        'receipt_reason': receipt?['reason'],
        'retry_deadline':
            receipt?['retry_deadline'] ?? state?['retry_deadline'],
        'hold_expires_at': row['hold_expires_at'] ?? state?['hold_expires_at'],
      };
    }).toList();
  }

  Future<void> hideBooking(String bookingId) async {
    await client.rpc(
      'customer_hide_booking',
      params: {'p_booking_id': bookingId},
    );
  }

  Future<Map<String, dynamic>?> customerBookingReadiness(String venueId) async {
    final data = await client.rpc(
      'customer_booking_readiness',
      params: {'p_venue': venueId},
    );
    return _firstRow(data);
  }

  Future<Map<String, dynamic>> createBookingHold({
    required String venueId,
    required DateTime slotStart,
    required String paymentOption,
  }) async {
    final data = await client.rpc(
      'create_booking_hold',
      params: {
        'p_venue_id': venueId,
        'p_slot_start': slotStart.toUtc().toIso8601String(),
        'p_payment_option': paymentOption,
      },
    );
    final row = _firstRow(data);
    if (row == null) throw StateError('booking_hold_not_created');
    return row;
  }

  Future<void> setBookingPaymentOption({
    required String bookingId,
    required String paymentOption,
  }) async {
    await client.rpc(
      'customer_set_booking_payment_option',
      params: {'p_booking_id': bookingId, 'p_payment_option': paymentOption},
    );
  }

  Future<Map<String, dynamic>?> bookingPaymentDetails(String bookingId) async {
    final data = await client.rpc(
      'get_payment_details',
      params: {'p_booking_id': bookingId},
    );
    return _firstRow(data);
  }

  Future<Map<String, dynamic>?> bookingState(String bookingId) async {
    final data = await client.rpc(
      'get_booking_state',
      params: {'p_booking_id': bookingId},
    );
    return _firstRow(data);
  }

  Future<Map<String, dynamic>?> bookingPayment(String bookingId) async {
    return await client
        .from('booking_payments')
        .select(
          'payment_option,price_minor,chosen_amount_minor,amount_to_send_minor,remaining_amount_minor,verified_amount_minor',
        )
        .eq('booking_id', bookingId)
        .maybeSingle();
  }

  Future<Map<String, dynamic>?> latestBookingReceipt(String bookingId) async {
    return await client
        .from('booking_receipts')
        .select(
          'storage_path,attempt_number,review_status,reason,retry_deadline',
        )
        .eq('booking_id', bookingId)
        .order('attempt_number', ascending: false)
        .limit(1)
        .maybeSingle();
  }

  Future<void> uploadBookingReceipt({
    required String path,
    required Uint8List bytes,
    required String contentType,
    required void Function(double progress) onProgress,
  }) async {
    final session = client.auth.currentSession;
    if (session == null) throw StateError('authentication_required');
    final storage = client.storage.from('booking-receipts');
    final encodedPath = Uri(pathSegments: path.split('/')).path;
    final baseUrl = storage.url.replaceFirst(RegExp(r'/$'), '');
    final request =
        http.StreamedRequest(
            'POST',
            Uri.parse('$baseUrl/object/booking-receipts/$encodedPath'),
          )
          ..contentLength = bytes.length
          ..headers.addAll(storage.headers)
          ..headers['Authorization'] = 'Bearer ${session.accessToken}'
          ..headers['Content-Type'] = contentType
          ..headers['cache-control'] = '3600'
          ..headers['x-upsert'] = 'false';

    final httpClient = http.Client();
    try {
      final responseFuture = httpClient
          .send(request)
          .timeout(const Duration(minutes: 2));
      const chunkSize = 64 * 1024;
      var sent = 0;
      while (sent < bytes.length) {
        final end = (sent + chunkSize < bytes.length)
            ? sent + chunkSize
            : bytes.length;
        request.sink.add(bytes.sublist(sent, end));
        sent = end;
        onProgress(sent / bytes.length);
        await Future<void>.delayed(Duration.zero);
      }
      await request.sink.close();
      final response = await responseFuture;
      await response.stream.drain<void>();
      // A retry can encounter the exact object after a successful upload whose
      // response was lost. Re-scan that unique, retained path before submit.
      if (response.statusCode == 409) return;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('receipt_upload_failed');
      }
    } catch (_) {
      unawaited(request.sink.close());
      rethrow;
    } finally {
      httpClient.close();
    }
  }

  Future<void> submitBookingReceipt({
    required String bookingId,
    required String storagePath,
  }) async {
    await client.rpc(
      'submit_receipt',
      params: {'p_booking_id': bookingId, 'p_storage_path': storagePath},
    );
  }

  Future<void> scanBookingReceipt({
    required String bookingId,
    required String storagePath,
  }) async {
    final session = client.auth.currentSession;
    final uri = Uri.tryParse(_mediaScanApiUrl);
    if (session == null || uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw StateError('receipt_scan_unavailable');
    }
    final result = await http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer ${session.accessToken}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'bookingId': bookingId,
            'storagePath': storagePath,
          }),
        )
        .timeout(const Duration(seconds: 70));
    if (result.statusCode == 200) return;
    if (result.statusCode == 422) {
      throw StateError('receipt_scan_blocked');
    }
    throw StateError('receipt_scan_unavailable');
  }

  Future<String> bookingReceiptSignedUrl(String path) async {
    return await client.storage
        .from('booking-receipts')
        .createSignedUrl(path, 300);
  }

  Future<int> depositAmount(String bookingId) async {
    final payment = await bookingPayment(bookingId);
    return (payment?['amount_to_send_minor'] as num?)?.toInt() ?? 0;
  }

  Map<String, dynamic>? _firstRow(dynamic data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List && data.isNotEmpty && data.first is Map) {
      return Map<String, dynamic>.from(data.first as Map);
    }
    return null;
  }

  Future<String?> customerDisplayName() async {
    final user = client.auth.currentUser;
    if (user == null) return null;
    final row = await client
        .from('profiles')
        .select('display_name')
        .eq('user_id', user.id)
        .maybeSingle();
    final value = row?['display_name'];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  Future<void> _saveCustomerProfileValues(
    String userId,
    Map<String, dynamic> values,
  ) async {
    final existing = await client
        .from('profiles')
        .select('user_id')
        .eq('user_id', userId)
        .maybeSingle();
    if (existing != null) {
      try {
        await client
            .from('profiles')
            .update(values)
            .eq('user_id', userId)
            .select('user_id')
            .single();
        return;
      } on PostgrestException catch (error) {
        if (error.code != 'PGRST116') rethrow;
        // The row was removed after the lookup; create it below.
      }
    }

    try {
      await client
          .from('profiles')
          .insert({'user_id': userId, ...values})
          .select('user_id')
          .single();
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
      // Another profile write created the self row after the update lookup.
      await client
          .from('profiles')
          .update(values)
          .eq('user_id', userId)
          .select('user_id')
          .single();
    }
  }

  Future<void> saveCustomerDisplayName(String displayName) async {
    final normalizedName = displayName.trim();
    if (normalizedName.length < 2 || normalizedName.length > 80) {
      throw ArgumentError.value(displayName, 'displayName');
    }
    final user = client.auth.currentUser;
    if (user == null) throw StateError('customer_auth_required');
    await _saveCustomerProfileValues(user.id, {'display_name': normalizedName});
  }

  @override
  Future<String?> customerAvatarId() async {
    final user = client.auth.currentUser;
    if (user == null) return null;
    final row = await client
        .from('profiles')
        .select('avatar_id')
        .eq('user_id', user.id)
        .maybeSingle();
    final value = row?['avatar_id'];
    if (value == null) return null;
    if (value is! String || !CustomerAvatars.containsId(value)) {
      throw const FormatException('invalid_customer_avatar_id');
    }
    return value;
  }

  @override
  Future<void> saveCustomerAvatarId(String avatarId) async {
    if (!CustomerAvatars.containsId(avatarId)) {
      throw ArgumentError.value(avatarId, 'avatarId');
    }
    final user = client.auth.currentUser;
    if (user == null) throw StateError('customer_auth_required');
    await _saveCustomerProfileValues(user.id, {'avatar_id': avatarId});
  }
}
