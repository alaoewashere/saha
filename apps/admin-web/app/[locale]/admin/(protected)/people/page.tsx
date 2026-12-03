import Link from 'next/link';
import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { redirect } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { AdminActionForm } from '../../../../../components/admin-action-form';

const copy={
  en:{owners:'Owners',customers:'Customers',ownerBody:'Review owner accounts, verified identity details, and field memberships.',open:'Open owners',empty:'No customers found.',search:'Search email or name',submit:'Search',reason:'Reason (required)',reasonHint:'Add a short account safety reason.',suspend:'Suspend account',unsuspend:'Restore account',active:'Active',suspended:'Suspended',bookings:'games',email:'Email',created:'Joined',error:'This action could not be saved.',loading:'Saving…'},
  tr:{owners:'Saha sahipleri',customers:'Müşteriler',ownerBody:'Saha sahibi hesaplarını, doğrulanmış kimlik bilgilerini ve saha üyeliklerini inceleyin.',open:'Sahipleri aç',empty:'Müşteri bulunamadı.',search:'E-posta veya ad ara',submit:'Ara',reason:'Neden? (zorunlu)',reasonHint:'Hesap güvenliği için kısa bir neden yazın.',suspend:'Hesabı askıya al',unsuspend:'Hesabı yeniden aç',active:'Etkin',suspended:'Askıda',bookings:'maç',email:'E-posta',created:'Katılım',error:'İşlem kaydedilemedi.',loading:'Kaydediliyor…'},
  ar:{owners:'أصحاب الملاعب',customers:'العملاء',ownerBody:'راجع حسابات أصحاب الملاعب وبيانات الهوية الموثقة وعضويات الملاعب.',open:'عرض أصحاب الملاعب',empty:'لم يتم العثور على عملاء.',search:'ابحث بالبريد أو الاسم',submit:'بحث',reason:'السبب (مطلوب)',reasonHint:'أضف سببًا موجزًا لحماية الحساب.',suspend:'تعليق الحساب',unsuspend:'إعادة تفعيل الحساب',active:'نشط',suspended:'معلق',bookings:'مباريات',email:'البريد الإلكتروني',created:'تاريخ الانضمام',error:'تعذر حفظ الإجراء.',loading:'جارٍ الحفظ…'},
} as const;
type Customer={customer_id:string;email:string|null;display_name:string;created_at:string;booking_count:number|string;is_suspended:boolean;suspension_reason:string|null};

export default async function AdminPeoplePage({params,searchParams}:{params:Promise<{locale:string}>;searchParams:Promise<{tab?:string;q?:string}>}){
  const {locale:rawLocale}=await params;if(!isLocale(rawLocale))notFound();const locale=rawLocale as 'en'|'tr'|'ar';const t=copy[locale];
  const query=await searchParams;const customersSelected=query.tab==='customers';const q=(query.q??'').trim();
  if (!customersSelected) redirect(`/${locale}/admin/owners`);
  const client=await createSupabaseServerClient();
  const result=customersSelected?await client.rpc('admin_list_customers',{p_search:q||null,p_limit:200}):{data:[],error:null};
  const customers=(result.data??[]) as Customer[];
  return <main className="shell admin-people-page" dir={locale==='ar'?'rtl':'ltr'}>
    <div className="admin-workspace-tabs" role="tablist" aria-label={t.customers}>
      <Link href={`/${locale}/admin/people?tab=owners`} className={!customersSelected?'is-active':''} role="tab" aria-selected={!customersSelected}>{t.owners}</Link>
      <Link href={`/${locale}/admin/people?tab=customers`} className={customersSelected?'is-active':''} role="tab" aria-selected={customersSelected}>{t.customers}</Link>
    </div>
    <section className="admin-workspace-card"><h2>{t.customers}</h2>
      <form className="admin-search-form" action={`/${locale}/admin/people`} method="get">
        <input type="hidden" name="tab" value="customers"/><input name="q" defaultValue={q} placeholder={t.search} aria-label={t.search}/><button className="admin-secondary-action" type="submit">{t.submit}</button>
      </form>
      {result.error?<p role="status">{t.error}</p>:customers.length===0?<p>{t.empty}</p>:<div className="admin-data-list">
        {customers.map(customer=><details className="admin-reference-record" key={customer.customer_id}>
          <summary className="admin-reference-summary">
            <div><strong>{customer.display_name}</strong></div>
            <div><p>{customer.booking_count} {t.bookings}</p></div>
            <div><span className={`admin-status-pill${customer.is_suspended?' is-danger':' is-good'}`}>{customer.is_suspended?t.suspended:t.active}</span></div>
          </summary>
          <div className="admin-reference-detail">
            {customer.email && <p>{t.email}: {customer.email}</p>}
            <p>{t.created}: {new Intl.DateTimeFormat(locale,{dateStyle:'medium'}).format(new Date(customer.created_at))}</p>
            {customer.suspension_reason && <p>{t.reason}: {customer.suspension_reason}</p>}
            <AdminActionForm compact rpc="admin_set_customer_suspension" args={{p_customer_id:customer.customer_id,p_suspend:!customer.is_suspended}}
              reasonLabel={t.reason} reasonPlaceholder={t.reasonHint} errorText={t.error} loadingText={t.loading}
              choices={[{label:customer.is_suspended?t.unsuspend:t.suspend,args:{},tone:customer.is_suspended?'primary':'secondary'}]}/>
          </div>
        </details>)}
      </div>}
    </section>
  </main>;
}
