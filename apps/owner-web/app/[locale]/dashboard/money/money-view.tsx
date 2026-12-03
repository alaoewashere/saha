'use client';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useRef, useState } from 'react';
import { createSupabaseBrowserClient } from '../../../../lib/supabase/browser';
import { refText } from '../reference-text';
import { submitSubscriptionProof } from './actions';

type Subscription = { venue_id:string; monthly_price_minor:number; currency_code:string; lifecycle_status:string; term_end_at:string|null; grace_ends_at:string|null };
type Destination = { configured:boolean; account_holder_name:string|null; bank_name:string|null; iban:string|null; currency_code:string };
type Proof = { proof_id:string; status:string; expected_amount_minor:number; currency_code:string; decision_reason:string|null; created_at:string; amount_mismatch_flagged:boolean };

export function MoneyView({ locale, range, currency, currencies, days, subscription, destination, proofs, now, error }: { locale:'en'|'tr'|'ar'; range:'week'|'month'; currency:string; currencies:string[]; days:[string,number][]; subscription:Subscription|null; destination:Destination|null; proofs:Proof[]; now:number; error:boolean }) {
  const router=useRouter(); const t=(s:string)=>refText(locale,s); const fileInput=useRef<HTMLInputElement>(null);
  const [busy,setBusy]=useState(false); const [message,setMessage]=useState('');
  const total=days.reduce((sum,[,value])=>sum+value,0); const max=Math.max(1,...days.map(([,value])=>value));
  const money=(n:number,c=currency)=>`${c} ${((c==='TRY'?n/100:n)).toLocaleString(locale==='en'?'en-US':locale)}`;
  const remaining=subscription?.term_end_at?Math.max(0,Math.ceil((new Date(subscription.term_end_at).getTime()-now)/86400000)):0;
  const latestProof=proofs[0];
  async function uploadProof(file?:File) {
    if(!file||!subscription||busy||!destination?.configured)return;
    const extension=file.name.toLowerCase().split('.').pop();
    const allowed=(extension==='jpg'&&file.type==='image/jpeg')||(extension==='png'&&file.type==='image/png')||(extension==='pdf'&&file.type==='application/pdf');
    if(!allowed||file.size>10*1024*1024){setMessage(t('Choose a JPEG, PNG or PDF under 10 MB.'));return;}
    setBusy(true);setMessage('');let path='';
    try {
      const supabase=createSupabaseBrowserClient(); const {data:{user}}=await supabase.auth.getUser();
      if(!user)throw new Error('session_expired');
      path=`${subscription.venue_id}/${crypto.randomUUID()}.${extension}`;
      const {error:uploadError}=await supabase.storage.from('subscription-proofs').upload(path,file,{contentType:file.type,upsert:false});
      if(uploadError)throw uploadError;
      const {data:{session}}=await supabase.auth.getSession();
      const scan=await fetch('/api/media/scan-subscription-proof',{method:'POST',headers:{Authorization:`Bearer ${session?.access_token??''}`,'Content-Type':'application/json'},body:JSON.stringify({venueId:subscription.venue_id,storagePath:path})});
      if(!scan.ok)throw new Error('proof_scan_failed');
      const result=await submitSubscriptionProof(subscription.venue_id,path,Number(subscription.monthly_price_minor));
      if(result.error)throw new Error(result.error);
      setMessage(t('Payment proof sent to SAHA for review.'));router.refresh();
    } catch(cause) {
      if(path)await createSupabaseBrowserClient().storage.from('subscription-proofs').remove([path]);
      setMessage(cause instanceof Error&&cause.message==='proof_scan_failed'?t('The proof could not be verified. Please choose another file.'):t('Payment proof could not be sent.'));
    } finally {setBusy(false);}
  }
  return <main className="owner-ref-page owner-new-page-enter">
    <header className="owner-ref-header"><h1>{t('Money')}</h1><p>{t('Payments you confirmed.')}</p></header>
    {error?<div className="owner-ref-state" role="alert">{locale==='en'?'Could not load money.':locale==='tr'?'Para bilgileri yüklenemedi.':'تعذّر تحميل الأموال.'}<button onClick={()=>router.refresh()}>{t('Back')}</button></div>:<>
      <div className="owner-ref-buttons owner-ref-switch"><Link className={`owner-ref-chip${range==='week'?' selected':''}`} href="?range=week">{t('This week')}</Link><Link className={`owner-ref-chip${range==='month'?' selected':''}`} href="?range=month">{locale==='en'?'This month':locale==='tr'?'Bu ay':'هذا الشهر'}</Link>{currencies.length>1&&currencies.map(code=><Link key={code} className={`owner-ref-chip${currency===code?' selected':''}`} href={`?range=${range}&currency=${code}`}>{code}</Link>)}</div>
      <section className="owner-ref-card"><h3>{range==='week'?t('This week'):locale==='en'?'This month':locale==='tr'?'Bu ay':'هذا الشهر'}</h3><strong className="owner-ref-number">{money(total)}</strong>{total===0&&<p className="owner-ref-muted">{locale==='en'?'No confirmed payments in this period.':locale==='tr'?'Bu dönemde onaylanan ödeme yok.':'لا توجد دفعات مؤكدة في هذه الفترة.'}</p>}<div className="owner-ref-bars">{days.map(([day,value],index)=><div key={day} title={`${day}: ${money(value)}`} style={{height:`${Math.max(4,value/max*100)}%`,animationDelay:`${index*45}ms`}}/>)}</div><div className="owner-ref-bar-labels">{days.filter((_,i)=>range==='week'||i%5===0).map(([day])=><span key={day}>{new Intl.DateTimeFormat(locale,{weekday:range==='week'?'short':undefined,day:range==='month'?'numeric':undefined,timeZone:'UTC'}).format(new Date(`${day}T12:00:00Z`))}</span>)}</div></section>
      <h2>{t('Your subscription')}</h2>{subscription?<section className="owner-ref-card"><strong className="owner-ref-number">{money(subscription.monthly_price_minor,subscription.currency_code)}</strong> {t('a month')}<p className="owner-ref-warning">{subscription.lifecycle_status==='trial_active'?`${locale==='en'?'Free trial':locale==='tr'?'Ücretsiz deneme':'تجربة مجانية'} · ${remaining} ${locale==='en'?'days left':locale==='tr'?'gün kaldı':'أيام متبقية'}`:subscription.lifecycle_status.replaceAll('_',' ')}</p><p className="owner-ref-muted">{t('If it ends, you have 3 more days to pay.')}</p>
        {destination?.configured?<div className="owner-ref-field-row"><h3>{t('Bank transfer to SAHA')}</h3><p><b>{destination.account_holder_name}</b><br/>{destination.bank_name}<br/><span dir="ltr">{destination.iban}</span><br/>{money(subscription.monthly_price_minor,subscription.currency_code)}</p>{latestProof?.status==='pending'?<p role="status">{t('Payment proof is waiting for review.')}</p>:<><button className="owner-ref-go" disabled={busy||subscription.lifecycle_status==='archived'||subscription.lifecycle_status==='pending_activation'} onClick={()=>fileInput.current?.click()}>{busy?t('Sending…'):t('Pay for next month')}</button><input ref={fileInput} type="file" accept="image/jpeg,image/png,application/pdf,.jpg,.png,.pdf" hidden onChange={event=>{void uploadProof(event.currentTarget.files?.[0]);event.currentTarget.value='';}}/></>}{latestProof&&latestProof.status!=='pending'&&<p className={latestProof.amount_mismatch_flagged?'owner-ref-warning':'owner-ref-muted'}>{t(latestProof.status==='accepted'?'Payment confirmed':latestProof.amount_mismatch_flagged?'Verified amount differs from the subscription price':'Payment proof was not accepted')}{latestProof.decision_reason?`: ${latestProof.decision_reason}`:''}</p>}</div>:<p className="owner-ref-muted">{t('SAHA bank transfer details are not configured for this market yet.')}</p>}
      </section>:<div className="owner-ref-state">{locale==='en'?'No subscription data available.':locale==='tr'?'Abonelik verisi yok.':'لا توجد بيانات اشتراك.'}</div>}
      {message&&<p role="status" className="owner-ref-muted">{message}</p>}
    </>}
  </main>;
}
