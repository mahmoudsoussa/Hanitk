export const escapeHtml = value => String(value ?? '').replace(/[&<>"']/g, c => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;' })[c]);
export const dzd = value => `${new Intl.NumberFormat('fr-DZ', { maximumFractionDigits: 0 }).format(Number(value) || 0)} دج`;
export const shortId = id => id ? id.slice(0, 8).toUpperCase() : '';
export const stamp = value => value ? new Date(value).toLocaleString('ar-DZ', { dateStyle:'medium', timeStyle:'short' }) : '';
export const isImage = file => !!file && ['image/jpeg','image/png','image/webp'].includes(file.type) && file.size <= 1048576;
export const orderStatus = {
 waiting:'بانتظار مندوب', accepted:'تم قبول الطلب', purchasing:'المندوب يشتري', pending_approval:'بانتظار موافقة العميل',
 purchased:'تم الشراء', delivering:'جارٍ التوصيل', awaiting_customer:'بانتظار تأكيد الاستلام', delivered:'تم التسليم', cancelled:'ملغي'
};
export const photoPath = (orderId, file) => `${orderId}/${crypto.randomUUID()}.${file.type === 'image/png' ? 'png' : file.type === 'image/webp' ? 'webp' : 'jpg'}`;
