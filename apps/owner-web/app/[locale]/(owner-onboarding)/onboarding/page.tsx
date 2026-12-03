import { randomUUID } from 'node:crypto';
import { notFound, redirect } from 'next/navigation';
import { isLocale } from '@saha/localization';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';
import { OwnerOnboardingFlow } from './onboarding-flow';
import { isValidMarketIban } from '../../../../lib/venue-application.mjs';

const stepSlugs=['name','market','phone','city','field-name','location','address','price-hours','photos-facilities','booking-payment-details','review'] as const;
type Step=typeof stepSlugs[number];
const copy={en:{service:'The application service is temporarily unavailable.',login:'Please sign in to continue.'},tr:{service:'Başvuru hizmeti geçici olarak kullanılamıyor.',login:'Devam etmek için giriş yapın.'},ar:{service:'خدمة الطلب غير متاحة مؤقتًا.',login:'سجّل الدخول للمتابعة.'}} as const;

export default async function OwnerOnboardingPage({params,searchParams}:{params:Promise<{locale:string}>;searchParams:Promise<{step?:string;resubmit?:string;new?:string;draft?:string}>}) {
  const {locale:raw}=await params;const query=await searchParams;if(!isLocale(raw))notFound();const locale=raw as 'en'|'tr'|'ar';const t=copy[locale];
  const supabase=await createSupabaseServerClient();const {data:{user},error:authError}=await supabase.auth.getUser();if(authError||!user)redirect(`/${locale}/login?next=/${locale}/onboarding`);
  if(user.is_anonymous)redirect(`/${locale}/login`);
  const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  const additionalRequested=query.new==='1';
  if((additionalRequested||query.resubmit==='1')&&!uuid.test(query.draft??''))redirect(`/${locale}/onboarding?${additionalRequested?'new=1&':''}draft=${randomUUID()}${query.resubmit==='1'?'&resubmit=1':''}`);
  const {data:sessionActive,error:sessionError}=await supabase.rpc('touch_current_session');
  if(sessionError) return <p className="onb-server-error" role="alert">{t.service}</p>;
  const [profileResult,applicationResult,marketResult,cityResult,membershipResult]=await Promise.all([
    supabase.from('profiles').select('display_name,onboarding_draft,onboarding_step,approval_celebration_seen_at').eq('user_id',user.id).maybeSingle(),
    supabase.from('venue_applications').select('id,market_id,city_id,display_name,area,address,latitude,longitude,description,contact_phone,hourly_price_minor,currency_code,status,review_reason,reviewed_step_keys,application_extra,created_at').eq('applicant_user_id',user.id).order('created_at',{ascending:false}).limit(1).maybeSingle(),
    supabase.from('markets').select('id,name_en,name_ar,name_tr,currency_code').eq('is_enabled',true).order('id'),
    supabase.from('cities').select('id,market_id,name_en,name_ar,name_tr').eq('is_enabled',true).order('name_en'),
    supabase.from('venue_memberships').select('venue_id,venues!inner(id)').eq('user_id',user.id).is('revoked_at',null).limit(1),
  ]);
  if(profileResult.error||applicationResult.error||marketResult.error||cityResult.error||membershipResult.error) return <p className="onb-server-error" role="alert">{t.service}</p>;
  const app=applicationResult.data;const hasMembership=Boolean(membershipResult.data?.length);const additionalVenue=additionalRequested&&hasMembership;
  if(hasMembership&&sessionActive!==true) redirect(`/${locale}/login?error=session_expired`);
  if(hasMembership&&!additionalRequested)redirect(`/${locale}/dashboard`);
  if(additionalVenue){
    const savedAdditionalDraft=profileResult.data?.onboarding_draft&&typeof profileResult.data.onboarding_draft==='object'?profileResult.data.onboarding_draft as Record<string,unknown>:{};
    const matchesDraft=savedAdditionalDraft.submissionKey===query.draft;
    const paymentDraft=matchesDraft?savedAdditionalDraft:{};
    const initialDraft={...(matchesDraft?savedAdditionalDraft:{}),ownerName:(matchesDraft?savedAdditionalDraft.ownerName as string|undefined:undefined)??profileResult.data?.display_name??'',submissionKey:query.draft};
    const savedAdditionalStep=matchesDraft?stepSlugs.indexOf(profileResult.data?.onboarding_step as Step):-1;
    const additionalPaymentDetails=String(paymentDraft.paymentAccountHolder??'').trim().length>0&&String(paymentDraft.paymentBankName??'').trim().length>0&&isValidMarketIban(String(paymentDraft.paymentIban??''),String(paymentDraft.market??''));
    const resumeStep=savedAdditionalStep===8&&!additionalPaymentDetails?stepSlugs[9]:savedAdditionalStep>=0?stepSlugs[savedAdditionalStep]:stepSlugs[0];
    const requestedStep=stepSlugs.includes(query.step as Step)?query.step as Step:resumeStep;
    const marketRows=marketResult.data??[];const cityRows=cityResult.data??[];
    const marketName=(id:string)=>{const m=marketRows.find(x=>x.id===id);return m?(locale==='ar'?m.name_ar:locale==='tr'?m.name_tr:m.name_en):id};
    const cityName=(id:string)=>{const c=cityRows.find(x=>x.id===id);return c?(locale==='ar'?c.name_ar:locale==='tr'?c.name_tr:c.name_en):id};
    return <OwnerOnboardingFlow locale={locale} markets={marketRows.map(m=>({id:m.id,name:marketName(m.id),currency:m.currency_code}))} cities={cityRows.map(c=>({id:c.id,marketId:c.market_id,name:cityName(c.id)}))} initialDraft={initialDraft} initialStep={requestedStep} additionalVenue />;
  }
  if(hasMembership&&app?.status==='approved') {
    if(!profileResult.data?.approval_celebration_seen_at)redirect(`/${locale}/onboarding/approved`);
    redirect(`/${locale}/dashboard`);
  }
  if(hasMembership)redirect(`/${locale}/dashboard`);
  if(app?.status==='submitted')redirect(`/${locale}/onboarding/status`);
  if(app?.status==='approved')redirect(`/${locale}/onboarding/status`);
  if(app?.status==='rejected'&&query.resubmit!=='1')redirect(`/${locale}/onboarding/status`);

  const marketRows=marketResult.data??[];const cityRows=cityResult.data??[];
  const marketName=(id:string)=>{const m=marketRows.find(x=>x.id===id);return m?(locale==='ar'?m.name_ar:locale==='tr'?m.name_tr:m.name_en):id};
  const cityName=(id:string)=>{const c=cityRows.find(x=>x.id===id);return c?(locale==='ar'?c.name_ar:locale==='tr'?c.name_tr:c.name_en):id};
  const extra=app?.application_extra&&typeof app.application_extra==='object'?app.application_extra as Record<string,unknown>:{};
  const paymentDetails=extra.payment_details&&typeof extra.payment_details==='object'?extra.payment_details as Record<string,unknown>:{};
  const applicationDraft=(app?.status==='changes_requested'||(app?.status==='rejected'&&query.resubmit==='1'))?{
    ownerName:profileResult.data?.display_name??'',market:app.market_id,phone:(app.contact_phone??'').replace(/^\+?(964|90)/,''),city:app.city_id,fieldName:app.display_name,
    latitude:app.latitude,longitude:app.longitude,address:app.address,area:app.area??'',description:app.description??'',hourlyPrice:app.currency_code==='TRY'?(Number(app.hourly_price_minor)/100).toFixed(2):String(app.hourly_price_minor),
    openingHours:(extra.opening_hours as {opens:string;closes:string})??{opens:'08:00',closes:'23:00'},facilities:(extra.facilities as string[])??[],photoPaths:(extra.photo_paths as string[])??[],
    paymentAccountHolder:String(paymentDetails.account_holder_name??''),paymentBankName:String(paymentDetails.bank_name??''),paymentIban:String(paymentDetails.iban??''),submissionKey:randomUUID(),
  }:{};
  const savedDraft=(profileResult.data?.onboarding_draft??{}) as Record<string,unknown>;
  const initialDraft={...applicationDraft,...savedDraft,ownerName:(savedDraft.ownerName as string|undefined)??applicationDraft.ownerName??profileResult.data?.display_name??''};
  const saved=initialDraft as Record<string,unknown>;
  const validByStep=[String(saved.ownerName??'').trim().length>=2,Boolean(saved.market),String(saved.phone??'').replace(/\D/g,'').length>=7,Boolean(saved.city),String(saved.fieldName??'').trim().length>=2,saved.latitude!==null&&saved.latitude!==undefined&&saved.longitude!==null&&saved.longitude!==undefined&&Number.isFinite(Number(saved.latitude))&&Number.isFinite(Number(saved.longitude)),String(saved.address??'').trim().length>=3,Number(saved.hourlyPrice)>0,true,String(saved.paymentAccountHolder??'').trim().length>0&&String(saved.paymentBankName??'').trim().length>0&&isValidMarketIban(String(saved.paymentIban??''),String(saved.market??'')),true];
  const firstUnfinished=validByStep.findIndex(value=>!value);
  const firstIncomplete=firstUnfinished<0?stepSlugs.length-1:firstUnfinished;
  const savedStep=stepSlugs.indexOf(profileResult.data?.onboarding_step as Step);
  const requestedStep=stepSlugs.includes(query.step as Step)?stepSlugs.indexOf(query.step as Step):-1;
  const requestedReviewStep=app?.status==='changes_requested'?stepSlugs.indexOf((app.reviewed_step_keys??[])[0] as Step):-1;
  const preferredStep=requestedStep>=0?requestedStep:requestedReviewStep>=0?requestedReviewStep:savedStep===8&&!validByStep[9]?9:savedStep>=0?savedStep:0;
  const initialStep=stepSlugs[Math.min(preferredStep,firstIncomplete)];
  const cities=cityRows.map(c=>({id:c.id,marketId:c.market_id,name:cityName(c.id)}));
  const markets=marketRows.map(m=>({id:m.id,name:marketName(m.id),currency:m.currency_code}));
  const reviewNote=app?.status==='changes_requested'?app.review_reason??'':'';
  return <OwnerOnboardingFlow locale={locale} markets={markets} cities={cities} initialDraft={{...initialDraft,submissionKey:query.draft??(initialDraft.submissionKey as string|undefined)??randomUUID()}} initialStep={initialStep} reviewNote={reviewNote} reviewSteps={app?.status==='changes_requested'?app.reviewed_step_keys??[]:[]} />;
}
