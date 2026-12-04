import './styles.css';
import { db,call } from './lib/supabase.js';
import { escapeHtml as h,dzd,isImage } from './lib/format.js';
import * as api from './services/api.js';
import { authView,signIn,signUp,recover,updatePassword } from './pages/auth.js';
import * as pages from './pages/views.js';

const root=document.querySelector('#app');
let account=null,authStep=new URLSearchParams(location.search).has('recovery')?'new_password':'login',busy=false,pricing=null;
const names={dashboard:'الرئيسية',orders:'الطلبات',new:'طلب جديد',messages:'الرسائل',pricing:'التسعير',couriers:'المندوبون',wallet:'مكتملة',profile:'حسابي'};
const nav={customer:['dashboard','new','orders','messages','profile'],courier:['dashboard','orders','wallet','messages','profile'],admin:['dashboard','orders','couriers','messages','pricing','profile']};
function flash(text,error=false){document.querySelector('#notice')?.remove();const el=document.createElement('div');el.id='notice';el.className='notice '+(error?'error':'');el.textContent=text;document.body.append(el);setTimeout(()=>el.remove(),6000)}
function errorMessage(e){return e?.message||'حدث خطأ، حاول مجدداً.'}
function layout(content,section){const role=account.profile.role,links=nav[role];return `<div class="layout"><aside class="sidebar"><a href="#/dashboard" class="logo"><img src="/assets/logo-ui.png" alt="شعار هنيتك"></a><p class="sidebar-label">${role==='admin'?'لوحة الإدارة':role==='courier'?'مساحة المندوب':'تطبيق العميل'}</p><nav class="nav">${links.map(key=>`<a class="${section===key?'active':''}" href="#/${key}">${names[key]}</a>`).join('')}</nav><div class="sidebar-foot">${h(account.profile.display_name)}<br><span>${role==='admin'?'مدير':role==='courier'?'مندوب معتمد':'عميل'}</span></div></aside><div class="workspace"><header class="topbar"><div><img src="/assets/mark-ui.png" alt=""/><div><small>هنيتك / ${role==='admin'?'الإدارة':role==='courier'?'المندوب':'العميل'}</small><b>${names[section]||'تفاصيل الطلب'}</b></div></div><a href="#/profile" class="avatar" aria-label="حسابي">هـ</a></header><main class="main">${content}<footer>هنيتك · طلبك علينا · نسخة ربط أولية — ليست خدمة تجارية مفعّلة</footer></main></div><nav class="bottom-nav">${links.map(key=>`<a class="${section===key?'active':''}" href="#/${key}">${names[key]}</a>`).join('')}</nav></div>`}
async function getAccount(){const {data:{user},error}=await db.auth.getUser();if(error||!user)return null;const record=await api.profile(user.id);return {user,profile:record}}
async function render(){const path=location.hash.replace(/^#\/?/,'').split('/').filter(Boolean),section=path[0]||'dashboard';root.innerHTML='<div class="splash">جاري التحميل…</div>';
 try{
  account=await getAccount();
  if(authStep==='new_password'){root.innerHTML=authView(authStep);return}
  if(!account){root.innerHTML=authView(authStep);return}
  const role=account.profile.role;
  if(!nav[role]?.includes(section)&&section!=='order'){location.hash='#/dashboard';return}
  let content;
  switch(section){
   case 'dashboard':content=await pages.dashboard(role,account.profile.display_name);break;
   case 'orders':content=await pages.ordersPage(role);break;
   case 'new':content=await pages.newOrderPage();pricing=await api.activePricing();break;
   case 'order':if(!path[1])throw new Error('لم يتم تحديد الطلب.');content=await pages.orderDetail(path[1],role);break;
   case 'messages':content=await pages.messagesPage(path[1],role,account.user.id);break;
   case 'pricing':content=await pages.pricingPage();break;
   case 'couriers':content=await pages.couriersPage();break;
   case 'wallet':content=await pages.walletPage();break;
   case 'profile':content=await pages.profilePage(account.profile,account.user.email);break;
   default:location.hash='#/dashboard';return;
  }
  root.innerHTML=layout(content,section);
 }catch(e){root.innerHTML=account?layout(`<div class="empty card"><h2>تعذّر عرض الصفحة</h2><p>${h(errorMessage(e))}</p><button class="secondary" data-action="retry">حاول مجدداً</button></div>`,section):authView(authStep);flash(errorMessage(e),true)}
}
async function runAction(action,id){switch(action){
 case 'auth-login':authStep='login';return render();
 case 'auth-signup':authStep='signup';return render();
 case 'auth-reset':authStep='reset';return render();
 case 'signout':await db.auth.signOut();account=null;authStep='login';location.hash='#/dashboard';return render();
 case 'retry':return render();
 case 'accept':await api.acceptOrder(id);location.hash='#/orders';return render();
 case 'cancel':if(confirm('إلغاء الطلب قبل قبول المندوب؟'))await api.cancelOrder(id);break;
 case 'confirm':if(confirm('هل استلمت الغرض ودفعت المبلغ المستحق للمندوب؟'))await api.confirmReceipt(id);break;
 case 'start-purchase':await api.advanceOrder(id,'purchasing');break;
 case 'start-delivery':await api.advanceOrder(id,'delivering');break;
 case 'hand-over':await api.advanceOrder(id,'awaiting_customer');break;
 case 'approve-price':await api.decidePrice(id,true);break;
 case 'reject-price':await api.decidePrice(id,false);break;
 case 'approve-courier':if(confirm('هل تحققت من هوية المندوب وتريد اعتماده؟'))await api.approveCourier(id);break;
 case 'view-receipt':{const data=await api.receipt(id);if(!data)throw new Error('لا توجد فاتورة لهذا الطلب.');const url=await api.signedImage('hanitak-receipts',data.image_path);window.open(url,'_blank','noopener,noreferrer');return}
 case 'view-item':{const data=await api.order(id);if(!data?.item_image_path)throw new Error('لا توجد صورة لهذا الغرض.');const url=await api.signedImage('hanitak-items',data.item_image_path);window.open(url,'_blank','noopener,noreferrer');return}
 default:return;
 }flash('تم حفظ التغيير.');await render()}
document.addEventListener('click',async e=>{const target=e.target.closest('[data-action]');if(!target||busy)return;busy=true;target.disabled=true;try{await runAction(target.dataset.action,target.dataset.id)}catch(err){flash(errorMessage(err),true)}finally{busy=false;target.disabled=false}});
document.addEventListener('input',e=>{if(!e.target.closest('#new-order')||!pricing)return;const f=e.target.form,km=Number(f.elements.distance.value),budget=Number(f.elements.budget.value);const delivery=km>0?Math.round(pricing.base_dzd+km*pricing.per_km_dzd):0;document.querySelector('#fee-preview').textContent=km>0?dzd(delivery):'—';document.querySelector('#total-preview').textContent=budget>0?dzd(budget+delivery):'—'});
document.addEventListener('submit',async e=>{const form=e.target;if(!form.id||busy)return;e.preventDefault();const submit=form.querySelector('[type="submit"],button');busy=true;if(submit)submit.disabled=true;
 try{
  const f=new FormData(form);
  switch(form.id){
   case 'sign-in':await signIn(String(f.get('email')||'').trim(),String(f.get('password')||''));authStep='login';location.hash='#/dashboard';await render();return;
   case 'sign-up':{const password=String(f.get('password')||'');if(password.length<8)throw new Error('كلمة المرور لا تقل عن 8 أحرف.');const result=await signUp(String(f.get('email')||'').trim(),password);authStep='login';if(!result.session){await render();flash('تحقق من بريدك الإلكتروني لتأكيد الحساب قبل تسجيل الدخول.');return}location.hash='#/dashboard';await render();return;}
   case 'reset-password':await recover(String(f.get('email')||'').trim());authStep='login';await render();flash('إذا كان البريد مسجلاً، ستصلك رسالة لاستعادة الحساب.');return;
   case 'new-password':await updatePassword(String(f.get('password')||''));authStep='login';history.replaceState(null,'',location.pathname+'#/dashboard');await render();flash('تم تغيير كلمة المرور.');return;
   case 'new-order':{const item=String(f.get('item')||'').trim(),pickup=String(f.get('pickup')||'').trim(),dropoff=String(f.get('dropoff')||'').trim(),budget=Number(f.get('budget')),distance=Number(f.get('distance'));
    if(item.length<2||pickup.length<5||dropoff.length<5||!Number.isFinite(budget)||budget<1||budget>100000||!Number.isFinite(distance)||distance<.01||distance>200)throw new Error('أكمل بيانات الطلب والميزانية والمسافة بشكل صحيح.');
    const image=f.get('item_image');if(image?.size&&!isImage(image))throw new Error('الصورة غير صالحة أو تتجاوز 1 ميغابايت.');
    const id=await api.newOrder({item,description:String(f.get('description')||''),pickup,dropoff,budget,distance});
    if(image?.size){try{await api.uploadItem(id,image)}catch(err){flash('أُنشئ الطلب ولكن تعذّر رفع الصورة: '+errorMessage(err),true)}}
    location.hash='#/order/'+id;await render();return;}
   case 'complete-purchase':{const file=f.get('receipt'),actual=Number(f.get('actual'));if(!isImage(file))throw new Error('صورة الفاتورة مطلوبة وحجمها الأقصى 1 ميغابايت.');await api.uploadReceipt(form.dataset.id,file,actual);break;}
   case 'price-request':await api.requestPrice(form.dataset.id,Number(f.get('budget')));break;
   case 'rate-order':{const score=Number(f.get('score'));if(!Number.isInteger(score)||score<1||score>5)throw new Error('اختر من 1 إلى 5 نجوم.');await api.rateCourier(form.dataset.id,score,String(f.get('comment')||''));break;}
   case 'send-message':{const text=String(f.get('body')||'').trim();if(!text||text.length>500)throw new Error('الرسالة يجب أن تكون بين 1 و500 حرف.');await api.sendMessage(form.dataset.id,text);break;}
   case 'set-pricing':await api.setPricing(Number(f.get('base')),Number(f.get('perKm')));break;
   case 'courier-request':await api.courierRequest(String(f.get('vehicle')));break;
   case 'update-name':await call('update_my_name',{p_name:String(f.get('name')||'')});break;
   default:return;
  }
  flash('تم الحفظ بنجاح.');await render();
 }catch(err){flash(errorMessage(err),true)}finally{busy=false;if(submit)submit.disabled=false}
});
window.addEventListener('hashchange',render);
db.auth.onAuthStateChange((event,_session)=>{if(event==='PASSWORD_RECOVERY')authStep='new_password';setTimeout(render,0)});
render();
