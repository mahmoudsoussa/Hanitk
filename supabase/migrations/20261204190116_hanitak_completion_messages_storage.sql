create or replace function public.confirm_purchase(p_order_id uuid,p_actual integer,p_receipt_path text) returns void language plpgsql security definer set search_path='' as $$
declare v_order public.orders%rowtype;begin
 select * into v_order from public.orders where id=p_order_id for update;
 if v_order.courier_id is distinct from auth.uid() or not public.is_approved_courier() or v_order.status<>'purchasing' or p_actual not between 1 and v_order.budget_dzd or p_receipt_path is null or p_receipt_path not like p_order_id::text||'/%' or not exists(select 1 from storage.objects where bucket_id='hanitak-receipts' and name=p_receipt_path) then raise exception 'invalid purchase or receipt'; end if;
 insert into public.receipts(order_id,courier_id,actual_price_dzd,image_path) values(p_order_id,auth.uid(),p_actual,p_receipt_path);
 update public.orders set actual_price_dzd=p_actual,status='purchased',updated_at=now() where id=p_order_id;
 insert into public.order_events(order_id,actor_id,status) values(p_order_id,auth.uid(),'purchased');
end $$;
create or replace function public.confirm_receipt(p_order_id uuid) returns void language plpgsql security definer set search_path='' as $$
declare v_order public.orders%rowtype;begin
 select * into v_order from public.orders where id=p_order_id for update;
 if v_order.customer_id is distinct from auth.uid() or v_order.status not in ('delivering','awaiting_customer') then raise exception 'invalid receipt confirmation'; end if;
 update public.orders set status='delivered',received_at=now(),updated_at=now() where id=p_order_id;
 insert into public.order_events(order_id,actor_id,status) values(p_order_id,auth.uid(),'delivered');
end $$;
create or replace function public.cancel_order(p_order_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 update public.orders set status='cancelled',updated_at=now() where id=p_order_id and customer_id=auth.uid() and status='waiting';
 if not found then raise exception 'cannot cancel'; end if;
 insert into public.order_events(order_id,actor_id,status) values(p_order_id,auth.uid(),'cancelled');
end $$;
create or replace function public.rate_courier(p_order_id uuid,p_score smallint,p_comment text default '') returns void language plpgsql security definer set search_path='' as $$
declare v_order public.orders%rowtype;begin
 select * into v_order from public.orders where id=p_order_id;
 if v_order.customer_id is distinct from auth.uid() or v_order.status<>'delivered' or v_order.courier_id is null or p_score not between 1 and 5 or length(coalesce(p_comment,''))>300 then raise exception 'rating not allowed'; end if;
 insert into public.order_ratings(order_id,customer_id,courier_id,score,comment) values(p_order_id,auth.uid(),v_order.courier_id,p_score,coalesce(p_comment,''));
end $$;
create or replace function public.send_message(p_conversation_id uuid,p_body text) returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid;begin
 if not public.can_access_conversation(p_conversation_id) or length(trim(coalesce(p_body,''))) not between 1 and 500 then raise exception 'message not allowed'; end if;
 insert into public.messages(conversation_id,sender_id,body) values(p_conversation_id,auth.uid(),trim(p_body)) returning id into v_id;
 return v_id;
end $$;
create or replace function public.set_delivery_pricing(p_base integer,p_per_km integer) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() or p_base not between 0 and 10000 or p_per_km not between 0 and 10000 then raise exception 'not authorized'; end if;
 update public.delivery_pricing set active=false where active;
 insert into public.delivery_pricing(base_dzd,per_km_dzd,active) values(p_base,p_per_km,true);
end $$;
-- Default pricing is DEMO ONLY; must be reviewed by the business owner before live orders.
insert into public.delivery_pricing(base_dzd,per_km_dzd,active)
select 180,45,true where not exists(select 1 from public.delivery_pricing);
-- Remove PUBLIC's default EXECUTE on new SECURITY DEFINER functions.
revoke all on function public.confirm_purchase(uuid,integer,text),public.confirm_receipt(uuid),public.cancel_order(uuid),public.rate_courier(uuid,smallint,text),public.send_message(uuid,text),public.set_delivery_pricing(integer,integer) from public,anon;
grant execute on function public.confirm_purchase(uuid,integer,text),public.confirm_receipt(uuid),public.cancel_order(uuid),public.rate_courier(uuid,smallint,text),public.send_message(uuid,text),public.set_delivery_pricing(integer,integer) to authenticated;
-- Private receipt bucket. Only assigned courier uploads and only order parties download.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('hanitak-receipts','hanitak-receipts',false,1048576,array['image/png','image/jpeg','image/webp']) on conflict(id) do nothing;
create policy receipts_storage_upload on storage.objects for insert to authenticated with check(
 bucket_id='hanitak-receipts' and public.is_approved_courier() and exists(
 select 1 from public.orders o where o.id=(split_part(name,'/',1))::uuid and o.courier_id=auth.uid() and o.status='purchasing'));
create policy receipts_storage_read on storage.objects for select to authenticated using(
 bucket_id='hanitak-receipts' and public.can_access_order((split_part(name,'/',1))::uuid));
