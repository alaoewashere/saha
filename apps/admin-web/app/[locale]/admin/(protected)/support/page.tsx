import Link from 'next/link';
import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { AdminActionForm } from '../../../../../components/admin-action-form';

const copy={
  en:{title:'Support',cases:'Disputes and refunds',reviews:'Reviews',emptyCases:'No refund or dispute cases yet.',emptyReviews:'No reviews yet.',reason:'Reason (required)',reasonHint:'Record the decision and supporting details.',error:'This action could not be saved.',loading:'Saving…',owed:'Refund is owed',notOwed:'Refund is not owed',amount:'Approved amount',openDispute:'Open dispute',resolve:'Resolve dispute',show:'Show in the app',hide:'Hide from the app',visible:'Shown',hidden:'Hidden',open:'Open',resolved:'Resolved',paid:'Verified paid',claim:'Claimed amount',by:'By',workflow:'Review refund and dispute cases using verified payment information. A decision does not transfer funds.',rating:'Rating',reviewText:'Customer review',audit:'Each decision is saved in the activity log.',refund:'Refund',dispute:'Dispute'},
  tr:{title:'Destek',cases:'İtirazlar ve iadeler',reviews:'Değerlendirmeler',emptyCases:'Henüz iade veya itiraz vakası yok.',emptyReviews:'Henüz değerlendirme yok.',reason:'Neden? (zorunlu)',reasonHint:'Kararı ve dayanağını kaydedin.',error:'İşlem kaydedilemedi.',loading:'Kaydediliyor…',owed:'İade gerekiyor',notOwed:'İade gerekmiyor',amount:'Onaylanan tutar',openDispute:'İtiraz aç',resolve:'İtirazı çöz',show:'Uygulamada göster',hide:'Uygulamadan gizle',visible:'Gösteriliyor',hidden:'Gizli',open:'Açık',resolved:'Çözüldü',paid:'Doğrulanan ödeme',claim:'Talep edilen tutar',by:'Sahip',workflow:'İade ve itiraz vakalarını doğrulanmış ödeme bilgileriyle inceleyin. Karar para transferi yapmaz.',rating:'Puan',reviewText:'Müşteri değerlendirmesi',audit:'Her karar işlem geçmişine kaydedilir.',refund:'İade',dispute:'İtiraz'},
  ar:{title:'الدعم',cases:'النزاعات والاستردادات',reviews:'التقييمات',emptyCases:'لا توجد حالات استرداد أو نزاع بعد.',emptyReviews:'لا توجد تقييمات بعد.',reason:'السبب (مطلوب)',reasonHint:'سجّل القرار وتفاصيله الداعمة.',error:'تعذر حفظ الإجراء.',loading:'جارٍ الحفظ…',owed:'الاسترداد مستحق',notOwed:'الاسترداد غير مستحق',amount:'المبلغ المعتمد',openDispute:'فتح نزاع',resolve:'حسم النزاع',show:'إظهار في التطبيق',hide:'إخفاء من التطبيق',visible:'ظاهر',hidden:'مخفي',open:'مفتوح',resolved:'محسوم',paid:'المبلغ المدفوع المتحقق منه',claim:'المبلغ المطالب به',by:'المالك',workflow:'راجع حالات الاسترداد والنزاعات باستخدام بيانات الدفع المتحقق منها. القرار لا ينقل الأموال.',rating:'التقييم',reviewText:'تقييم العميل',audit:'يُحفظ كل قرار في سجل النشاط.',refund:'استرداد',dispute:'نزاع'},
} as const;
type Refund={case_id:string;booking_id:string;venue_id:string;venue_name:string;market_id:string;currency_code:'IQD'|'TRY';customer_id:string;customer_name:string;owner_user_id:string|null;owner_name:string|null;actual_paid_minor:number|string;claimed_amount_minor:number|string;approved_amount_minor:number|string|null;status:string;reason:string;decision_reason:string|null;created_at:string};
type Dispute={dispute_id:string;refund_case_id:string;booking_id:string;venue_name:string;customer_name:string|null;owner_name:string|null;currency_code:'IQD'|'TRY';claimed_amount_minor:number|string;status:string;reason:string;outcome:string|null;decision_reason:string|null;opened_at:string};
type Review={review_id:string;booking_id:string;venue_id:string;venue_name:string;customer_name:string;rating:number;review_text:string;visibility_status:'visible'|'hidden';moderation_reason:string|null;created_at:string};
type CaseRow={kind:'refund';at:string;value:Refund}|{kind:'dispute';at:string;value:Dispute};
function money(value:number|string|null,currency:string,locale:string){if(value===null)return'—';const minor=Number(value);return new Intl.NumberFormat(locale,{style:'currency',currency,maximumFractionDigits:currency==='TRY'?2:0}).format(currency==='TRY'?minor/100:minor)}

