import Link from 'next/link';
import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { MarkNotificationRead } from '../../../../../components/admin-action-form';

const copy={
  en:{title:'Notifications',description:'What needs a look.',empty:'You are all caught up.',error:'Notifications could not be loaded.',read:'Mark read',open:'Open',loading:'Saving…',booking:'Booking needs review',application:'A field application is waiting',subscription:'A subscription payment needs checking',refund:'A refund case is waiting',dispute:'A booking dispute is waiting',now:'Just now',today:'Today',yesterday:'Yesterday'},
  tr:{title:'Bildirimler',description:'Neler incelenmeli.',empty:'Bekleyen bildirim yok.',error:'Bildirimler yüklenemedi.',read:'Okundu olarak işaretle',open:'Aç',loading:'Kaydediliyor…',booking:'Rezervasyon incelenmeli',application:'Saha başvurusu bekliyor',subscription:'Abonelik ödemesi incelenmeli',refund:'İade vakası bekliyor',dispute:'Rezervasyon itirazı bekliyor',now:'Şimdi',today:'Bugün',yesterday:'Dün'},
  ar:{title:'الإشعارات',description:'ما يحتاج إلى مراجعة.',empty:'لا توجد إشعارات جديدة.',error:'تعذر تحميل الإشعارات.',read:'تحديد كمقروء',open:'فتح',loading:'جارٍ الحفظ…',booking:'حجز يحتاج إلى مراجعة',application:'طلب ملعب بانتظار المراجعة',subscription:'دفعة اشتراك تحتاج إلى تحقق',refund:'حالة استرداد بانتظار المراجعة',dispute:'نزاع حجز بانتظار المراجعة',now:'الآن',today:'اليوم',yesterday:'أمس'},
} as const;
type Notification={notification_id:string;category:string;event_type:string;entity_type:string;entity_id:string;title:string;detail:string;created_at:string;read_at:string|null};
function hrefFor(item:Notification,locale:string){if(item.category==='applications')return `/${locale}/admin/applications`;if(item.category==='bookings')return `/${locale}/admin/bookings`;if(item.category==='money')return `/${locale}/admin/money?tab=payments`;return `/${locale}/admin/support?tab=${item.entity_type==='booking_dispute'?'disputes':'refunds'}`}
function translatedTitle(item:Notification,t:typeof copy.en|typeof copy.tr|typeof copy.ar){if(item.event_type==='venue_application_submitted')return t.application;if(item.event_type==='subscription_payment_submitted')return t.subscription;if(item.event_type==='booking_receipt_submitted')return t.booking;if(item.event_type==='booking_dispute_opened')return t.dispute;return t.refund}
function relativeTime(value:string,locale:'en'|'tr'|'ar',t:typeof copy.en|typeof copy.tr|typeof copy.ar,now:Date){const date=new Date(value);const seconds=Math.max(0,Math.floor((now.getTime()-date.getTime())/1000));if(seconds<60)return t.now;if(seconds<3600)return new Intl.RelativeTimeFormat(locale,{numeric:'auto',style:'short'}).format(-Math.floor(seconds/60),'minute');const today=Date.UTC(now.getUTCFullYear(),now.getUTCMonth(),now.getUTCDate());const eventDay=Date.UTC(date.getUTCFullYear(),date.getUTCMonth(),date.getUTCDate());const days=Math.floor((today-eventDay)/86_400_000);if(days===0)return t.today;if(days===1)return t.yesterday;return new Intl.DateTimeFormat(locale,{month:'short',day:'numeric',timeZone:'UTC'}).format(date)}

export default async function AdminNotificationsPage({params}:{params:Promise<{locale:string}>}){
  const {locale:rawLocale}=await params;if(!isLocale(rawLocale))notFound();const locale=rawLocale as 'en'|'tr'|'ar';const t=copy[locale];
  const client=await createSupabaseServerClient();const {data,error}=await client.rpc('admin_list_notifications',{p_limit:200});const rows=(data??[]) as Notification[];const now=new Date();
  return <main className="shell admin-notifications-page" dir={locale==='ar'?'rtl':'ltr'}>
    <section className="admin-notification-list">
      {error?<p role="status">{t.error}</p>:rows.length===0?<p>{t.empty}</p>:<div className="admin-data-list">{rows.map(item=><details className="admin-reference-record" key={item.notification_id}>
        <summary className="admin-reference-summary admin-notification-summary">
          <div><strong>{translatedTitle(item,t)}</strong></div>
          <div><time dateTime={item.created_at}>{relativeTime(item.created_at,locale,t,now)}</time></div>
        </summary>
        <div className="admin-reference-detail">
          <p>{item.detail}</p>
          <div className="admin-notification-actions">
            {item.read_at?<span className="admin-status-pill is-good">✓</span>:<MarkNotificationRead id={item.notification_id} label={t.read} errorText={t.error} loadingText={t.loading}/>}
            <Link className="admin-inline-link" href={hrefFor(item,locale)}>{t.open}</Link>
          </div>
        </div>
      </details>)}</div>}
    </section>
  </main>;
}
