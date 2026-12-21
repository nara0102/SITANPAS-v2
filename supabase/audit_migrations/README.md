# SITANPAS v2 — Archived Security Audit Migrations (`02`–`13`)

This directory archives the twelve sequential PostgreSQL remediation scripts executed during the empirical layered access control audit of **SITANPAS v2** (Supabase/PostgreSQL).

## Why These Files Are Stored Separately from `supabase/migrations/`
- `supabase/migrations/20260811145741_sitanpas_v2_init.sql` captures the initial baseline schema dump prior to remediation.
- Scripts `02` through `13` were applied directly to the live production PostgreSQL instance via the Supabase SQL Editor during the hardening and verification cycle.
- Archiving them here preserves full audit traceability and reproducibility for peer review without interfering with Supabase CLI timestamp-ordered migrations or Netlify builds.

## Sequential Remediation Index

| File | Primary Target Layer | Scope of Remediation |
| :--- | :--- | :--- |
| `02_pre_rls_fix.sql` | Functions & Schema | Pre-RLS hardening, removal of exposed helper RPCs, and schema constraints |
| `03_users.sql` | Tables (RLS) | Row-Level Security and self-privilege-escalation guard on `public.users` |
| `04_website_settings.sql` | Tables (RLS) | Restrict write access on `public.website_settings` to admin role |
| `05_transactions.sql` | Tables (RLS) | Scoped fisherman/admin policies and tampering trigger on `public.transactions` |
| `06_order.sql` | Tables (RLS) | Guest checkout anti-tampering and scoped owner/admin access on `public.orders` |
| `07_products.sql` | Tables (RLS) | Active-fisherman ownership enforcement on `public.products` |
| `08_pending_nelayan.sql` | Tables (RLS) | Restrict `pending` fisherman accounts from publishing or modifying products |
| `09_fix_views.sql` | Views | Enable `security_invoker = true` and revoke `anon` privileges on `profiles` and 12 `admin_*` views |
| `10_fix_storage.sql` | Storage | Replace permissive `fish-photos` write/delete policies with authenticated `owner = auth.uid()` policies |
| `11_fix_functions.sql` | Functions | Revoke `EXECUTE` on internal trigger/helper functions and lock `search_path = public, pg_temp` on `is_admin()` |
| `12_fix_orders_pending.sql` | Tables (RLS) | Enforce `public.is_nelayan()` on `orders` SELECT/UPDATE policies to block `pending` accounts |
| `13_fix_orders_status.sql` | Tables (RLS) | Enforce `orders.status = 'pending'` in `orders_insert_guest_anti_tampering` to block forged `'paid'` inserts |

## Audit Snapshot Boundary
All empirical verification results reported in the accompanying paper are frozen at GitHub release tag `v2.0-audit-snapshot`. Any residual low-severity items documented in the paper's Limitations section are intentionally preserved at that snapshot boundary and deferred to post-audit maintenance releases.