export default async function AdminSupportPage({params,searchParams}:{params:Promise<{locale:string}>;searchParams:Promise<{tab?:string}>}){
  const {locale:rawLocale}=await params;if(!isLocale(rawLocale))notFound();const locale=rawLocale as 'en'|'tr'|'ar';const t=copy[locale];const query=await searchParams;
  const tab=query.tab==='reviews'?'reviews':'cases';const client=await createSupabaseServerClient();
  const [refundResult,disputeResult,reviewResult]=await Promise.all([
    tab==='cases'?client.rpc('admin_list_refund_cases'):{data:[],error:null},
    tab==='cases'?client.rpc('admin_list_booking_disputes'):{data:[],error:null},
    tab==='reviews'?client.rpc('admin_list_reviews'):{data:[],error:null},
  ]);
  const refunds=(refundResult.data??[]) as Refund[];const disputes=(disputeResult.data??[]) as Dispute[];const reviews=(reviewResult.data??[]) as Review[];
  const caseRows:CaseRow[]=[...refunds.map(value=>({kind:'refund' as const,at:value.created_at,value})),...disputes.map(value=>({kind:'dispute' as const,at:value.opened_at,value}))].sort((a,b)=>b.at.localeCompare(a.at));
  const tabs=[['cases',t.cases],['reviews',t.reviews]] as const;
  return <main className="shell admin-support-page" dir={locale==='ar'?'rtl':'ltr'}>
    <div className="admin-workspace-tabs" role="tablist" aria-label={t.title}>{tabs.map(([key,label])=><Link key={key} href={`/${locale}/admin/support?tab=${key}`} className={tab===key?'is-active':''} role="tab" aria-selected={tab===key}>{label}</Link>)}</div>
    {tab==='cases'?<section className="admin-workspace-card admin-support-section"><h2>{t.cases}</h2>
      {refundResult.error||disputeResult.error?<p role="status">{t.error}</p>:caseRows.length===0?<p>{t.emptyCases}</p>:<div className="admin-data-list">{caseRows.map(row=>row.kind==='refund'?<details className="admin-reference-record" key={`refund:${row.value.case_id}`}>
        <summary className="admin-reference-summary"><div><strong>{row.value.venue_name}</strong></div><div><p>{row.value.customer_name} · {money(row.value.claimed_amount_minor,row.value.currency_code,locale)}</p></div><div><span className={`admin-status-pill${row.value.status==='open'?'':' is-good'}`}>{row.value.status==='open'?t.open:row.value.status==='refund_owed'?t.owed:row.value.status==='refund_not_owed'?t.notOwed:row.value.status}</span></div></summary>
        <div className="admin-reference-detail"><p>{t.refund} · {t.paid}: {money(row.value.actual_paid_minor,row.value.currency_code,locale)} · {t.by}: {row.value.owner_name??'—'}</p>
        <p>{row.value.reason}</p>{row.value.decision_reason&&<p>{row.value.decision_reason}</p>}
        {['open','disputed'].includes(row.value.status)&&<AdminActionForm compact rpc="admin_decide_refund_case" args={{p_case_id:row.value.case_id}} reasonLabel={t.reason} reasonPlaceholder={t.reasonHint} errorText={t.error} loadingText={t.loading} amountLabel={t.amount} amountArgument="p_approved_amount_minor" amountDefault={row.value.claimed_amount_minor} amountCurrency={row.value.currency_code} amountScale={row.value.currency_code==='TRY'?100:1} amountStep={row.value.currency_code==='TRY'?'0.01':'1'} choices={[{label:t.owed,args:{p_decision:'refund_owed'}},{label:t.notOwed,args:{p_decision:'refund_not_owed'},amount:0,tone:'secondary'}]}/>}
        {['open','refund_owed','refund_not_owed'].includes(row.value.status)&&<AdminActionForm compact rpc="admin_open_booking_dispute" args={{p_case_id:row.value.case_id}} reasonLabel={t.reason} reasonPlaceholder={t.reasonHint} errorText={t.error} loadingText={t.loading} choices={[{label:t.openDispute,args:{}}]}/>}
        </div>
      </details>:<details className="admin-reference-record" key={`dispute:${row.value.dispute_id}`}>
        <summary className="admin-reference-summary"><div><strong>{row.value.venue_name}</strong></div><div><p>{row.value.customer_name??'—'} · {money(row.value.claimed_amount_minor,row.value.currency_code,locale)}</p></div><div><span className={`admin-status-pill${row.value.status==='open'?'':' is-good'}`}>{row.value.status==='open'?t.open:t.resolved}</span></div></summary>
        <div className="admin-reference-detail"><p>{t.dispute} · {t.by}: {row.value.owner_name??'—'} · {row.value.currency_code}</p><p>{row.value.reason}</p>
        {row.value.decision_reason&&<p>{row.value.decision_reason}</p>}{row.value.status==='open'&&<AdminActionForm compact rpc="admin_resolve_booking_dispute" args={{p_dispute_id:row.value.dispute_id}} reasonLabel={t.reason} reasonPlaceholder={t.reasonHint} errorText={t.error} loadingText={t.loading} amountLabel={t.amount} amountArgument="p_approved_amount_minor" amountDefault={row.value.claimed_amount_minor} amountCurrency={row.value.currency_code} amountScale={row.value.currency_code==='TRY'?100:1} amountStep={row.value.currency_code==='TRY'?'0.01':'1'} choices={[{label:t.owed,args:{p_outcome:'refund_owed'}},{label:t.notOwed,args:{p_outcome:'refund_not_owed'},amount:0,tone:'secondary'}]}/>}
        </div>
      </details>)}</div>}
    </section>:<section className="admin-workspace-card admin-support-section"><h2>{t.reviews}</h2>
      {reviewResult.error?<p role="status">{t.error}</p>:reviews.length===0?<p>{t.emptyReviews}</p>:<div className="admin-data-list">{reviews.map(review=><details className="admin-reference-record" key={review.review_id}>
        <summary className="admin-reference-summary"><div><strong>{review.venue_name}</strong></div><div><p>{'★'.repeat(review.rating)} {review.review_text}</p></div><div><span className={`admin-status-pill${review.visibility_status==='visible'?' is-good':' is-danger'}`}>{review.visibility_status==='visible'?t.visible:t.hidden}</span></div></summary>
        <div className="admin-reference-detail"><p>{t.by}: {review.customer_name} · {t.rating}: {review.rating}/5 · {new Intl.DateTimeFormat(locale,{dateStyle:'medium'}).format(new Date(review.created_at))}</p>
        {review.moderation_reason&&<p>{review.moderation_reason}</p>}
        <AdminActionForm compact rpc="admin_set_review_visibility" args={{p_review_id:review.review_id}} reasonLabel={t.reason} reasonPlaceholder={t.reasonHint} errorText={t.error} loadingText={t.loading} choices={[{label:review.visibility_status==='visible'?t.hide:t.show,args:{p_visible:review.visibility_status!=='visible'},tone:review.visibility_status==='visible'?'secondary':'primary'}]}/>
        </div>
      </details>)}</div>}
    </section>}
  </main>;
}
