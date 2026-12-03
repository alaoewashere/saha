'use client';

import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import 'maplibre-gl/dist/maplibre-gl.css';
import { createSupabaseBrowserClient } from '../../../../lib/supabase/browser';
import { saveOwnerOnboardingDraft, submitOwnerOnboarding } from './actions';
import { venueFacilityGroups } from '@saha/localization';
import { isValidMarketIban } from '../../../../lib/venue-application.mjs';

type Locale = 'en' | 'tr' | 'ar';
type Step = 'name'|'market'|'phone'|'city'|'field-name'|'location'|'address'|'price-hours'|'photos-facilities'|'booking-payment-details'|'review';
type Draft = {
  ownerName: string; market: string; phone: string; city: string; fieldName: string;
  latitude: number|null; longitude: number|null; address: string; area: string; description: string;
  hourlyPrice: string; openingHours: { opens: string; closes: string };
  facilities: string[]; photoPaths: string[]; paymentAccountHolder: string; paymentBankName: string;
  paymentIban: string; submissionKey: string;
};
type Market = { id: string; name: string; currency: string };
type City = { id: string; marketId: string; name: string };
type Point = { lat: number; lng: number };

const steps: Step[] = ['name','market','phone','city','field-name','location','address','price-hours','photos-facilities','booking-payment-details','review'];
const legacyFacilityKeys: Record<string, string> = {
  parking: 'free_parking', changing: 'changing_rooms', seating: 'spectator_seating',
};
function normalizeFacilities(values: unknown): string[] {
  if (!Array.isArray(values)) return [];
  const allowed = new Set<string>(venueFacilityGroups.flatMap((group) => group.facilities.map((item) => item.key)));
  return [...new Set(values.map((value) => legacyFacilityKeys[String(value)] ?? String(value)).filter((value) => allowed.has(value)))];
}
const mapSearchCopy = {
  en: { label:'Search the map', placeholder:'Street, address, or landmark', submit:'Search', loading:'Searching…', error:'Location search is temporarily unavailable. Try again.', empty:'No places found. Try another address or landmark.', help:'Choose a result to move the pin, then drag it to the exact field entrance.' },
  tr: { label:'Haritada ara', placeholder:'Sokak, adres veya bilinen yer', submit:'Ara', loading:'Aranıyor…', error:'Konum araması şu anda kullanılamıyor. Tekrar deneyin.', empty:'Yer bulunamadı. Başka bir adres veya yer deneyin.', help:'Pini taşımak için bir sonuç seçin, ardından saha girişine sürükleyin.' },
  ar: { label:'ابحث على الخريطة', placeholder:'شارع أو عنوان أو معلم', submit:'بحث', loading:'جارٍ البحث…', error:'البحث عن الموقع غير متاح مؤقتًا. حاول مرة أخرى.', empty:'لم يتم العثور على أماكن. جرّب عنوانًا أو معلمًا آخر.', help:'اختر نتيجة لنقل الدبوس، ثم اسحبه إلى مدخل الملعب بدقة.' },
} as const;
const paymentCopy = {
  en: { title:'Booking payment details', intro:'Customers transfer booking payments directly to this account.', holder:'Account holder name', bank:'Bank name', iban:'IBAN', characters:'characters', ibanHint:'Type the full IBAN provided by your bank. Spaces are ignored. A SWIFT/BIC code is not required.', invalid:'Enter the complete valid IBAN for this market. Check it against the details from your bank.', added:'Payment details added' },
  tr: { title:'Rezervasyon ödeme bilgileri', intro:'Müşteriler rezervasyon ödemelerini doğrudan bu hesaba gönderir.', holder:'Hesap sahibi adı', bank:'Banka adı', iban:'IBAN', characters:'karakter', ibanHint:'Bankanızın verdiği tam IBAN’ı yazın. Boşluklar sayılmaz. SWIFT/BIC kodu gerekmez.', invalid:'Bu pazar için tam ve geçerli IBAN’ı girin. Bankanızın verdiği bilgilerle karşılaştırın.', added:'Ödeme bilgileri eklendi' },
  ar: { title:'بيانات الدفع للحجوزات', intro:'يحوّل العملاء مبالغ الحجز مباشرة إلى هذا الحساب.', holder:'اسم صاحب الحساب', bank:'اسم المصرف', iban:'رقم IBAN', characters:'حرفًا', ibanHint:'اكتب رقم IBAN الكامل الذي زودك به المصرف. لا تُحتسب المسافات. لا يلزم إدخال رمز SWIFT/BIC.', invalid:'أدخل رقم IBAN كاملًا وصالحًا لهذا السوق، وتحقق منه باستخدام بيانات المصرف.', added:'تمت إضافة بيانات الدفع' },
} as const;
type IbanMarket = 'IQ' | 'TR';
const ibanExamples: Record<IbanMarket, { value: string; kind: string }[]> = {
  IQ: [
    { value:'IQ', kind:'country' }, { value:'XX', kind:'check' }, { value:'ABCD', kind:'bank' },
    { value:'123', kind:'branch' }, { value:'123456789012', kind:'account' },
  ],
  TR: [
    { value:'TR', kind:'country' }, { value:'XX', kind:'check' }, { value:'00064', kind:'bank' },
    { value:'0', kind:'branch' }, { value:'1234567890123456', kind:'account' },
  ],
};
const ibanGuideCopy: Record<Locale, {
  trigger: string;
  intro: string;
  exampleOnly: string;
  title: Record<IbanMarket, string>;
  rows: Record<IbanMarket, string[]>;
}> = {
  en: {
    trigger:'How do I find my IBAN?',
    intro:'Look in your bank app under account details or on an official account statement. If you cannot find it, ask your bank.',
    exampleOnly:'Illustration only. Do not use these sample characters as payment details.',
    title:{ IQ:'Illustrative Iraqi IBAN', TR:'Illustrative Turkish IBAN' },
    rows:{
      IQ:['Iraq country code','2 check digits','4-letter bank identifier','3-digit branch identifier','12-digit account number'],
      TR:['Türkiye country code','2 check digits','5-digit bank identifier','1-digit reserved field','16-character account number'],
    },
  },
  tr: {
    trigger:'IBAN’ımı nasıl bulurum?',
    intro:'Bankanızın mobil uygulamasındaki hesap detaylarına veya resmi hesap ekstrenize bakın. Bulamazsanız bankanıza sorun.',
    exampleOnly:'Yalnızca açıklama amaçlıdır. Örnek karakterleri ödeme bilgisi olarak kullanmayın.',
    title:{ IQ:'Örnek Irak IBAN’ı', TR:'Örnek Türkiye IBAN’ı' },
    rows:{
      IQ:['Irak ülke kodu','2 kontrol rakamı','4 harfli banka tanımlayıcısı','3 rakamlı şube tanımlayıcısı','12 rakamlı hesap numarası'],
      TR:['Türkiye ülke kodu','2 kontrol rakamı','5 rakamlı banka tanımlayıcısı','1 rakamlı ayrılmış alan','16 karakterli hesap numarası'],
    },
  },
  ar: {
    trigger:'كيف أجد رقم IBAN؟',
    intro:'ابحث عنه في تفاصيل الحساب داخل تطبيق المصرف أو في كشف حساب رسمي. إذا لم تجده، تواصل مع مصرفك.',
    exampleOnly:'للتوضيح فقط. لا تستخدم هذه الأحرف والأرقام التجريبية كبيانات دفع.',
    title:{ IQ:'مثال توضيحي لرقم IBAN عراقي', TR:'مثال توضيحي لرقم IBAN تركي' },
    rows:{
      IQ:['رمز العراق','رقما تحقق','معرّف مصرف من 4 أحرف','معرّف فرع من 3 أرقام','رقم حساب من 12 رقمًا'],
      TR:['رمز تركيا','رقما تحقق','معرّف مصرف من 5 أرقام','حقل محجوز من رقم واحد','رقم حساب من 16 خانة'],
    },
  },
};
function IbanGuide({locale,market}:{locale:Locale;market:IbanMarket}) {
  const copy=ibanGuideCopy[locale];
  const parts=ibanExamples[market];
  return <details className="onb-iban-guide">
    <summary>{copy.trigger}</summary>
    <div className="onb-iban-guide-content">
      <p>{copy.intro}</p>
      <h3>{copy.title[market]}</h3>
      <div className="onb-iban-example" dir="ltr" aria-label={copy.title[market]}>
        {parts.map((part,index)=><span className={`onb-iban-part is-${part.kind}`} key={`${part.kind}-${index}`}>{part.value}</span>)}
      </div>
      <small>{copy.exampleOnly}</small>
      <ul className="onb-iban-breakdown">
        {parts.map((part,index)=><li key={`${part.kind}-row-${index}`}>
          <span className={`onb-iban-dot is-${part.kind}`} aria-hidden="true" />
          <b dir="ltr">{part.value}</b>
          <span>{copy.rows[market][index]}</span>
        </li>)}
      </ul>
    </div>
  </details>;
}
const labels = {
  en: { steps:['Your name','Market','Phone number','City','Field name','Location','Address details','Price and hours','Photos and facilities','Review and submit'], q:['First, what should we call you?','Where is your field?','What phone number can we reach you on?','Which city is your field in?','What is your field called?','Pin your field on the map','Add the address details','Set your price and opening hours','Show players what you offer','Ready to submit?'], h:['Enter the venue owner’s name.','Choose the market where this football field operates.','The country code follows your selected market.','Choose the city where this field is located.','One listing represents one football field.','Choose the exact entrance location for your field.','The address is required; area and description are optional.','Set the hourly price and the hours players can book.','Photos are optional but three or more help players choose. Select the facilities available at this field.','Check the details before sending your application for review.'], name:'Full name', market:'Choose Iraq or Türkiye', phone:'Phone number', city:'Choose a city', field:'Field name', address:'Street address', area:'Area or neighborhood (optional)', description:'Description (optional)', price:'Hourly price', opens:'Opens', closes:'Closes', continue:'Continue', back:'Back', submit:'Submit for review', saving:'Saving…', submitBusy:'Submitting…', upload:'Add photos', retry:'Retry map', mapLoading:'Loading map…', mapError:'The free map could not load. Check your internet connection and retry.', mapAttribution:'Map attribution', mapHelp:'Click the map to place a pin, then drag it to your field entrance. Add the street address on the next step.', markerLabel:'Field location pin', required:'Complete this step to continue.', saved:'Saved', saveFailed:'Your progress could not be saved. Try again before continuing.', submissionFailed:'We couldn’t submit the application. Your draft is still here; try again shortly.', uploadFailed:'The photo could not be uploaded. Try again.', photosInvalid:'One or more saved photos are missing or no longer accessible. Use Edit on Photos and facilities to remove them or upload replacements, then submit again.', selected:'Selected', remove:'Remove', summary:'Application summary', edit:'Edit', noPhotos:'No photos added yet.', citiesEmpty:'There are no available cities for this market.', status:'Application review', signOut:'Sign out', select:'Select', active:'Current step', missing:'Add this answer to continue.', approved:'Your venue application is approved.', additionalTitle:'Add another field', additionalBody:'This field has its own details and subscription. Your application will be reviewed before it becomes active.'},
  tr: { steps:['Adınız','Pazar','Telefon numarası','Şehir','Saha adı','Konum','Adres bilgileri','Fiyat ve saatler','Fotoğraflar ve olanaklar','İncele ve gönder'], q:['Size nasıl hitap edelim?','Sahanız hangi pazarda?','Size hangi telefondan ulaşabiliriz?','Sahanız hangi şehirde?','Sahanızın adı nedir?','Sahanızı haritada işaretleyin','Adres bilgilerini ekleyin','Fiyatı ve çalışma saatlerini belirleyin','Sahanızın olanaklarını gösterin','Göndermeye hazır mısınız?'], h:['Saha sahibinin adını girin.','Bu futbol sahasının bulunduğu pazarı seçin.','Ülke kodu seçtiğiniz pazara göre belirlenir.','Sahanın bulunduğu şehri seçin.','Her ilan tek bir futbol sahasını temsil eder.','Sahanızın giriş konumunu tam olarak seçin.','Adres zorunludur; bölge ve açıklama isteğe bağlıdır.','Saatlik fiyatı ve rezervasyon saatlerini belirleyin.','Fotoğraflar isteğe bağlıdır; üç veya daha fazlası yararlı olur. Sahanızdaki olanakları seçin.','Başvurunuzu incelemeye göndermeden önce bilgileri kontrol edin.'], name:'Ad soyad', market:'Irak veya Türkiye’yi seçin', phone:'Telefon numarası', city:'Şehir seçin', field:'Saha adı', address:'Açık adres', area:'Bölge veya mahalle (isteğe bağlı)', description:'Açıklama (isteğe bağlı)', price:'Saatlik fiyat', opens:'Açılış', closes:'Kapanış', continue:'Devam et', back:'Geri', submit:'İncelemeye gönder', saving:'Kaydediliyor…', submitBusy:'Gönderiliyor…', upload:'Fotoğraf ekle', retry:'Haritayı yeniden dene', mapLoading:'Harita yükleniyor…', mapError:'Ücretsiz harita yüklenemedi. İnternet bağlantınızı kontrol edip yeniden deneyin.', mapAttribution:'Harita kaynakları', mapHelp:'Pini bırakmak için haritaya tıklayın, ardından saha girişine sürükleyin. Sokak adresini sonraki adımda girin.', markerLabel:'Saha konum pini', required:'Devam etmek için bu adımı tamamlayın.', saved:'Kaydedildi', saveFailed:'İlerlemeniz kaydedilemedi. Devam etmeden önce yeniden deneyin.', submissionFailed:'Başvuru gönderilemedi. Taslağınız duruyor; kısa süre sonra yeniden deneyin.', uploadFailed:'Fotoğraf yüklenemedi. Yeniden deneyin.', photosInvalid:'Kaydedilen fotoğraflardan biri veya birkaçı eksik ya da artık erişilemiyor. Fotoğraflar ve olanaklar adımındaki Düzenle’yi kullanarak bunları kaldırın veya yeniden yükleyin, ardından tekrar gönderin.', selected:'Seçildi', remove:'Kaldır', summary:'Başvuru özeti', edit:'Düzenle', noPhotos:'Henüz fotoğraf eklenmedi.', citiesEmpty:'Bu pazarda kullanılabilir şehir yok.', status:'Başvuru incelemesi', signOut:'Çıkış yap', select:'Seç', active:'Geçerli adım', missing:'Devam etmek için yanıt ekleyin.', approved:'Saha başvurunuz onaylandı.',additionalTitle:'Yeni saha ekle',additionalBody:'Bu saha kendine ait ayrıntılara ve aboneliğe sahip olur. Etkinleşmeden önce başvurunuz incelenir.'},
  ar: { steps:['اسمك','السوق','رقم الهاتف','المدينة','اسم الملعب','الموقع','تفاصيل العنوان','السعر وساعات العمل','الصور والمرافق','المراجعة والإرسال'], q:['بماذا نناديك؟','في أي سوق يقع ملعبك؟','ما رقم الهاتف الذي يمكننا التواصل معك عليه؟','في أي مدينة يقع ملعبك؟','ما اسم ملعبك؟','حدد موقع الملعب على الخريطة','أضف تفاصيل العنوان','حدد السعر وساعات العمل','اعرض ما يوفره ملعبك','هل أنت مستعد للإرسال؟'], h:['أدخل اسم مالك الملعب.','اختر السوق الذي يقع فيه ملعب كرة القدم.','يتحدد رمز الدولة وفقًا للسوق الذي اخترته.','اختر المدينة التي يقع فيها الملعب.','يمثل كل إعلان ملعب كرة قدم واحدًا.','حدد موقع مدخل ملعبك بدقة.','العنوان مطلوب؛ المنطقة والوصف اختياريان.','حدد السعر للساعة وساعات الحجز.','الصور اختيارية، لكن إضافة ثلاث صور أو أكثر تساعد اللاعبين. اختر المرافق المتاحة.','راجع المعلومات قبل إرسال طلبك للمراجعة.'], name:'الاسم الكامل', market:'اختر العراق أو تركيا', phone:'رقم الهاتف', city:'اختر المدينة', field:'اسم الملعب', address:'عنوان الشارع', area:'المنطقة أو الحي (اختياري)', description:'الوصف (اختياري)', price:'السعر للساعة', opens:'يفتح', closes:'يغلق', continue:'متابعة', back:'رجوع', submit:'إرسال للمراجعة', saving:'جارٍ الحفظ…', submitBusy:'جارٍ الإرسال…', upload:'إضافة صور', retry:'إعادة تحميل الخريطة', mapLoading:'جارٍ تحميل الخريطة…', mapError:'تعذر تحميل الخريطة المجانية. تحقق من اتصال الإنترنت ثم أعد المحاولة.', mapAttribution:'مصادر الخريطة', mapHelp:'انقر على الخريطة لوضع الدبوس، ثم اسحبه إلى مدخل الملعب. أضف عنوان الشارع في الخطوة التالية.', markerLabel:'دبوس موقع الملعب', required:'أكمل هذه الخطوة للمتابعة.', saved:'تم الحفظ', saveFailed:'تعذر حفظ تقدمك. حاول مجددًا قبل المتابعة.', submissionFailed:'تعذر إرسال الطلب. ما زالت مسودتك محفوظة؛ حاول مرة أخرى بعد قليل.', uploadFailed:'تعذر تحميل الصورة. حاول مجددًا.', photosInvalid:'تعذر العثور على صورة واحدة أو أكثر من الصور المحفوظة أو لم تعد متاحة. استخدم تعديل في خطوة الصور والمرافق لإزالتها أو رفع بدائل، ثم أرسل الطلب مجددًا.', selected:'محدد', remove:'إزالة', summary:'ملخص الطلب', edit:'تعديل', noPhotos:'لم تتم إضافة صور بعد.', citiesEmpty:'لا توجد مدن متاحة في هذا السوق.', status:'مراجعة الطلب', signOut:'تسجيل الخروج', select:'اختر', active:'الخطوة الحالية', approved:'تمت الموافقة على طلب ملعبك.',additionalTitle:'إضافة ملعب آخر',additionalBody:'لهذا الملعب تفاصيل واشتراك مستقلان. ستتم مراجعة طلبك قبل تفعيله.'},
} as const;

