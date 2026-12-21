-- ============================================================================
-- 06_orders.sql — RLS Policies for public.orders
-- SITANPAS v2 — Fase 2.3 (migrasi tabel keempat)
-- ============================================================================
-- Prasyarat:
--   - 02_pre_rls_fix.sql ✅ (production)
--   - 03_users.sql ✅ (production)
--   - 04_website_settings.sql ✅ (production)
--   - 05_transactions.sql ✅ (production)
-- ============================================================================
-- Karakteristik tabel:
--   - Anon INSERT (guest checkout) dengan anti-tampering validation
--   - Nelayan: SELECT & UPDATE orders untuk produk miliknya
--   - Admin: SELECT, UPDATE, DELETE semua
--   - Anon: hanya INSERT (tidak bisa SELECT/UPDATE/DELETE)
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. DROP policy lama
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS allow_all_orders ON public.orders;

-- ----------------------------------------------------------------------------
-- 2. Trigger guard: nelayan tidak boleh ubah field selain `status`
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.prevent_order_field_tampering()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  is_order_owner boolean;
BEGIN
  -- Admin bypass (kelola penuh)
  IF public.is_admin() THEN
    RETURN NEW;
  END IF;

  -- Cek apakah caller adalah nelayan owner produk di order ini
  SELECT EXISTS (
    SELECT 1 FROM public.products
    WHERE id = OLD.produk_id AND nelayan_id = auth.uid()
  ) INTO is_order_owner;

  IF is_order_owner THEN
    -- Field immutable untuk nelayan (hanya status boleh berubah)
    IF NEW.produk_id        IS DISTINCT FROM OLD.produk_id        THEN
      RAISE EXCEPTION 'Cannot modify produk_id';
    END IF;
    IF NEW.jumlah           IS DISTINCT FROM OLD.jumlah           THEN
      RAISE EXCEPTION 'Cannot modify jumlah';
    END IF;
    IF NEW.harga_satuan     IS DISTINCT FROM OLD.harga_satuan     THEN
      RAISE EXCEPTION 'Cannot modify harga_satuan';
    END IF;
    IF NEW.total_harga      IS DISTINCT FROM OLD.total_harga      THEN
      RAISE EXCEPTION 'Cannot modify total_harga';
    END IF;
    IF NEW.customer_nama    IS DISTINCT FROM OLD.customer_nama    THEN
      RAISE EXCEPTION 'Cannot modify customer_nama';
    END IF;
    IF NEW.customer_telpon  IS DISTINCT FROM OLD.customer_telpon  THEN
      RAISE EXCEPTION 'Cannot modify customer_telpon';
    END IF;
    IF NEW.customer_alamat  IS DISTINCT FROM OLD.customer_alamat  THEN
      RAISE EXCEPTION 'Cannot modify customer_alamat';
    END IF;
    IF NEW.customer_email   IS DISTINCT FROM OLD.customer_email   THEN
      RAISE EXCEPTION 'Cannot modify customer_email';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS prevent_order_field_tampering ON public.orders;
CREATE TRIGGER prevent_order_field_tampering
BEFORE UPDATE ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.prevent_order_field_tampering();

-- ----------------------------------------------------------------------------
-- 3. RLS Policies
-- ----------------------------------------------------------------------------

-- 3a. SELECT — nelayan owner produk atau admin
CREATE POLICY orders_select_owner_or_admin ON public.orders
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.products p
      WHERE p.id = orders.produk_id AND p.nelayan_id = auth.uid()
    )
    OR public.is_admin()
  );

-- 3b. INSERT — anon + authenticated (guest checkout) dengan anti-tampering
CREATE POLICY orders_insert_guest_anti_tampering ON public.orders
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (
    -- Produk harus ada, aktif, dan stok mencukupi
    EXISTS (
      SELECT 1 FROM public.products p
      WHERE p.id = orders.produk_id
        AND p.status = 'active'
        AND p.stok >= orders.jumlah
    )
    -- Anti-tampering: harga_satuan harus match products.harga
    AND EXISTS (
      SELECT 1 FROM public.products p
      WHERE p.id = orders.produk_id
        AND p.harga = orders.harga_satuan
    )
    -- Konsistensi total (diperkuat juga oleh constraint valid_total)
    AND orders.total_harga = orders.harga_satuan * orders.jumlah
  );

-- 3c. UPDATE — nelayan owner produk atau admin
--     Field restrictions enforced by trigger above
CREATE POLICY orders_update_owner_or_admin ON public.orders
  FOR UPDATE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.products p
      WHERE p.id = orders.produk_id AND p.nelayan_id = auth.uid()
    )
    OR public.is_admin()
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.products p
      WHERE p.id = orders.produk_id AND p.nelayan_id = auth.uid()
    )
    OR public.is_admin()
  );

-- 3d. DELETE — admin only (audit trail)
CREATE POLICY orders_delete_admin ON public.orders
  FOR DELETE
  TO authenticated
  USING (public.is_admin());

COMMIT;

-- ============================================================================
-- END OF 06_orders.sql
-- ============================================================================