-- ============================================================================
-- 08_pending_nelayan.sql — RLS Policies for public.pending_nelayan
-- SITANPAS v2 — Fase 2.3 (migrasi tabel keenam / terakhir)
-- ============================================================================
-- Prasyarat: 02 ✅ 03 ✅ 04 ✅ 05 ✅ 06 ✅ 07 ✅ (semua production)
-- ============================================================================
-- Karakteristik tabel (dari F8 analysis):
--   - Tabel ini TIDAK dipanggil langsung oleh frontend
--   - Diisi oleh trigger handle_new_user_registration (SECURITY DEFINER)
--   - Di-update oleh trigger sync_pending_nelayan_on_user_approval (SECURITY DEFINER)
--   - Berfungsi sebagai AUDIT TRAIL untuk registrasi nelayan
--   - Admin bisa SELECT untuk audit; user bisa lihat status pendaftaran sendiri
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. DROP policy lama
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS allow_all_pending_nelayan ON public.pending_nelayan;

-- ----------------------------------------------------------------------------
-- 2. RLS Policies
-- ----------------------------------------------------------------------------

-- 2a. SELECT — user lihat pendaftaran sendiri atau admin lihat semua
CREATE POLICY pending_nelayan_select_self_or_admin ON public.pending_nelayan
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

-- 2b. UPDATE — admin only (manual override untuk audit/review)
--     Trigger sync_pending_nelayan_on_user_approval (SECURITY DEFINER)
--     tetap bisa update otomatis — bypass RLS
CREATE POLICY pending_nelayan_update_admin ON public.pending_nelayan
  FOR UPDATE
  TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

-- 2c. DELETE — admin only
CREATE POLICY pending_nelayan_delete_admin ON public.pending_nelayan
  FOR DELETE
  TO authenticated
  USING (public.is_admin());

-- 2d. INSERT — TIDAK ADA policy
--     Alasan: INSERT hanya via trigger handle_new_user_registration
--     (SECURITY DEFINER, bypass RLS). Frontend tidak pernah insert langsung.

COMMIT;

-- ============================================================================
-- END OF 08_pending_nelayan.sql
-- ============================================================================