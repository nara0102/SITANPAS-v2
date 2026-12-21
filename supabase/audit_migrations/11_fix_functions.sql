begin;

-- 1. Cabut akses public/anon/authenticated dari fungsi trigger & auto-enable
revoke execute on function public.prevent_nelayan_transaction_tampering() from public, anon, authenticated;
revoke execute on function public.prevent_order_field_tampering() from public, anon, authenticated;
revoke execute on function public.prevent_product_ownership_transfer() from public, anon, authenticated;
revoke execute on function public.rls_auto_enable() from public, anon, authenticated;

-- 2. Cabut akses public dari helper role
revoke execute on function public.get_user_role(uuid) from public;
revoke execute on function public.has_role(uuid, text) from public;

-- 3. Set search_path pada is_admin()
alter function public.is_admin() set search_path = public, pg_temp;

commit;
