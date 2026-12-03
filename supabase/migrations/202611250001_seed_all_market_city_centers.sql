BEGIN;

-- Show the complete city catalog to customers so cities staged by Super Admin
-- can be labeled "Coming soon". This exposes city names only; venue visibility
-- and city activation remain controlled by their existing policies/RPC.
DROP POLICY IF EXISTS cities_public_read ON public.cities;
DROP POLICY IF EXISTS cities_enabled_read ON public.cities;
CREATE POLICY cities_public_read
  ON public.cities FOR SELECT TO anon, authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.markets m
      WHERE m.id = cities.market_id AND m.is_enabled
    )
  );

-- Iraq: the 19 governorate centers. Turkey: all 81 provincial centers.
-- New rows start disabled; conflict updates intentionally preserve is_enabled
-- so current Super Admin availability decisions are not overwritten.
INSERT INTO public.cities(market_id, name_en, name_ar, name_tr, is_enabled)
VALUES
  ('IQ','Baghdad','بغداد','Bağdat',false),
  ('IQ','Basra','البصرة','Basra',false),
  ('IQ','Mosul','الموصل','Musul',false),
  ('IQ','Erbil','أربيل','Erbil',false),
  ('IQ','Sulaymaniyah','السليمانية','Süleymaniye',false),
  ('IQ','Duhok','دهوك','Duhok',false),
  ('IQ','Kirkuk','كركوك','Kerkük',false),
  ('IQ','Baqubah','بعقوبة','Bakuba',false),
  ('IQ','Kut','الكوت','Kut',false),
  ('IQ','Amarah','العمارة','Amara',false),
  ('IQ','Nasiriyah','الناصرية','Nasiriye',false),
  ('IQ','Samawah','السماوة','Semava',false),
  ('IQ','Diwaniyah','الديوانية','Divaniye',false),
  ('IQ','Hillah','الحلة','Hille',false),
  ('IQ','Karbala','كربلاء','Kerbela',false),
  ('IQ','Najaf','النجف','Necef',false),
  ('IQ','Ramadi','الرمادي','Ramadi',false),
  ('IQ','Tikrit','تكريت','Tikrit',false),
  ('IQ','Halabja','حلبجة','Halepçe',false),
  ('TR','Adana','أضنة','Adana',false),
  ('TR','Adiyaman','أديامان','Adıyaman',false),
  ('TR','Afyonkarahisar','أفيون قره حصار','Afyonkarahisar',false),
  ('TR','Agri','أغري','Ağrı',false),
  ('TR','Amasya','أماصيا','Amasya',false),
  ('TR','Ankara','أنقرة','Ankara',false),
  ('TR','Antalya','أنطاليا','Antalya',false),
  ('TR','Artvin','أرتفين','Artvin',false),
  ('TR','Aydin','أيدين','Aydın',false),
  ('TR','Balikesir','باليكسير','Balıkesir',false),
  ('TR','Bilecik','بيلاجيك','Bilecik',false),
  ('TR','Bingol','بينغول','Bingöl',false),
  ('TR','Bitlis','بدليس','Bitlis',false),
  ('TR','Bolu','بولو','Bolu',false),
  ('TR','Burdur','بوردور','Burdur',false),
  ('TR','Bursa','بورصة','Bursa',false),
  ('TR','Canakkale','جناق قلعة','Çanakkale',false),
  ('TR','Cankiri','جانقري','Çankırı',false),
  ('TR','Corum','جوروم','Çorum',false),
  ('TR','Denizli','دنيزلي','Denizli',false),
  ('TR','Diyarbakir','ديار بكر','Diyarbakır',false),
  ('TR','Edirne','أدرنة','Edirne',false),
  ('TR','Elazig','إلازيغ','Elazığ',false),
  ('TR','Erzincan','أرضرومجان','Erzincan',false),
  ('TR','Erzurum','أرضروم','Erzurum',false),
  ('TR','Eskisehir','إسكي شهير','Eskişehir',false),
  ('TR','Gaziantep','غازي عنتاب','Gaziantep',false),
  ('TR','Giresun','غيرسون','Giresun',false),
  ('TR','Gumushane','غوموش خانة','Gümüşhane',false),
  ('TR','Hakkari','هكاري','Hakkari',false),
  ('TR','Hatay','هاتاي','Hatay',false),
  ('TR','Isparta','إسبرطة','Isparta',false),
  ('TR','Mersin','مرسين','Mersin',false),
  ('TR','Istanbul','إسطنبول','İstanbul',false),
  ('TR','Izmir','إزمير','İzmir',false),
  ('TR','Kars','قارص','Kars',false),
  ('TR','Kastamonu','قسطامونو','Kastamonu',false),
  ('TR','Kayseri','قيصري','Kayseri',false),
  ('TR','Kirklareli','قرقلر إيلي','Kırklareli',false),
  ('TR','Kirsehir','قرشهير','Kırşehir',false),
  ('TR','Kocaeli','قوجا إيلي','Kocaeli',false),
  ('TR','Konya','قونية','Konya',false),
  ('TR','Kutahya','كوتاهية','Kütahya',false),
  ('TR','Malatya','ملاطية','Malatya',false),
  ('TR','Manisa','مانيسا','Manisa',false),
  ('TR','Kahramanmaras','كهرمان مرعش','Kahramanmaraş',false),
  ('TR','Mardin','ماردين','Mardin',false),
  ('TR','Mugla','موغلا','Muğla',false),
  ('TR','Mus','موش','Muş',false),
  ('TR','Nevsehir','نوشهر','Nevşehir',false),
  ('TR','Nigde','نيغدة','Niğde',false),
  ('TR','Ordu','أوردو','Ordu',false),
  ('TR','Rize','ريزه','Rize',false),
  ('TR','Sakarya','سكاريا','Sakarya',false),
  ('TR','Samsun','سامسون','Samsun',false),
  ('TR','Siirt','سيرت','Siirt',false),
  ('TR','Sinop','سينوب','Sinop',false),
  ('TR','Sivas','سيواس','Sivas',false),
  ('TR','Tekirdag','تكيرداغ','Tekirdağ',false),
  ('TR','Tokat','توقات','Tokat',false),
  ('TR','Trabzon','طرابزون','Trabzon',false),
  ('TR','Tunceli','تونجلي','Tunceli',false),
  ('TR','Sanliurfa','شانلي أورفا','Şanlıurfa',false),
  ('TR','Usak','أوشاك','Uşak',false),
  ('TR','Van','وان','Van',false),
  ('TR','Yozgat','يوزغات','Yozgat',false),
  ('TR','Zonguldak','زونغولداك','Zonguldak',false),
  ('TR','Aksaray','أكسراي','Aksaray',false),
  ('TR','Bayburt','بايبورت','Bayburt',false),
  ('TR','Karaman','قرمان','Karaman',false),
  ('TR','Kirikkale','قرق قلعة','Kırıkkale',false),
  ('TR','Batman','باتمان','Batman',false),
  ('TR','Sirnak','شرناق','Şırnak',false),
  ('TR','Bartin','بارتين','Bartın',false),
  ('TR','Ardahan','أرداهان','Ardahan',false),
  ('TR','Igdir','إغدير','Iğdır',false),
  ('TR','Yalova','يالوفا','Yalova',false),
  ('TR','Karabuk','قره بوك','Karabük',false),
  ('TR','Kilis','كيليس','Kilis',false),
  ('TR','Osmaniye','عثمانية','Osmaniye',false),
  ('TR','Duzce','دوزجه','Düzce',false)
ON CONFLICT (market_id, name_en) DO UPDATE
SET name_ar = EXCLUDED.name_ar,
    name_tr = EXCLUDED.name_tr;

COMMIT;
