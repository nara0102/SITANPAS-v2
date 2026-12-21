begin;

-- 1. Hapus policy lama yang longgar (s0owba_2 & s0owba_3 sempat hilang di rekap Section 8)
drop policy if exists "izin_akses s0owba_1" on storage.objects; -- INSERT
drop policy if exists "izin_akses s0owba_2" on storage.objects; -- DELETE
drop policy if exists "izin_akses s0owba_3" on storage.objects; -- UPDATE

-- 2. Policy baru: hanya authenticated dan hanya untuk file miliknya sendiri
create policy "auth_insert_own_fish_photos" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'fish-photos' and owner = auth.uid());

create policy "auth_delete_own_fish_photos" on storage.objects
  for delete to authenticated
  using (bucket_id = 'fish-photos' and owner = auth.uid());

create policy "auth_update_own_fish_photos" on storage.objects
  for update to authenticated
  using (bucket_id = 'fish-photos' and owner = auth.uid());

commit;
