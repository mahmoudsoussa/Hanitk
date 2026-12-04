-- No user can choose their initial role through untrusted sign-up metadata.
create or replace function public.on_auth_user_created() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.profiles(id,phone) values(new.id,new.phone);
 return new;
end $$;
drop trigger if exists on_hanitak_auth_user_created on auth.users;
create trigger on_hanitak_auth_user_created after insert on auth.users for each row execute function public.on_auth_user_created();
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.profiles where id=auth.uid() and role='admin')
$$;
create or replace function public.is_approved_courier() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.profiles p join public.courier_profiles c on c.user_id=p.id where p.id=auth.uid() and p.role='courier' and c.status='approved')
$$;
create or replace function public.can_access_order(p_order_id uuid) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_admin() or exists(select 1 from public.orders where id=p_order_id and (customer_id=auth.uid() or courier_id=auth.uid()))
$$;
create or replace function public.can_access_conversation(p_id uuid) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_admin() or exists(
 select 1 from public.conversations c join public.orders o on o.id=c.order_id
 where c.id=p_id and ((c.channel='customer' and o.customer_id=auth.uid()) or (c.channel='courier' and o.courier_id=auth.uid())))
$$;
revoke all on function public.on_auth_user_created() from public,anon,authenticated;
revoke all on function public.is_admin() from public,anon;
revoke all on function public.is_approved_courier() from public,anon;
revoke all on function public.can_access_order(uuid) from public,anon;
revoke all on function public.can_access_conversation(uuid) from public,anon;
grant execute on function public.is_admin(),public.is_approved_courier(),public.can_access_order(uuid),public.can_access_conversation(uuid) to authenticated;

alter table public.profiles enable row level security;
alter table public.courier_profiles enable row level security;
alter table public.delivery_pricing enable row level security;
alter table public.orders enable row level security;
alter table public.order_events enable row level security;
alter table public.price_change_requests enable row level security;
alter table public.receipts enable row level security;
alter table public.order_ratings enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.courier_ledger_entries enable row level security;
-- Read-only grants; write operations are allowed only via the functions defined below.
revoke all on all tables in schema public from anon, authenticated;
grant select on public.profiles,public.courier_profiles,public.delivery_pricing,public.orders,public.order_events,public.price_change_requests,public.receipts,public.order_ratings,public.conversations,public.messages,public.courier_ledger_entries to authenticated;
create policy profiles_read on public.profiles for select to authenticated using(id=auth.uid() or public.is_admin());
create policy courier_read on public.courier_profiles for select to authenticated using(user_id=auth.uid() or public.is_admin());
create policy pricing_read on public.delivery_pricing for select to authenticated using(active or public.is_admin());
create policy orders_read on public.orders for select to authenticated using(public.can_access_order(id));
create policy events_read on public.order_events for select to authenticated using(public.can_access_order(order_id));
create policy price_requests_read on public.price_change_requests for select to authenticated using(public.can_access_order(order_id));
create policy receipts_read on public.receipts for select to authenticated using(public.can_access_order(order_id));
create policy ratings_read on public.order_ratings for select to authenticated using(public.can_access_order(order_id));
create policy conversations_read on public.conversations for select to authenticated using(public.can_access_conversation(id));
create policy messages_read on public.messages for select to authenticated using(public.can_access_conversation(conversation_id));
create policy ledger_read on public.courier_ledger_entries for select to authenticated using(public.is_admin() or courier_id=auth.uid());

