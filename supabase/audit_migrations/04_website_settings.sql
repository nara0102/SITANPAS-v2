-- ============================================================================
-- 04_website_settings.sql — RLS Policies for public.website_settings
-- SITANPAS v2 — Fase 2.3 (migrasi tabel kedua)
-- ============================================================================
-- Prasyarat:
--   - 02_pre_rls_fix.sql sudah dijalankan (production ✅)
--   - 03_users.sql sudah dijalankan (production ✅)
-- ============================================================================
-- Karakteristik tabel:
--   - Read-public (anon + authenticated bisa SELECT)
--   - Write-admin only (INSERT/UPDATE/DELETE)
-- ============================================================================

BEGIN;

-- 1. DROP policy lama (permissive)
DROP POLICY IF EXISTS allow_all_website_settings ON public.website_settings;

-- 2. SELECT publik (anon + authenticated)
--    Alasan: frontend render halaman butuh site_name, contact_email, dll
CREATE POLICY website_settings_select_public ON public.website_settings
  FOR SELECT
  TO anon, authenticated
  USING (true);

-- 3. INSERT admin only
CREATE POLICY website_settings_insert_admin ON public.website_settings
  FOR INSERT
  TO authenticated
  WITH CHECK (public.is_admin());

-- 4. UPDATE admin only
CREATE POLICY website_settings_update_admin ON public.website_settings
  FOR UPDATE
  TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

-- 5. DELETE admin only
CREATE POLICY website_settings_delete_admin ON public.website_settings
  FOR DELETE
  TO authenticated
  USING (public.is_admin());

COMMIT;

-- ============================================================================
-- END OF 04_website_settings.sql
-- ============================================================================