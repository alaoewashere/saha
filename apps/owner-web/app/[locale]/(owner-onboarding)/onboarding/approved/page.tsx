import { notFound, redirect } from 'next/navigation';
import { isLocale } from '@saha/localization';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { completeOwnerApprovalCelebration } from '../actions';

const copy={en:{title:'Your field is approved',body:'Your venue has passed review. Continue to your owner dashboard to finish setup and prepare the field for publishing.',go:'Enter the owner dashboard'},tr:{title:'Sahanız onaylandı',body:'Başvurunuz incelemeden geçti. Kurulumu tamamlamak ve sahanızı yayına hazırlamak için işletmeci paneline geçin.',go:'İşletmeci paneline geç'},ar:{title:'تمت الموافقة على ملعبك',body:'اجتاز ملعبك المراجعة. انتقل إلى لوحة المالك لإكمال الإعداد وتجهيز الملعب للنشر.',go:'الانتقال إلى لوحة المالك'}} as const;

export default async function OwnerApprovedPage({params}:{params:Promise<{locale:string}>}) {
  const {locale:raw}=await params;if(!isLocale(raw))notFound();const locale=raw as keyof typeof copy;const supabase=await createSupabaseServerClient();
  const {data:{user}}=await supabase.auth.getUser();if(!user)redirect(`/${locale}/login`);
  const {data:active}=await supabase.rpc('touch_current_session');if(active!==true)redirect(`/${locale}/login?error=session_expired`);
  const [application,membership,profile]=await Promise.all([
    supabase.from('venue_applications').select('id').eq('applicant_user_id',user.id).eq('status','approved').limit(1).maybeSingle(),
    supabase.from('venue_memberships').select('id').eq('user_id',user.id).is('revoked_at',null).limit(1).maybeSingle(),
    supabase.from('profiles').select('approval_celebration_seen_at').eq('user_id',user.id).maybeSingle(),
  ]);
  if(!application.data||!membership.data)redirect(`/${locale}/onboarding/status`);
  if(profile.data?.approval_celebration_seen_at)redirect(`/${locale}/dashboard`);
  const t=copy[locale];return <main className="onb-approved" aria-labelledby="approved-title"><div className="onb-approved-check" aria-hidden="true"><svg viewBox="0 0 64 64"><path d="m15 33 11 11 24-26"/></svg></div><h1 id="approved-title">{t.title}</h1><p>{t.body}</p><form action={completeOwnerApprovalCelebration}><input type="hidden" name="locale" value={locale}/><button className="onb-continue" type="submit">{t.go}<span aria-hidden="true">{locale==='ar'?'←':'→'}</span></button></form></main>;
}