function freshDraft(): Draft { return { ownerName:'',market:'',phone:'',city:'',fieldName:'',latitude:null,longitude:null,address:'',area:'',description:'',hourlyPrice:'',openingHours:{opens:'08:00',closes:'23:00'},facilities:[],photoPaths:[],paymentAccountHolder:'',paymentBankName:'',paymentIban:'',submissionKey:crypto.randomUUID() }; }
type MapSearchResult = { id:string; label:string; lat:number; lng:number };
function FreeMapPicker({market,city,locale,point,onPick,text}:{market:string;city:string;locale:Locale;point:Point|null;onPick:(point:Point)=>void;text:{mapHelp:string;mapError:string;mapLoading:string;mapAttribution:string;retry:string;selected:string;markerLabel:string}}) {
  const host=useRef<HTMLDivElement>(null);
  const mapRef=useRef<import('maplibre-gl').Map|null>(null);
  const markerRef=useRef<import('maplibre-gl').Marker|null>(null);
  const onPickRef=useRef(onPick);
  const placePointRef=useRef<(point:Point)=>void>(()=>{});
  const pointRef=useRef(point);
  const [state,setState]=useState<'loading'|'ready'|'error'>('loading');
  const [attempt,setAttempt]=useState(0);
  const [query,setQuery]=useState('');
  const [results,setResults]=useState<MapSearchResult[]>([]);
  const [searchState,setSearchState]=useState<'idle'|'loading'|'error'|'empty'>('idle');
  const lastSearchAt=useRef(0);
  const searchText=mapSearchCopy[locale];
  useEffect(()=>{onPickRef.current=onPick},[onPick]);
  useEffect(()=>{pointRef.current=point},[point]);
  useEffect(()=>{
    let cancelled=false;
    let loaded=false;
    let maplibreApi:typeof import('maplibre-gl')|undefined;
    let timer:ReturnType<typeof setTimeout>|undefined;
    let map:import('maplibre-gl').Map|undefined;
    let marker:import('maplibre-gl').Marker|undefined;
    const report=(coordinates:{lng:number;lat:number})=>onPickRef.current({lat:coordinates.lat,lng:coordinates.lng});
    const labelMarker=(item:import('maplibre-gl').Marker)=>{
      const element=item.getElement();
      element.setAttribute('role','button');
      element.setAttribute('aria-label',text.markerLabel);
      element.tabIndex=0;
      element.addEventListener('keydown',(event)=>{
        if(!['ArrowUp','ArrowDown','ArrowLeft','ArrowRight'].includes(event.key))return;
        event.preventDefault();
        const current=item.getLngLat();
        const delta=event.shiftKey?0.001:0.0001;
        const next={lng:current.lng+(event.key==='ArrowRight'?delta:event.key==='ArrowLeft'?-delta:0),lat:current.lat+(event.key==='ArrowUp'?delta:event.key==='ArrowDown'?-delta:0)};
        item.setLngLat(next);
        report(next);
      });
    };
    const placeMarker=(coordinates:{lng:number;lat:number})=>{
      if(!map||!maplibreApi||!coordinates||!Number.isFinite(coordinates.lng)||!Number.isFinite(coordinates.lat)
        ||coordinates.lng < -180||coordinates.lng > 180||coordinates.lat < -90||coordinates.lat > 90)return;
      if(!marker){
        marker=new maplibreApi.Marker({draggable:true}).setLngLat([coordinates.lng,coordinates.lat]).addTo(map);
        labelMarker(marker);
        marker.on('dragend',()=>{if(marker)report(marker.getLngLat())});
        markerRef.current=marker;
      }
      marker.setLngLat(coordinates);
      report(coordinates);
    };
    placePointRef.current=(selected)=>placeMarker({lng:selected.lng,lat:selected.lat});
    void import('maplibre-gl').then((maplibre)=>{
      if(cancelled||!host.current)return;
      maplibreApi=maplibre;
      maplibre.setWorkerUrl(new URL('maplibre-gl/dist/maplibre-gl-worker.mjs',import.meta.url).toString());
      const current=pointRef.current;
      const center=current?[current.lng,current.lat] as [number,number]:market==='IQ'?[44.3661,33.3152] as [number,number]:[32.8597,39.9334] as [number,number];
      map=new maplibre.Map({container:host.current,style:'https://tiles.openfreemap.org/styles/liberty',center,zoom:current?14:10.5,attributionControl:false});
      mapRef.current=map;
      if(current){
        marker=new maplibre.Marker({draggable:true}).setLngLat([current.lng,current.lat]).addTo(map);
        labelMarker(marker);
        marker.on('dragend',()=>{if(marker)report(marker.getLngLat())});
        markerRef.current=marker;
      }
      map.on('click',(event)=>placeMarker(event.lngLat));
      map.once('load',()=>{loaded=true;if(timer)clearTimeout(timer);if(!cancelled)setState('ready')});
      map.on('error',()=>{if(!loaded&&!cancelled)setState('error')});
      timer=setTimeout(()=>{if(!loaded&&!cancelled)setState('error')},15000);
    }).catch(()=>{if(!cancelled)setState('error')});
    return()=>{cancelled=true;if(timer)clearTimeout(timer);map?.remove();mapRef.current=null;markerRef.current=null;placePointRef.current=()=>{}};
  },[attempt,market,text.markerLabel]);
  useEffect(()=>{
    if(!point)return;
    markerRef.current?.setLngLat([point.lng,point.lat]);
    mapRef.current?.easeTo({center:[point.lng,point.lat]});
  },[point]);
  const search=async()=>{
    const term=query.trim();
    if(term.length<3||searchState==='loading')return;
    const remaining=1000-(Date.now()-lastSearchAt.current);
    if(lastSearchAt.current&&remaining>0)await new Promise(resolve=>setTimeout(resolve,remaining));
    lastSearchAt.current=Date.now();
    setSearchState('loading');setResults([]);
    try{
      const country=market==='IQ'?'Iraq':'Türkiye';
      const contextualQuery=[term,city,country].filter(Boolean).join(', ');
      const response=await fetch(`/api/geocode?q=${encodeURIComponent(contextualQuery)}&lang=${locale}`,{headers:{accept:'application/json'}});
      if(!response.ok)throw new Error('geocode_failed');
      const data=await response.json() as {results?:MapSearchResult[]};
      if(!data.results?.length){setSearchState('empty');return}
      setResults(data.results);setSearchState('idle');
    }catch{setSearchState('error')}
  };
  const chooseResult=(result:MapSearchResult)=>{
    placePointRef.current({lat:result.lat,lng:result.lng});
    mapRef.current?.flyTo({center:[result.lng,result.lat],zoom:16,duration:650});
    setResults([]);setQuery(result.label);setSearchState('idle');
  };
  return <div className="onb-mapbox"><p className="onb-map-help" id="onb-map-help">{text.mapHelp}</p><form className="onb-map-search" role="search" onSubmit={event=>{event.preventDefault();void search()}}><label className="onb-visually-hidden" htmlFor="onb-map-search-input">{searchText.label}</label><input id="onb-map-search-input" type="search" value={query} maxLength={120} placeholder={searchText.placeholder} disabled={state!=='ready'} onChange={event=>{setQuery(event.target.value);setResults([]);setSearchState('idle')}}/><button type="submit" disabled={state!=='ready'||searchState==='loading'||query.trim().length<3}>{searchState==='loading'?searchText.loading:searchText.submit}</button></form>{searchState==='error'&&<p className="onb-map-search-message" role="alert">{searchText.error}</p>}{searchState==='empty'&&<p className="onb-map-search-message" role="status">{searchText.empty}</p>}{results.length>0&&<ul className="onb-map-search-results" aria-label={searchText.label} aria-live="polite">{results.map(result=><li key={result.id}><button type="button" onClick={()=>chooseResult(result)}>{result.label}</button></li>)}</ul>}<p className="onb-map-help">{searchText.help}</p><div className="onb-map-frame"><div ref={host} className="onb-map" role="application" aria-label={text.mapHelp} aria-describedby="onb-map-help" tabIndex={0} data-step-focus="true"/><details className="onb-map-attribution"><summary aria-label={text.mapAttribution} title={text.mapAttribution}><svg aria-hidden="true" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M12 11v5m0-8h.01"/></svg></summary><div><a href="https://openmaptiles.org/" target="_blank" rel="noreferrer">© OpenMapTiles</a><span> · </span><a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">© OpenStreetMap contributors</a></div></details></div>{state==='loading'&&<p role="status">{text.mapLoading}</p>}{state==='error'&&<div className="onb-map-error" role="alert"><p>{text.mapError}</p><button type="button" onClick={()=>{setState('loading');setAttempt(value=>value+1)}}>{text.retry}</button></div>}{point&&<span className="onb-coordinate-saved" aria-live="polite">{text.selected}</span>}</div>;
}

