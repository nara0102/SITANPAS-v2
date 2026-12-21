-- ============================================================================
-- 02_pre_rls_fix.sql — FINAL
-- SITANPAS v2 — Pre-RLS Hardening
-- Target: staging dulu, kemudian production setelah verifikasi
-- ============================================================================
-- Isi:
--   PART A. Function hardening (7 fix)
--   PART B. Dead code removal (10 drop)
--   PART C. Schema fix (2 FK)
--   PART D. New triggers (2 trigger)
--   PART E. Privilege revocation
-- ============================================================================

BEGIN;

-- ============================================================================
-- PART A — Function Hardening (fix in-place, tidak drop)
-- ============================================================================

-- A1. C1 — create_transaction_for_order → SECURITY DEFINER
-- Alasan: tanpa ini, order anon pecah setelah RLS transactions ketat
ALTER FUNCTION public.create_transaction_for_order() SECURITY DEFINER;
ALTER FUNCTION public.create_transaction_for_order() SET search_path = public, pg_temp;

-- A2. C6 — is_nelayan() cek status='active'
-- Alasan: nelayan pending tidak boleh akses fitur nelayan sebelum approved
CREATE OR REPLACE FUNCTION public.is_nelayan()
RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users
    WHERE id = auth.uid() AND role = 'nelayan' AND status = 'active'
  );
$$;

-- A3. C8 — handle_new_user_registration: tambah logging (tidak ubah perilaku)
-- Alasan: silent failure setelah RLS ketat sulit dideteksi
CREATE OR REPLACE FUNCTION public.handle_new_user_registration()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE
  meta jsonb; u_name text; u_phone text; u_address text; u_type text;
  assigned_role public.user_role; assigned_status public.user_status;
BEGIN
  meta := NEW.raw_user_meta_data;
  u_name := COALESCE(meta->>'full_name', meta->>'nama', 'Pengguna Baru');
  u_phone := COALESCE(meta->>'phone', meta->>'nomor_telpon', '081234567890');
  IF length(u_phone) < 10 THEN u_phone := '081234567890'; END IF;
  u_address := COALESCE(meta->>'location', meta->>'alamat', 'Palu');
  u_type := COALESCE(meta->>'user_type', meta->>'role', 'customer');

  IF u_type IN ('fisherman', 'nelayan') OR NEW.email LIKE '%nelayan%' THEN
    assigned_role := 'nelayan'::public.user_role;
    assigned_status := 'pending'::public.user_status;
  ELSE
    assigned_role := 'customer_guest'::public.user_role;
    assigned_status := 'active'::public.user_status;
  END IF;

  INSERT INTO public.users (id, email, full_name, phone, address, role, status)
  VALUES (NEW.id, NEW.email, u_name, u_phone, u_address, assigned_role, assigned_status)
  ON CONFLICT (id) DO UPDATE
    SET role = EXCLUDED.role, status = EXCLUDED.status;

  IF assigned_role = 'nelayan'::public.user_role THEN
    INSERT INTO public.pending_nelayan (user_id, nama, alamat, nomor_telpon, status)
    VALUES (NEW.id, u_name, u_address, u_phone, 'pending'::public.pending_status)
    ON CONFLICT (user_id) DO UPDATE SET status = 'pending'::public.pending_status;
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE LOG 'handle_new_user_registration failed for %: %', NEW.id, SQLERRM;
  RETURN NEW;
END;
$$;

-- A4. C15 — get_user_role: pakai auth.uid(), abaikan param (backward-compatible)
-- Alasan: frontend memanggil dengan _user_id, tapi info-leak jika param dipercaya
CREATE OR REPLACE FUNCTION public.get_user_role(_user_id uuid)
RETURNS text
LANGUAGE sql SECURITY DEFINER SET search_path = public
AS $$
  SELECT role::text FROM public.users WHERE id = auth.uid();
$$;

-- A5. C15 — has_role: pakai auth.uid(), abaikan param (backward-compatible)
CREATE OR REPLACE FUNCTION public.has_role(_user_id uuid, _role text)
RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users WHERE id = auth.uid() AND role::text = _role
  );
$$;

-- ============================================================================
-- PART B — Dead Code Removal
-- ============================================================================
-- Berdasarkan F7 & F8: fungsi-fungsi ini tidak dipanggil dari React src/
-- Frontend menggunakan .from().update() langsung, bukan RPC

-- B1. C7 — Dead code dengan jalur eskalasi role='admin'
DROP FUNCTION IF EXISTS public.handle_new_user();

-- B2. C17 — Legacy user profile creation (tidak dipakai trigger)
DROP FUNCTION IF EXISTS public.create_user_profile();

-- B3. C16 — Duplikat trigger function (yang aktif: create_transaction_for_order)
DROP FUNCTION IF EXISTS public.create_transaction_from_order();

-- B4. RPC approval/reject — tidak dipanggil (F8: admin pakai .from('users').update)
DROP FUNCTION IF EXISTS public.approve_nelayan_application(uuid, uuid, text);
DROP FUNCTION IF EXISTS public.reject_nelayan_application(uuid, uuid, text);
DROP FUNCTION IF EXISTS public.update_user_approval_status(uuid, text, text);

