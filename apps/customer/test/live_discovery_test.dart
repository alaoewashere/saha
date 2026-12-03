// Explicit opt-in: harmless anonymous reads of the approved SAHA API.
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:saha_customer/discovery/repository.dart';

void main() {
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  test(
    'Approved-project anonymous field/city/availability/readiness contract',
    () async {
      expect(url, 'https://bifarfiannbergjsgkzz.supabase.co');
      expect(key.startsWith('sb_publishable_'), isTrue);
      final client = SupabaseClient(url, key);
      final repo = SupabaseDiscoveryRepository(client);
      try {
        for (final market in ['IQ', 'TR']) {
          final cities = await repo.cities(market);
          final fields = await repo.fields(market);
          for (final field in fields) {
            expect(field.market, market);
            expect(cities.any((c) => c.id == field.cityId), isTrue);
            final local = field.local(DateTime.now());
            await repo.slots(
              field.id,
              DateTime(local.year, local.month, local.day),
            );
          }
        }
        final readiness = await client.rpc(
          'customer_booking_readiness',
          params: {'p_venue': '00000000-0000-4000-8000-000000000000'},
        );
        expect((readiness as List).single['checkout_enabled'], false);
        expect((readiness).single['phone_verified'], false);
        await expectLater(
          client.from('bookings').select('id'),
          throwsA(isA<PostgrestException>()),
        );
      } finally {
        await client.dispose();
      }
    },
    skip: url.isEmpty,
  );
}
