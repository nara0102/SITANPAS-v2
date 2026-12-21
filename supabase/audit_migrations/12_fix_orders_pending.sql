begin;

drop policy if exists "orders_select_owner_or_admin" on public.orders;
drop policy if exists "orders_update_owner_or_admin" on public.orders;

create policy "orders_select_owner_or_admin" on public.orders
  for select to authenticated
  using (
    (exists (select 1 from public.products p where p.id = orders.produk_id and p.nelayan_id = auth.uid()) and public.is_nelayan())
    or public.is_admin()
  );

create policy "orders_update_owner_or_admin" on public.orders
  for update to authenticated
  using (
    (exists (select 1 from public.products p where p.id = orders.produk_id and p.nelayan_id = auth.uid()) and public.is_nelayan())
    or public.is_admin()
  )
  with check (
    (exists (select 1 from public.products p where p.id = orders.produk_id and p.nelayan_id = auth.uid()) and public.is_nelayan())
    or public.is_admin()
  );

commit;