-- B5. RPC stock admin — tidak dipanggil (F8: komentar kode "RPC doesn't exist")
DROP FUNCTION IF EXISTS public.update_product_stock_admin(uuid, integer);

-- B6. RPC info-leak — tidak dipanggil (F7, q2, q3)
DROP FUNCTION IF EXISTS public.can_access_nelayan_data(uuid, uuid);
DROP FUNCTION IF EXISTS public.get_nelayan_stats(uuid);
DROP FUNCTION IF EXISTS public.admin_delete_user_with_audit(uuid, uuid, text);

-- ============================================================================
-- PART C — Schema Fix (FK ganda & kontradiktif)
-- ============================================================================

-- C1. C12 — products: drop FK duplikat (pertahankan fk_products_nelayan CASCADE)
ALTER TABLE public.products DROP CONSTRAINT IF EXISTS products_nelayan_id_fkey;

-- C2. C13 — transactions: drop FK RESTRICT yang kontradiktif
--      (pertahankan fk_transactions_nelayan SET NULL, sesuai niat desain awal)
ALTER TABLE public.transactions DROP CONSTRAINT IF EXISTS transactions_nelayan_id_fkey;

-- ============================================================================
-- PART D — New Triggers (2 trigger)
-- ============================================================================

-- D1. C19 — Sync pending_nelayan saat admin approve via users.status
-- Alasan: frontend update users.status langsung, pending_nelayan perlu tetap sinkron
CREATE OR REPLACE FUNCTION public.sync_pending_nelayan_on_user_approval()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF OLD.role = 'nelayan'
     AND OLD.status = 'pending'
     AND NEW.status IS DISTINCT FROM OLD.status
  THEN
    IF NEW.status = 'active' THEN
      UPDATE public.pending_nelayan
      SET status = 'approved',
          reviewed_by = COALESCE(auth.uid(), reviewed_by),
          reviewed_at = NOW(),
          updated_at = NOW()
      WHERE user_id = NEW.id AND status = 'pending';
    ELSIF NEW.status = 'inactive' THEN
      UPDATE public.pending_nelayan
      SET status = 'rejected',
          reviewed_by = COALESCE(auth.uid(), reviewed_by),
          reviewed_at = NOW(),
          updated_at = NOW()
      WHERE user_id = NEW.id AND status = 'pending';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS sync_pending_nelayan_on_approval ON public.users;
CREATE TRIGGER sync_pending_nelayan_on_approval
AFTER UPDATE ON public.users
FOR EACH ROW
EXECUTE FUNCTION public.sync_pending_nelayan_on_user_approval();

-- D2. Guard: non-admin tidak bisa ubah role/status sendiri
-- Alasan: setelah RLS users diperketat, user self-update tidak boleh eskalasi
CREATE OR REPLACE FUNCTION public.prevent_self_privilege_escalation()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  -- Admin bypass (untuk approve/reject/kelola user)
  IF public.is_admin() THEN
    RETURN NEW;
  END IF;

  -- Non-admin self-update: role & status immutable
  IF auth.uid() = OLD.id THEN
    IF NEW.role IS DISTINCT FROM OLD.role THEN
      RAISE EXCEPTION 'Cannot change own role';
    END IF;
    IF NEW.status IS DISTINCT FROM OLD.status THEN
      RAISE EXCEPTION 'Cannot change own status';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS prevent_self_privilege_escalation ON public.users;
CREATE TRIGGER prevent_self_privilege_escalation
BEFORE UPDATE ON public.users
FOR EACH ROW
EXECUTE FUNCTION public.prevent_self_privilege_escalation();

-- ============================================================================
-- PART E — Privilege Revocation (least privilege)
-- ============================================================================

-- E1. Trigger functions: no user-facing EXECUTE
REVOKE EXECUTE ON FUNCTION public.create_transaction_for_order() FROM anon, authenticated, public;
REVOKE EXECUTE ON FUNCTION public.reduce_product_stock() FROM anon, authenticated, public;
REVOKE EXECUTE ON FUNCTION public.restore_product_stock() FROM anon, authenticated, public;
REVOKE EXECUTE ON FUNCTION public.handle_new_user_registration() FROM anon, authenticated, public;
REVOKE EXECUTE ON FUNCTION public.update_updated_at_column() FROM anon, authenticated, public;
REVOKE EXECUTE ON FUNCTION public.update_website_settings_updated_at() FROM anon, authenticated, public;
REVOKE EXECUTE ON FUNCTION public.sync_pending_nelayan_on_user_approval() FROM anon, authenticated, public;
REVOKE EXECUTE ON FUNCTION public.prevent_self_privilege_escalation() FROM anon, authenticated, public;

-- E2. RLS helpers: revoke PUBLIC tapi biarkan default grants (auth & anon)
--     get_user_role & has_role: KEEP anon access (frontend butuh, sudah aman)
REVOKE EXECUTE ON FUNCTION public.is_admin() FROM public;
REVOKE EXECUTE ON FUNCTION public.is_nelayan() FROM public;
REVOKE EXECUTE ON FUNCTION public.get_current_user_role() FROM public;

COMMIT;

-- ============================================================================
-- END OF SCRIPT
-- ============================================================================