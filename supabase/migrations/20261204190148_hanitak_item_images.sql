-- Store customer photos privately; the object must belong to an existing waiting order.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('hanitak-items','hanitak-items',false,1048576,array['image/png','image/jpeg','image/webp'])
on conflict(id) do nothing;
create policy items_storage_upload on storage.objects for insert to authenticated with check(
 bucket_id='hanitak-items' and public.can_access_order((split_part(name,'/',1))::uuid)
 and exists(select 1 from public.orders o where o.id=(split_part(name,'/',1))::uuid and o.customer_id=auth.uid() and o.status='waiting')
);
create policy items_storage_read on storage.objects for select to authenticated using(
 bucket_id='hanitak-items' and public.can_access_order((split_part(name,'/',1))::uuid)
);
create or replace function public.attach_item_image(p_order_id uuid,p_path text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.orders where id=p_order_id and customer_id=auth.uid() and status='waiting')
    or p_path is null or p_path not like p_order_id::text||'/%'
    or not exists(select 1 from storage.objects where bucket_id='hanitak-items' and name=p_path)
 then raise exception 'item photo unavailable'; end if;
 update public.orders set item_image_path=p_path,updated_at=now() where id=p_order_id;
end $$;
revoke all on function public.attach_item_image(uuid,text) from public,anon;
grant execute on function public.attach_item_image(uuid,text) to authenticated;
