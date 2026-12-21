-- ============================================================================
-- 03_users.sql — RLS Policies for public.users
-- SITANPAS v2 — Fase 2.3 (migrasi tabel pertama)
-- ============================================================================
-- Target: staging dulu, kemudian production setelah verifikasi
-- ============================================================================
-- Prasyarat:
--   - 02_pre_rls_fix.sql sudah dijalankan (production ✅)
--   - Trigger prevent_self_privilege_escalation & sync_pending_nelayan aktif
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. DROP semua policy lama (permissive)
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS allow_all_users            ON public.users;
DROP POLICY IF EXISTS "Allow admin update users" ON public.users;
DROP POLICY IF EXISTS "Allow public read users"  ON public.users;
DROP POLICY IF EXISTS "Allow registration insert" ON public.users;

-- ----------------------------------------------------------------------------
-- 2. Optimization: mark helper functions as STABLE (query planner cache)
--    Aman karena body hanya SELECT dari users (tidak ada mutasi)
-- ----------------------------------------------------------------------------
ALTER FUNCTION public.is_admin()    STABLE;
ALTER FUNCTION public.is_nelayan()  STABLE;

-- ----------------------------------------------------------------------------
-- 3. Policy baru — hanya untuk authenticated (anon diblokir total)
-- ----------------------------------------------------------------------------

-- 3a. SELECT — user lihat diri sendiri, admin lihat semua
CREATE POLICY users_select_self_or_admin ON public.users
  FOR SELECT
  TO authenticated
  USING (id = auth.uid() OR public.is_admin());

-- 3b. UPDATE — user update diri sendiri (trigger guard mencegah eskalasi),
--     admin update siapa saja (untuk approve/reject/kelola)
CREATE POLICY users_update_self_or_admin ON public.users
  FOR UPDATE
  TO authenticated
  USING (id = auth.uid() OR public.is_admin())
  WITH CHECK (id = auth.uid() OR public.is_admin());

-- 3c. DELETE — admin only
CREATE POLICY users_delete_admin ON public.users
  FOR DELETE
  TO authenticated
  USING (public.is_admin());

-- ----------------------------------------------------------------------------
-- 4. INSERT: TIDAK ADA POLICY
-- ----------------------------------------------------------------------------
-- Alasan: INSERT ke users HANYA melalui trigger handle_new_user_registration
-- (SECURITY DEFINER) saat auth.users ter-INSERT. Frontend tidak pernah
-- INSERT langsung ke users. Admin creation via Supabase Dashboard pakai
-- service_role (bypass RLS).

COMMIT;

-- ============================================================================
-- END OF 03_users.sql
-- ============================================================================