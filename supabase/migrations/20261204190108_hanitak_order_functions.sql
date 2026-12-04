create or replace function public.update_my_name(p_name text) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or length(trim(p_name)) not between 2 and 80 then raise exception 'invalid name'; end if;
 update public.profiles set display_name=trim(p_name) where id=auth.uid();
end $$;
create or replace function public.request_courier(p_vehicle text) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or p_vehicle not in ('bike','motorbike','car','walking') then raise exception 'invalid request'; end if;
 if not exists(select 1 from public.profiles where id=auth.uid() and role='customer') then raise exception 'customer account required'; end if;
 insert into public.courier_profiles(user_id,vehicle_type) values(auth.uid(),p_vehicle) on conflict(user_id) do nothing;
end $$;
create or replace function public.approve_courier(p_user_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() then raise exception 'not authorized'; end if;
 update public.courier_profiles set status='approved',reviewed_at=now() where user_id=p_user_id and status='pending';
 if not found then raise exception 'no pending courier'; end if;
 update public.profiles set role='courier' where id=p_user_id and role='customer';
end $$;
create or replace function public.create_order(p_item text,p_description text,p_pickup text,p_dropoff text,p_budget integer,p_distance numeric)
 returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid;v_base integer;v_per integer;begin
 if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and role='customer') then raise exception 'customer required'; end if;
 if length(trim(coalesce(p_item,''))) not between 2 and 120 or length(trim(coalesce(p_pickup,''))) not between 5 and 300 or length(trim(coalesce(p_dropoff,''))) not between 5 and 300 or length(coalesce(p_description,''))>1000 or p_budget not between 1 and 100000 or p_distance not between 0.01 and 200 then raise exception 'invalid order'; end if;
 select base_dzd,per_km_dzd into v_base,v_per from public.delivery_pricing where active=true;
 if v_base is null then raise exception 'delivery pricing unavailable'; end if;
 insert into public.orders(customer_id,item_name,description,pickup_address,dropoff_address,budget_dzd,distance_km,delivery_fee_dzd)
 values(auth.uid(),trim(p_item),coalesce(p_description,''),trim(p_pickup),trim(p_dropoff),p_budget,p_distance,round(v_base+p_distance*v_per)) returning id into v_id;
 insert into public.order_events(order_id,actor_id,status) values(v_id,auth.uid(),'waiting');
 insert into public.conversations(order_id,channel) values(v_id,'customer');
 return v_id;
end $$;
-- Redacted opportunities: customer identity and delivery address are not sent before acceptance.
create or replace function public.available_orders() returns table(id uuid,item_name text,pickup_address text,budget_dzd integer,delivery_fee_dzd integer,distance_km numeric,created_at timestamptz)
 language plpgsql security definer set search_path='' as $$
begin
 if not public.is_approved_courier() then raise exception 'approved courier required'; end if;
 return query select o.id,o.item_name,o.pickup_address,o.budget_dzd,o.delivery_fee_dzd,o.distance_km,o.created_at from public.orders o where o.status='waiting' order by o.created_at limit 50;
end $$;
create or replace function public.accept_order(p_order_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.is_approved_courier() then raise exception 'approved courier required'; end if;
 update public.orders set courier_id=auth.uid(),status='accepted',updated_at=now() where id=p_order_id and status='waiting' and courier_id is null;
 if not found then raise exception 'order unavailable'; end if;
 insert into public.order_events(order_id,actor_id,status) values(p_order_id,auth.uid(),'accepted');
 insert into public.conversations(order_id,channel) values(p_order_id,'courier');
end $$;
create or replace function public.advance_order(p_order_id uuid,p_status text) returns void language plpgsql security definer set search_path='' as $$
declare v_old text;v_courier uuid;begin
 select status,courier_id into v_old,v_courier from public.orders where id=p_order_id for update;
 if v_old is null or v_courier is distinct from auth.uid() or not public.is_approved_courier() then raise exception 'not authorized'; end if;
 if not ((v_old='accepted' and p_status='purchasing') or (v_old='purchased' and p_status='delivering') or (v_old='delivering' and p_status='awaiting_customer')) then raise exception 'invalid transition'; end if;
 update public.orders set status=p_status,updated_at=now() where id=p_order_id;
 insert into public.order_events(order_id,actor_id,status) values(p_order_id,auth.uid(),p_status);
end $$;
create or replace function public.request_price_change(p_order_id uuid,p_budget integer) returns void language plpgsql security definer set search_path='' as $$
declare v_order public.orders%rowtype;begin
 select * into v_order from public.orders where id=p_order_id for update;
 if v_order.courier_id is distinct from auth.uid() or not public.is_approved_courier() or v_order.status<>'purchasing' or p_budget<=v_order.budget_dzd or p_budget>100000 then raise exception 'invalid price request'; end if;
 insert into public.price_change_requests(order_id,courier_id,proposed_budget_dzd) values(p_order_id,auth.uid(),p_budget);
 update public.orders set status='pending_approval',updated_at=now() where id=p_order_id;
 insert into public.order_events(order_id,actor_id,status) values(p_order_id,auth.uid(),'pending_approval');
end $$;
create or replace function public.decide_price_change(p_order_id uuid,p_approve boolean) returns void language plpgsql security definer set search_path='' as $$
declare v_order public.orders%rowtype;v_request public.price_change_requests%rowtype;begin
 select * into v_order from public.orders where id=p_order_id for update;
 if v_order.customer_id is distinct from auth.uid() or v_order.status<>'pending_approval' then raise exception 'not authorized'; end if;
 select * into v_request from public.price_change_requests where order_id=p_order_id and status='pending' for update;
 if v_request.id is null then raise exception 'request unavailable'; end if;
 update public.price_change_requests set status=case when p_approve then 'approved' else 'rejected' end,decided_at=now() where id=v_request.id;
 update public.orders set budget_dzd=case when p_approve then v_request.proposed_budget_dzd else budget_dzd end,status='purchasing',updated_at=now() where id=p_order_id;
 insert into public.order_events(order_id,actor_id,status,note) values(p_order_id,auth.uid(),'purchasing',case when p_approve then 'budget approved' else 'budget rejected' end);
end $$;

revoke all on function public.update_my_name(text),public.request_courier(text),public.approve_courier(uuid),public.create_order(text,text,text,text,integer,numeric),public.available_orders(),public.accept_order(uuid),public.advance_order(uuid,text),public.request_price_change(uuid,integer),public.decide_price_change(uuid,boolean) from public,anon;
grant execute on function public.update_my_name(text),public.request_courier(text),public.approve_courier(uuid),public.create_order(text,text,text,text,integer,numeric),public.available_orders(),public.accept_order(uuid),public.advance_order(uuid,text),public.request_price_change(uuid,integer),public.decide_price_change(uuid,boolean) to authenticated;
