import { db, checked, call } from '../lib/supabase.js';
import { isImage, photoPath } from '../lib/format.js';

export const profile = userId => checked(db.from('profiles').select('id,role,display_name,phone,created_at').eq('id', userId).single());
export const orders = () => checked(db.from('orders').select('*').order('created_at', { ascending:false }));
export const order = id => checked(db.from('orders').select('*').eq('id', id).single());
export const opportunities = () => call('available_orders');
export const activePricing = () => checked(db.from('delivery_pricing').select('*').eq('active',true).single());
export const courierApplicants = () => checked(db.from('courier_profiles').select('user_id,status,vehicle_type,created_at').eq('status','pending'));
export const courierRequest = vehicle => call('request_courier',{ p_vehicle:vehicle });
export const approveCourier = userId => call('approve_courier',{ p_user_id:userId });
export const setPricing = (base, perKm) => call('set_delivery_pricing',{ p_base:base, p_per_km:perKm });
export const newOrder = input => call('create_order', {
  p_item:input.item, p_description:input.description || '', p_pickup:input.pickup, p_dropoff:input.dropoff,
  p_budget:Number(input.budget), p_distance:Number(input.distance)
});
export const acceptOrder = id => call('accept_order',{ p_order_id:id });
export const advanceOrder = (id,status) => call('advance_order',{ p_order_id:id,p_status:status });
export const requestPrice = (id, budget) => call('request_price_change',{ p_order_id:id,p_budget:Number(budget) });
export const decidePrice = (id, approve) => call('decide_price_change',{ p_order_id:id,p_approve:approve });
export const confirmPurchase = (id, actual, path) => call('confirm_purchase',{ p_order_id:id,p_actual:Number(actual),p_receipt_path:path });
export const confirmReceipt = id => call('confirm_receipt',{ p_order_id:id });
export const cancelOrder = id => call('cancel_order',{ p_order_id:id });
export const rateCourier = (id,score,comment) => call('rate_courier',{ p_order_id:id,p_score:Number(score),p_comment:comment || '' });
export const priceRequests = id => checked(db.from('price_change_requests').select('*').eq('order_id',id).order('created_at',{ascending:false}));
export const receipt = id => checked(db.from('receipts').select('*').eq('order_id',id).maybeSingle());
export const rating = id => checked(db.from('order_ratings').select('*').eq('order_id',id).maybeSingle());
export const events = id => checked(db.from('order_events').select('*').eq('order_id',id).order('created_at'));
export const conversations = () => checked(db.from('conversations').select('id,channel,order_id,created_at').order('created_at',{ascending:false}));
export const conversationMessages = id => checked(db.from('messages').select('id,sender_id,body,created_at').eq('conversation_id',id).order('created_at'));
export const sendMessage = (id,body) => call('send_message',{p_conversation_id:id,p_body:body});
export const signedImage = async (bucket,path) => path ? (await checked(db.storage.from(bucket).createSignedUrl(path,60))).signedUrl : '';

async function upload(bucket,orderId,file) {
 if (!isImage(file)) throw new Error('اختر صورة JPG أو PNG أو WebP بحجم لا يتجاوز 1 ميغابايت.');
 const path=photoPath(orderId,file);
 await checked(db.storage.from(bucket).upload(path,file,{contentType:file.type,upsert:false}));
 return path;
}
export async function uploadReceipt(id,file,actual) {
 const path=await upload('hanitak-receipts',id,file);
 await confirmPurchase(id,actual,path);
}
export async function uploadItem(id,file) {
 const path=await upload('hanitak-items',id,file);
 await call('attach_item_image',{p_order_id:id,p_path:path});
}
