begin;

drop policy if exists "orders_insert_guest_anti_tampering" on public.orders;

create policy "orders_insert_guest_anti_tampering" on public.orders
  for insert to anon, authenticated
  with check (
    orders.status = 'pending'
    and exists (select 1 from public.products p where p.id = orders.produk_id and p.status = 'active' and p.stok >= orders.jumlah)
    and exists (select 1 from public.products p where p.id = orders.produk_id and p.harga = orders.harga_satuan)
    and orders.total_harga = orders.harga_satuan * orders.jumlah
  );

commit;
