-- ============================================================================
-- 07_products.sql — RLS Policies for public.products
-- SITANPAS v2 — Fase 2.3 (migrasi tabel kelima)
-- ============================================================================
-- Prasyarat: 02 ✅, 03 ✅, 04 ✅, 05 ✅, 06 ✅
-- ============================================================================
-- Karakteristik tabel:
--   - SELECT public (katalog + anon melihat produk)
--   - INSERT hanya nelayan active, dengan nelayan_id = auth.uid()
--   - Admin TIDAK BISA insert produk (per requirement)
--   - UPDATE: nelayan owner (all fields) OR admin (all fields — trust admin mitigation)
--   - DELETE: nelayan owner OR admin
--   - Trigger: nelayan tidak bisa transfer ownership (ubah nelayan_id)
--   - Constraint: stok >= 0 (mitigasi race condition — I9)
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. DROP policy lama
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS allow_all_products ON public.products;

-- ----------------------------------------------------------------------------
-- 2. Trigger guard: nelayan tidak bisa transfer ownership
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.prevent_product_ownership_transfer()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  -- Admin bypass (kelola penuh)
  IF public.is_admin() THEN
    RETURN NEW;
  END IF;

  -- Nelayan owner: nelayan_id immutable
  IF OLD.nelayan_id = auth.uid() 
     AND NEW.nelayan_id IS DISTINCT FROM OLD.nelayan_id THEN
    RAISE EXCEPTION 'Cannot transfer product ownership';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS prevent_product_ownership_transfer ON public.products;
CREATE TRIGGER prevent_product_ownership_transfer
BEFORE UPDATE ON public.products
FOR EACH ROW
EXECUTE FUNCTION public.prevent_product_ownership_transfer();

-- ----------------------------------------------------------------------------
-- 3. Constraint: stok non-negative (mitigasi race condition)
-- ----------------------------------------------------------------------------
ALTER TABLE public.products 
  DROP CONSTRAINT IF EXISTS products_stok_non_negative;
ALTER TABLE public.products 
  ADD CONSTRAINT products_stok_non_negative CHECK (stok >= 0);

-- ----------------------------------------------------------------------------
-- 4. RLS Policies
-- ----------------------------------------------------------------------------

-- 4a. SELECT — publik (anon + authenticated lihat katalog)
CREATE POLICY products_select_public ON public.products
  FOR SELECT
  TO anon, authenticated
  USING (true);

-- 4b. INSERT — nelayan active only, dengan nelayan_id = auth.uid()
--     Admin diblokir karena is_nelayan() = false untuk admin
CREATE POLICY products_insert_nelayan_owner ON public.products
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_nelayan()
    AND nelayan_id = auth.uid()
  );

-- 4c. UPDATE — nelayan owner OR admin
--     (Trust admin mitigation: admin bisa update semua field termasuk harga & stok)
CREATE POLICY products_update_owner_or_admin ON public.products
  FOR UPDATE
  TO authenticated
  USING (nelayan_id = auth.uid() OR public.is_admin())
  WITH CHECK (nelayan_id = auth.uid() OR public.is_admin());

-- 4d. DELETE — nelayan owner OR admin
CREATE POLICY products_delete_owner_or_admin ON public.products
  FOR DELETE
  TO authenticated
  USING (nelayan_id = auth.uid() OR public.is_admin());

COMMIT;

-- ============================================================================
-- END OF 07_products.sql
-- ============================================================================