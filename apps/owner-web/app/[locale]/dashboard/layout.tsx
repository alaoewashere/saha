import type { ReactNode } from 'react';
import { redirect } from 'next/navigation';
import { createSupabaseServerClient } from '../../../lib/supabase/server';

export default async function OwnerDashboardGate({children,params}:{children:ReactNode;params:Promise<{locale:string}>}) {
  const {locale}=await params;const supabase=await createSupabaseServerClient();
  const {data:{user},error}=await supabase.auth.getUser();
  if(error||!user)redirect(`/${locale}/login`);
  const {data:active}=await supabase.rpc('touch_current_session');
  if(active!==true)redirect(`/${locale}/login?error=session_expired`);
  const {data:memberships,error:membershipError}=await supabase.from('venue_memberships')
    .select('venue_id,venues!inner(id)').eq('user_id',user.id).is('revoked_at',null).limit(1);
  if(membershipError)throw new Error('Owner venue access could not be verified');
  if(!memberships?.length)redirect(`/${locale}/onboarding`);
  return children;
}
