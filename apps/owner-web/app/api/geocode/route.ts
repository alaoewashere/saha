import { NextRequest, NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../lib/supabase/server';

type PhotonFeature = {
  geometry?: { coordinates?: unknown };
  properties?: {
    osm_id?: string | number;
    osm_type?: string;
    name?: string;
    street?: string;
    housenumber?: string;
    city?: string;
    district?: string;
    state?: string;
    country?: string;
    postcode?: string;
  };
};

export async function GET(request: NextRequest) {
  const supabase = await createSupabaseServerClient();
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user || user.is_anonymous) {
    return NextResponse.json({ error: 'sign_in_required' }, { status: 401 });
  }

  const query = request.nextUrl.searchParams.get('q')?.trim() ?? '';
  const language = request.nextUrl.searchParams.get('lang') ?? 'en';
  if (query.length < 3 || query.length > 180 || !['en', 'tr', 'ar'].includes(language)) {
    return NextResponse.json({ error: 'invalid_search' }, { status: 400 });
  }

  const endpoint = process.env.SAHA_GEOCODER_URL ?? 'https://photon.komoot.io/api/';
  const url = new URL(endpoint);
  url.searchParams.set('q', query);
  url.searchParams.set('lang', language);
  url.searchParams.set('limit', '5');

  try {
    const response = await fetch(url, {
      headers: { accept: 'application/json', 'user-agent': 'SAHA Owner Onboarding' },
      next: { revalidate: 3600 },
      signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) throw new Error(`geocoder_${response.status}`);

    const payload = await response.json() as { features?: PhotonFeature[] };
    const results = (Array.isArray(payload.features) ? payload.features : []).flatMap((feature, index) => {
      const coordinates = feature.geometry?.coordinates;
      const [lng, lat] = Array.isArray(coordinates) ? coordinates : [];
      if (typeof lat !== 'number' || typeof lng !== 'number' || !Number.isFinite(lat) || !Number.isFinite(lng)
        || lat < -90 || lat > 90 || lng < -180 || lng > 180) return [];

      const place = feature.properties ?? {};
      const streetAddress = [place.housenumber, place.street].filter(Boolean).join(' ');
      const label = [place.name, streetAddress, place.district, place.city, place.state, place.country, place.postcode]
        .filter((part, partIndex, values) => Boolean(part) && values.indexOf(part) === partIndex)
        .join(', ');
      if (!label) return [];

      return [{
        id: `${place.osm_type ?? 'place'}-${place.osm_id ?? `${lat}-${lng}-${index}`}`,
        label,
        lat,
        lng,
      }];
    });

    return NextResponse.json({ results }, { headers: { 'Cache-Control': 'private, no-store' } });
  } catch {
    return NextResponse.json({ error: 'geocoder_unavailable' }, { status: 502 });
  }
}
