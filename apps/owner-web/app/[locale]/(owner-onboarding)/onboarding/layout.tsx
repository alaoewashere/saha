import type { ReactNode } from 'react';
import { notFound } from 'next/navigation';
import { isLocale } from '@saha/localization';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';
import './onboarding.css';
import { OnboardingShell } from './shell';

export default async function OwnerOnboardingLayout({children,params}:{children:ReactNode;params:Promise<{locale:string}>}) {
  const {locale}=await params;
  if(!isLocale(locale))notFound();
  const supabase=await createSupabaseServerClient();
  const {data:{user}}=await supabase.auth.getUser();
  return <OnboardingShell locale={locale} accountEmail={user?.email??user?.phone??'—'}>{children}</OnboardingShell>;
}
