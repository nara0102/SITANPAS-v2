-- ============================================================================
-- 05_transactions.sql — RLS Policies for public.transactions
-- SITANPAS v2 — Fase 2.3 (migrasi tabel ketiga)
-- ============================================================================
-- Prasyarat:
--   - 02_pre_rls_fix.sql sudah dijalankan (production ✅)
--   - 03_users.sql & 04_website_settings.sql sudah dijalankan (production ✅)
--   - create_transaction_for_order sudah SECURITY DEFINER (C1)
-- ============================================================================
-- Karakteristik tabel:
--   - Insert HANYA via trigger create_transaction_for_order (SECURITY DEFINER)
--   - Nelayan: SELECT & UPDATE transaksi miliknya (status, metode, proof)
--   - Admin: SELECT, UPDATE, DELETE semua
--   - Anon: tidak ada akses
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. DROP policy lama
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS allow_all_transactions ON public.transactions;
DROP POLICY IF EXISTS "Nelayan can view own transactions" ON public.transactions;

-- ----------------------------------------------------------------------------
-- 2. Trigger guard: nelayan tidak boleh ubah field finansial
--    (RLS tidak bisa batasi kolom; butuh trigger)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.prevent_nelayan_transaction_tampering()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Admin bypass (kelola penuh)
  IF public.is_admin() THEN
    RETURN NEW;
  END IF;

  -- Nelayan owner: field immutable
  IF OLD.nelayan_id = auth.uid() THEN
    IF NEW.order_id          IS DISTINCT FROM OLD.order_id          THEN
      RAISE EXCEPTION 'Cannot modify order_id';
    END IF;
    IF NEW.nelayan_id        IS DISTINCT FROM OLD.nelayan_id        THEN
      RAISE EXCEPTION 'Cannot modify nelayan_id';
    END IF;
    IF NEW.total_harga       IS DISTINCT FROM OLD.total_harga       THEN
      RAISE EXCEPTION 'Cannot modify total_harga';
    END IF;
    IF NEW.admin_notes       IS DISTINCT FROM OLD.admin_notes       THEN
      RAISE EXCEPTION 'Cannot modify admin_notes';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS prevent_nelayan_transaction_tampering ON public.transactions;
CREATE TRIGGER prevent_nelayan_transaction_tampering
BEFORE UPDATE ON public.transactions
FOR EACH ROW
EXECUTE FUNCTION public.prevent_nelayan_transaction_tampering();

-- ----------------------------------------------------------------------------
-- 3. RLS Policies
-- ----------------------------------------------------------------------------

-- 3a. SELECT — nelayan owner atau admin
CREATE POLICY transactions_select_owner_or_admin ON public.transactions
  FOR SELECT
  TO authenticated
  USING (nelayan_id = auth.uid() OR public.is_admin());

-- 3b. UPDATE — nelayan owner atau admin
--     Field restrictions enforced by trigger above
CREATE POLICY transactions_update_owner_or_admin ON public.transactions
  FOR UPDATE
  TO authenticated
  USING (nelayan_id = auth.uid() OR public.is_admin())
  WITH CHECK (nelayan_id = auth.uid() OR public.is_admin());

-- 3c. DELETE — admin only (audit trail)
CREATE POLICY transactions_delete_admin ON public.transactions
  FOR DELETE
  TO authenticated
  USING (public.is_admin());

-- 3d. INSERT — TIDAK ADA policy
--     Alasan: hanya trigger create_transaction_for_order (SECURITY DEFINER)
--     yang INSERT. Trigger runs as postgres (BYPASSRLS), jadi tidak butuh policy.

COMMIT;

-- ============================================================================
-- END OF 05_transactions.sql
-- ============================================================================