-- Hanitak / initial schema. New project only; no existing user data is dropped.
-- Run ONCE via Supabase migrations. No test customers are seeded in production.
create extension if not exists pgcrypto;
create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null default 'مستخدم هنيتك' check(length(display_name) between 2 and 80),
 role text not null default 'customer' check(role in ('customer','courier','admin')),
 phone text,
 created_at timestamptz not null default now()
);
create table if not exists public.courier_profiles (
 user_id uuid primary key references public.profiles(id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','approved','suspended','rejected')),
 vehicle_type text check(vehicle_type in ('bike','motorbike','car','walking')),
 reviewed_at timestamptz,
 created_at timestamptz not null default now()
);
create table if not exists public.delivery_pricing (
 id bigint generated always as identity primary key,
 base_dzd integer not null check(base_dzd>=0),
 per_km_dzd integer not null check(per_km_dzd>=0),
 active boolean not null default false,
 created_at timestamptz not null default now()
);
create unique index if not exists one_active_pricing on public.delivery_pricing(active) where active;
create table if not exists public.orders (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references public.profiles(id),
 courier_id uuid references public.profiles(id),
 item_name text not null check(length(trim(item_name)) between 2 and 120),
 description text not null default '' check(length(description)<=1000),
 pickup_address text not null check(length(trim(pickup_address)) between 5 and 300),
 dropoff_address text not null check(length(trim(dropoff_address)) between 5 and 300),
 budget_dzd integer not null check(budget_dzd>0 and budget_dzd<=100000),
 distance_km numeric(8,2) not null check(distance_km>0 and distance_km<=200),
 delivery_fee_dzd integer not null check(delivery_fee_dzd>=0),
 actual_price_dzd integer check(actual_price_dzd>0),
 status text not null default 'waiting' check(status in ('waiting','accepted','purchasing','pending_approval','purchased','delivering','awaiting_customer','delivered','cancelled')),
 item_image_path text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 received_at timestamptz,
 constraint actual_within_budget check(actual_price_dzd is null or actual_price_dzd<=budget_dzd),
 constraint courier_for_accepted check(status in ('waiting','cancelled') or courier_id is not null)
);
create index if not exists orders_customer_created on public.orders(customer_id,created_at desc);
create index if not exists orders_courier_created on public.orders(courier_id,created_at desc) where courier_id is not null;
create index if not exists orders_waiting on public.orders(created_at) where status='waiting';
create table if not exists public.order_events (
 id bigint generated always as identity primary key,
 order_id uuid not null references public.orders(id) on delete cascade,
 actor_id uuid references public.profiles(id),
 status text not null,
 note text check(length(note)<=500),
 created_at timestamptz not null default now()
);
create index if not exists order_events_order on public.order_events(order_id,created_at);
create table if not exists public.price_change_requests (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id) on delete cascade,
 courier_id uuid not null references public.profiles(id),
 proposed_budget_dzd integer not null check(proposed_budget_dzd>0 and proposed_budget_dzd<=100000),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 created_at timestamptz not null default now(),
 decided_at timestamptz
);
create unique index if not exists one_pending_price_request on public.price_change_requests(order_id) where status='pending';
create table if not exists public.receipts (
 order_id uuid primary key references public.orders(id) on delete cascade,
 courier_id uuid not null references public.profiles(id),
 actual_price_dzd integer not null check(actual_price_dzd>0),
 image_path text not null check(length(image_path)>0),
 created_at timestamptz not null default now()
);
create table if not exists public.order_ratings (
 order_id uuid primary key references public.orders(id) on delete cascade,
 customer_id uuid not null references public.profiles(id),
 courier_id uuid not null references public.profiles(id),
 score smallint not null check(score between 1 and 5),
 comment text not null default '' check(length(comment)<=300),
 created_at timestamptz not null default now()
);
create index if not exists ratings_courier on public.order_ratings(courier_id,created_at desc);
create table if not exists public.conversations (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id) on delete cascade,
 channel text not null check(channel in ('customer','courier')),
 created_at timestamptz not null default now(),
 unique(order_id,channel)
);
create table if not exists public.messages (
 id uuid primary key default gen_random_uuid(),
 conversation_id uuid not null references public.conversations(id) on delete cascade,
 sender_id uuid not null references public.profiles(id),
 body text not null check(length(trim(body)) between 1 and 500),
 created_at timestamptz not null default now()
);
create index if not exists messages_conversation_created on public.messages(conversation_id,created_at);
-- Ledger is admin-only until contractual fee, cash custody and reconciliation rules are approved.
create table if not exists public.courier_ledger_entries (
 id uuid primary key default gen_random_uuid(),
 courier_id uuid not null references public.profiles(id),
 order_id uuid references public.orders(id),
 entry_type text not null check(entry_type in ('delivery_fee','platform_commission','cash_adjustment')),
 amount_dzd integer not null check(amount_dzd<>0),
 note text not null default '' check(length(note)<=500),
 created_at timestamptz not null default now()
);
create index if not exists ledger_courier_created on public.courier_ledger_entries(courier_id,created_at desc);