export function OwnerOnboardingFlow({locale,markets,cities,initialDraft,initialStep,reviewNote='',reviewSteps=[],additionalVenue=false}:{locale:Locale;markets:Market[];cities:City[];initialDraft:Partial<Draft>;initialStep:Step;reviewNote?:string;reviewSteps?:string[];additionalVenue?:boolean}) {
  const t=labels[locale];const router=useRouter();const rtl=locale==='ar';
  const stepLabels=[...t.steps.slice(0,9),paymentCopy[locale].title,t.steps[9]];
  const stepQuestions=[...t.q.slice(0,9),paymentCopy[locale].title,t.q[9]];
  const stepHelp=[...t.h.slice(0,9),paymentCopy[locale].intro,t.h[9]];
  const [draft,setDraft]=useState<Draft>(()=>({...freshDraft(),...initialDraft,openingHours:{opens:'08:00',closes:'23:00',...(initialDraft.openingHours??{})},facilities:normalizeFacilities(initialDraft.facilities),photoPaths:initialDraft.photoPaths??[]}));
  const [step,setStep]=useState<Step>(initialStep);const [message,setMessage]=useState('');const [busy,setBusy]=useState(false);const [transition,setTransition]=useState('in');const timeout=useRef<number|undefined>(undefined);
  const market=markets.find(x=>x.id===draft.market);const city=cities.find(x=>x.id===draft.city);const current=steps.indexOf(step);const phonePrefix=draft.market==='IQ'?'+964':draft.market==='TR'?'+90':'';const ibanCharacterCount=draft.paymentIban.replace(/\s/g,'').length;const ibanExpectedLength=draft.market==='IQ'?23:draft.market==='TR'?26:null;
  const summary=useMemo(()=>[draft.ownerName,market?.name,`${phonePrefix} ${draft.phone}`.trim(),city?.name,draft.fieldName,draft.latitude!==null&&draft.longitude!==null?t.selected:'',draft.address,draft.hourlyPrice?`${draft.hourlyPrice} ${market?.currency??''}`:'',`${draft.photoPaths.length} · ${draft.facilities.length}`,draft.paymentAccountHolder.trim()&&draft.paymentBankName.trim()&&isValidMarketIban(draft.paymentIban,draft.market)?paymentCopy[locale].added:'',''],[draft,market,city,phonePrefix,t.selected,locale]);
  const set=(key:keyof Draft,value:unknown)=>setDraft(old=>({...old,[key]:value}));
  const persist=useCallback(async(nextStep:Step, value=draft)=>{setBusy(true);const persistedStep=nextStep==='booking-payment-details'?'photos-facilities':nextStep;const result=await saveOwnerOnboardingDraft({draft:value as unknown as Record<string,unknown>,step:persistedStep});setBusy(false);if(!result.ok){setMessage(t.saveFailed);return false}setMessage('');return true},[draft,t.saveFailed]);
  useEffect(()=>{const url=new URL(location.href);if(!steps.includes(url.searchParams.get('step') as Step)) {url.searchParams.set('step',initialStep);history.replaceState(null,'',url)}const sync=()=>{const slug=new URL(location.href).searchParams.get('step') as Step|null;setStep(slug&&steps.includes(slug)?slug:initialStep)};window.addEventListener('popstate',sync);return()=>window.removeEventListener('popstate',sync)},[initialStep]);
  useEffect(()=>{const target=document.querySelector<HTMLElement>('[data-step-focus],.onb-option,.onb-upload,.onb-review button');target?.focus({preventScroll:true})},[step]);
  useEffect(()=>()=>{if(timeout.current)clearTimeout(timeout.current)},[]);
  const paymentDetailsValid=()=>draft.paymentAccountHolder.trim().length>=1&&draft.paymentAccountHolder.trim().length<=120&&draft.paymentBankName.trim().length>=1&&draft.paymentBankName.trim().length<=120&&isValidMarketIban(draft.paymentIban,draft.market);
  const valid=()=>{switch(step){case'name':return draft.ownerName.trim().length>=2;case'market':return Boolean(draft.market);case'phone':return draft.phone.replace(/\D/g,'').length>=7;case'city':return Boolean(draft.city);case'field-name':return draft.fieldName.trim().length>=2;case'location':return draft.latitude!==null&&draft.longitude!==null;case'address':return draft.address.trim().length>=3;case'price-hours':return draft.market==='IQ'?/^\d{1,12}$/.test(draft.hourlyPrice)&&Number(draft.hourlyPrice)>0:draft.market==='TR'?/^\d{1,10}(?:\.\d{1,2})?$/.test(draft.hourlyPrice)&&Number(draft.hourlyPrice)>0:false;case'photos-facilities':return true;case'booking-payment-details':return paymentDetailsValid();case'review':return true}};
  const go=async(nextIndex:number)=>{const target=steps[Math.max(0,Math.min(steps.length-1,nextIndex))];if(!await persist(target))return;setTransition('out');window.setTimeout(()=>{setStep(target);setTransition('in');const url=new URL(location.href);url.searchParams.set('step',target);history.pushState(null,'',url);setMessage('')},window.matchMedia('(prefers-reduced-motion: reduce)').matches?0:220)};
  const continueStep=async()=>{if(!valid()){setMessage(step==='booking-payment-details'&&draft.paymentAccountHolder.trim()&&draft.paymentBankName.trim()&&draft.paymentIban.trim()&&!isValidMarketIban(draft.paymentIban,draft.market)?paymentCopy[locale].invalid:t.required);return}await go(current+1)};
  useEffect(()=>{const handler=(e:KeyboardEvent)=>{if(e.key==='Enter'&&!e.shiftKey&&(e.target as HTMLElement)?.tagName!=='TEXTAREA'&&step!=='location'&&step!=='photos-facilities'&&step!=='booking-payment-details'&&step!=='review'){e.preventDefault();void continueStep()}};window.addEventListener('keydown',handler);return()=>window.removeEventListener('keydown',handler)});
  const choose=(key:'market'|'city',value:string)=>{const next={...draft,[key]:value};if(key==='market'){next.city='';next.phone='';next.hourlyPrice=''}setDraft(next);setMessage('');if(timeout.current)clearTimeout(timeout.current);timeout.current=window.setTimeout(()=>{void persist(steps[Math.min(current+1,steps.length-1)],next).then(ok=>{if(ok)void go(current+1)})},350)};
  const upload=async(files:FileList|null)=>{if(!files)return;setBusy(true);setMessage('');const supabase=createSupabaseBrowserClient();for(const file of Array.from(files).slice(0,6-draft.photoPaths.length)){const ext=file.type==='image/png'?'png':file.type==='image/webp'?'webp':'jpg';const path=`${(await supabase.auth.getUser()).data.user?.id}/${draft.submissionKey}/${crypto.randomUUID()}.${ext}`;const {error}=await supabase.storage.from('venue-onboarding').upload(path,file,{contentType:file.type,upsert:false});if(error){setMessage(t.uploadFailed);break}setDraft(old=>({...old,photoPaths:[...old.photoPaths,path]}))}setBusy(false)};
  const removePhoto=async(path:string)=>{setBusy(true);setMessage('');try{const supabase=createSupabaseBrowserClient();const {data:{user}}=await supabase.auth.getUser();if(user&&path.startsWith(`${user.id}/`))await supabase.storage.from('venue-onboarding').remove([path])}catch{}finally{setDraft(old=>({...old,photoPaths:old.photoPaths.filter(item=>item!==path)}));setBusy(false)}};
  const submit=async()=>{if(!valid()){setMessage(t.required);return}setBusy(true);const result=await submitOwnerOnboarding({locale,submissionKey:draft.submissionKey,draft:draft as unknown as Record<string,unknown>,hourlyPrice:draft.hourlyPrice,additionalVenue});setBusy(false);if(!result.ok||!result.redirect){setMessage(result.message==='invalid_payment_details'?paymentCopy[locale].invalid:result.message==='invalid_application_photo_path'?t.photosInvalid:t.submissionFailed);return}router.push(result.redirect)};
  const control=(name:'name'|'market'|'phone'|'city'|'field'|'address'|'area'|'price', key:keyof Draft, type='text', extra:Record<string,string>={})=><label className="onb-field">{t[name]}<input data-step-focus={key===({name:'ownerName','field-name':'fieldName',phone:'phone'} as Record<string,string>)[step]?'true':undefined} aria-label={t[name]} value={String(draft[key]??'')} type={type} onChange={e=>set(key,e.target.value)} {...extra}/></label>;

  return <div className="owner-onboarding" dir={rtl?'rtl':'ltr'}>
    <div className="onb-progress" aria-label={`${stepLabels[current]} — ${current+1} / ${steps.length}`}><span style={{width:`${(current+1)/steps.length*100}%`}} /></div>
    <div className="onb-layout">
      <aside className="onb-rail" aria-label={t.summary}>
        <div className="onb-rail-brand">SAHA.</div>
        <ol>{steps.map((id,index)=><li key={id} className={`${index<current?'is-done':''} ${index===current?'is-current':''} ${reviewSteps.includes(id)?'needs-edit':''}`}><button type="button" disabled={index>=current} onClick={()=>void go(index)} aria-current={index===current?'step':undefined}><span>{index<current?'✓':index+1}</span><span className="onb-rail-copy"><b>{stepLabels[index]}</b>{index<current&&summary[index]&&<small>{summary[index]}</small>}</span></button></li>)}</ol>
      </aside>
      <main className="onb-main">
        {additionalVenue&&<div className="onb-review-note"><strong>{t.additionalTitle}</strong><br/>{t.additionalBody}</div>}
        <div className="onb-mobile-meta">{stepLabels[current]} · {current+1} / {steps.length}</div>
        <section className={`onb-card ${transition}`} key={step} aria-labelledby="onb-question">
          <div className="onb-step-mobile">{locale==='ar'?`الخطوة ${current+1} من ${steps.length}`:locale==='tr'?`${current+1} / ${steps.length}. adım`:`Step ${current+1} of ${steps.length}`}</div>
          <h1 id="onb-question">{stepQuestions[current]}</h1><p className="onb-helper">{stepHelp[current]}</p>
          {reviewNote&&<div className="onb-review-note" role="status">{reviewNote}</div>}
          <div className="onb-inputs">
            {step==='name'&&control('name','ownerName','text',{minLength:'2',maxLength:'120',autoComplete:'name'})}
            {step==='market'&&<div className="onb-options">{markets.filter(m=>['IQ','TR'].includes(m.id)).map(m=><button type="button" key={m.id} className={`onb-option ${draft.market===m.id?'selected':''}`} onClick={()=>choose('market',m.id)}><b>{m.name}</b><small>{m.currency}</small></button>)}</div>}
            {step==='phone'&&<label className="onb-field">{t.phone}<span className="onb-phone"><b>{phonePrefix}</b><input data-step-focus="true" autoComplete="tel-national" type="tel" inputMode="tel" value={draft.phone} onChange={e=>set('phone',e.target.value.replace(/[^\d]/g,''))} /></span></label>}
            {step==='city'&&<div className="onb-options onb-city-options">{cities.filter(c=>c.marketId===draft.market).map(c=><button type="button" key={c.id} className={`onb-option ${draft.city===c.id?'selected':''}`} onClick={()=>choose('city',c.id)}>{c.name}</button>)}{cities.every(c=>c.marketId!==draft.market)&&<p>{t.citiesEmpty}</p>}</div>}
            {step==='field-name'&&control('field','fieldName','text',{minLength:'2',maxLength:'160','data-step-focus':'true'})}
            {step==='location'&&<FreeMapPicker market={draft.market} city={city?.name??''} locale={locale} point={draft.latitude===null||draft.longitude===null?null:{lat:draft.latitude,lng:draft.longitude}} text={t} onPick={p=>setDraft(old=>({...old,latitude:p.lat,longitude:p.lng}))}/>}
            {step==='address'&&<>{control('address','address','text',{minLength:'3','data-step-focus':'true'})}{control('area','area','text')}{<label className="onb-field">{t.description}<textarea value={draft.description} onChange={e=>set('description',e.target.value)} rows={3}/></label>}</>}
            {step==='price-hours'&&<><label className="onb-field">{t.price}<span className="onb-money-control"><input aria-label={`${t.price} ${draft.market==='IQ'?'IQD':'TRY'}`} data-step-focus="true" type="number" min={draft.market==='IQ'?'1':'0.01'} step={draft.market==='IQ'?'1':'0.01'} inputMode="decimal" dir="ltr" value={draft.hourlyPrice} onChange={e=>set('hourlyPrice',e.target.value)}/><span className="onb-currency-code" dir="ltr">{draft.market==='IQ'?'IQD':'TRY'}</span></span></label><div className="onb-hours">{(['opens','closes'] as const).map((key)=><label className="onb-field" key={key}>{t[key]}<input type="time" value={draft.openingHours[key]} onChange={e=>setDraft(old=>({...old,openingHours:{...old.openingHours,[key]:e.target.value}}))}/></label>)}</div></>}
            {step==='photos-facilities'&&<>
              <label className="onb-upload">{t.upload}<input type="file" accept="image/jpeg,image/png,image/webp" multiple onChange={e=>void upload(e.target.files)}/></label>
              <ul className="onb-photo-list">{draft.photoPaths.length?draft.photoPaths.map(path=><li key={path}><span>{path.split('/').at(-1)}</span><button type="button" disabled={busy} onClick={()=>void removePhoto(path)}>{t.remove}</button></li>):<li>{t.noPhotos}</li>}</ul>
              <div className="onb-facility-groups">{venueFacilityGroups.map(group=><fieldset className="onb-facility-group" key={group.id}><legend>{group.label[locale]}</legend><div className="onb-facilities">{group.facilities.map(facility=><label key={facility.key}><input type="checkbox" checked={draft.facilities.includes(facility.key)} onChange={e=>set('facilities',e.target.checked?[...draft.facilities,facility.key]:draft.facilities.filter(key=>key!==facility.key))}/><span>{facility.label[locale]}</span></label>)}</div></fieldset>)}</div>
            </>}
            {step==='booking-payment-details'&&<section className="onb-payment-details" aria-labelledby="onb-question">
              <label className="onb-field">{paymentCopy[locale].holder}<input data-step-focus="true" autoComplete="name" maxLength={120} required value={draft.paymentAccountHolder} onChange={e=>set('paymentAccountHolder',e.target.value)}/></label>
              <label className="onb-field">{paymentCopy[locale].bank}<input autoComplete="off" maxLength={120} required value={draft.paymentBankName} onChange={e=>set('paymentBankName',e.target.value)}/></label>
              <div className="onb-field"><div className="onb-iban-label-row"><label htmlFor="onb-payment-iban">{paymentCopy[locale].iban}</label><output className="onb-iban-count" dir="ltr">{ibanCharacterCount}{ibanExpectedLength===null?'':` / ${ibanExpectedLength}`} {paymentCopy[locale].characters}</output></div><input id="onb-payment-iban" autoComplete="off" autoCapitalize="characters" dir="ltr" inputMode="text" maxLength={40} required value={draft.paymentIban} onChange={e=>set('paymentIban',e.target.value.toUpperCase())}/><small className="onb-iban-help">{paymentCopy[locale].ibanHint}</small></div>
              {(draft.market==='IQ'||draft.market==='TR')&&<IbanGuide locale={locale} market={draft.market}/>}
            </section>}
            {step==='review'&&<dl className="onb-review">{stepLabels.slice(0,10).map((name,index)=><div key={name}><dt>{name}</dt><dd>{summary[index]||'—'}</dd><button type="button" onClick={()=>void go(index)}>{t.edit}</button></div>)}</dl>}
          </div>
          {message&&<p className="onb-message" role="alert" aria-live="polite">{message}</p>}
          <div className="onb-actions"><button type="button" className="onb-back" disabled={current===0||busy} onClick={()=>void go(current-1)}>{t.back}</button><button type="button" className="onb-continue" disabled={busy} onClick={step==='review'?()=>void submit():()=>void continueStep()}>{busy?(step==='review'?t.submitBusy:t.saving):step==='review'?t.submit:t.continue}<span aria-hidden="true">{rtl?'←':'→'}</span></button></div>
        </section>
        <p className="onb-saved" aria-live="polite">{busy?t.saving:''}</p>
      </main>
    </div>
  </div>;
}
