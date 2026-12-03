-- Add commonly requested venue cities to the existing IQ and TR markets.
INSERT INTO public.cities(market_id,name_en,name_ar,name_tr) VALUES
  ('IQ','Basra','البصرة','Basra'),
  ('IQ','Erbil','أربيل','Erbil'),
  ('IQ','Mosul','الموصل','Musul'),
  ('TR','Ankara','أنقرة','Ankara'),
  ('TR','Izmir','إزمير','İzmir'),
  ('TR','Antalya','أنطاليا','Antalya')
ON CONFLICT (market_id,name_en) DO UPDATE SET
  name_ar=EXCLUDED.name_ar,
  name_tr=EXCLUDED.name_tr,
  is_enabled=true;
