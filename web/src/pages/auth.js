import { db, checked } from '../lib/supabase.js';

const label={login:'تسجيل الدخول',signup:'إنشاء حساب',reset:'استعادة كلمة المرور',new_password:'تعيين كلمة مرور جديدة'};
export const authView = step => `<div class="auth-layout"><div class="auth-brand"><img src="/assets/logo-ui.png" alt="هنيتك"/><h1>واش تحتاج؟ <span>هنيتك علينا.</span></h1><p>اطلب ما تحتاجه من أي محل، ومندوب محلي يتكفّل بالشراء والتوصيل.</p></div><div class="auth-card card"><span class="kicker">أهلاً بك في هنيتك</span><h2>${label[step]||label.login}</h2><p class="muted">${step==='signup'?'أنشئ حساب عميل ببريدك الإلكتروني. صلاحيات المندوب والإدارة لا تُمنح تلقائياً.':step==='reset'?'أرسل رابط استعادة كلمة المرور إلى بريدك.':step==='new_password'?'اكتب كلمة مرور جديدة لحسابك.':'استخدم بريدك الإلكتروني وكلمة المرور للدخول.'}</p>${step==='new_password'?`<form id="new-password"><label>كلمة المرور الجديدة<input name="password" type="password" minlength="8" autocomplete="new-password" required></label><button class="primary wide">حفظ كلمة المرور</button></form>`:step==='reset'?`<form id="reset-password"><label>البريد الإلكتروني<input name="email" type="email" autocomplete="email" required></label><button class="primary wide">أرسل رابط الاستعادة</button></form>`:`<form id="${step==='signup'?'sign-up':'sign-in'}"><label>البريد الإلكتروني<input name="email" type="email" autocomplete="email" required></label><label>كلمة المرور<input name="password" type="password" minlength="8" autocomplete="${step==='signup'?'new-password':'current-password'}" required></label><button class="primary wide">${label[step]||label.login}</button></form>`}<div class="auth-links">${step!=='login'?'<button class="ghost" data-action="auth-login">تسجيل الدخول</button>':''}${step!=='signup'?'<button class="ghost" data-action="auth-signup">إنشاء حساب</button>':''}${step!=='reset'&&step!=='new_password'?'<button class="ghost" data-action="auth-reset">نسيت كلمة المرور؟</button>':''}</div><div class="auth-note">لا ترسل كلمة المرور أو رابط الاستعادة إلى أي شخص. تحقق من عنوان الموقع قبل إدخال بياناتك.</div></div></div>`;
export async function signIn(email,password) {
 const {data,error}=await db.auth.signInWithPassword({email,password});
 if(error)throw error;
 return data;
}
export async function signUp(email,password) {
 const {data,error}=await db.auth.signUp({email,password,options:{emailRedirectTo:location.origin+'/'}});
 if(error)throw error;
 return data;
}
export async function recover(email) {
 const {data,error}=await db.auth.resetPasswordForEmail(email,{redirectTo:location.origin+'/?recovery=1'});
 if(error)throw error;
 return data;
}
export async function updatePassword(password) {
 if(password.length<8)throw new Error('كلمة المرور لا تقل عن 8 أحرف.');
 const {data,error}=await db.auth.updateUser({password});
 if(error)throw error;
 return data;
}
