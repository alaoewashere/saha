import { chromium } from '@playwright/test';
const browser=await chromium.launch({headless:true});
let failures=[];
const viewports=[{width:360,height:844},{width:390,height:844},{width:768,height:1024},{width:1440,height:900}];
for(const locale of ['en','ar','tr']) for(const screen of ['home','bookings','payments','field','money','more']) for(const viewport of viewports) {
 const page=await browser.newPage({viewport,deviceScaleFactor:1});
 await page.goto(`http://127.0.0.1:3000/preview/${locale}?screen=${screen}`,{waitUntil:'networkidle'});
 const result=await page.evaluate(()=>{
  const rect=(selector)=>document.querySelector(selector)?.getBoundingClientRect();
  const font=(selector)=>{const node=document.querySelector(selector);return node?getComputedStyle(node).fontSize:null};
  const nav=rect('.owner-new-nav');
  return {scroll:Math.max(document.documentElement.scrollWidth,document.body.scrollWidth),client:document.documentElement.clientWidth,
   nav,badge:document.querySelector('.owner-new-nav-count')?.textContent?.trim(),homeX:rect('.owner-new-nav-item')?.x,
   moreX:document.querySelectorAll('.owner-new-nav-item')[5]?.getBoundingClientRect().x,dir:document.querySelector('.owner-new-shell')?.getAttribute('dir'),
   old:/Coming soon|Booking management|Field overview|Recent bookings|Pending receipt reviews/i.test(document.body.innerText),
   hour:font('.owner-ref-hour b'),status:font('.owner-ref-hour > span:nth-child(2)'),hint:font('.owner-ref-hour > span:last-child'),navLabel:font('.owner-new-nav-item span')};
 });
 const bad=result.scroll>viewport.width||result.old||result.badge!=='2'||(locale==='ar'&&result.dir!=='rtl')||
  (locale==='ar'&&viewport.width<=820&&result.homeX<=result.moreX)||
  (locale==='ar'&&viewport.width>820&&result.nav.x<viewport.width/2)||
  (viewport.width<=820&&result.navLabel!=='13px')||
  (screen==='bookings'&&(result.hour!=='21px'||result.status!=='19px'||result.hint!=='19px'));
 if(bad) failures.push({locale,screen,viewport,result});
 await page.close();
}
await browser.close();
if(failures.length){console.error(JSON.stringify(failures,null,2));process.exitCode=1}else console.log('72 seeded preview views: no horizontal scroll at 360/390/768/1440px, no owner legacy wording, payment badge works, Arabic RTL nav placement passes, booking labels are 21/19/19px, mobile nav labels are 13px');
