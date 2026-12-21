begin;

-- Set security_invoker = true pada profiles dan 12 view admin (Fix 09 Revisi + Fix 10)
alter view public.profiles set (security_invoker = true);
alter view public.admin_customer_analytics set (security_invoker = true);
alter view public.admin_daily_transactions set (security_invoker = true);
alter view public.admin_monthly_revenue set (security_invoker = true);
alter view public.admin_nelayan_monthly_report set (security_invoker = true);
alter view public.admin_nelayan_performance set (security_invoker = true);
alter view public.admin_nelayan_top_products set (security_invoker = true);
alter view public.admin_nelayan_transaction_report set (security_invoker = true);
alter view public.admin_pending_applications set (security_invoker = true);
alter view public.admin_product_analytics set (security_invoker = true);
alter view public.admin_system_overview set (security_invoker = true);
alter view public.admin_system_summary set (security_invoker = true);
alter view public.admin_transaction_summary set (security_invoker = true);

-- Cabut semua privilege anon dari profiles dan 12 view admin (Fix 09 Revisi)
revoke all privileges on table
  public.profiles,
  public.admin_customer_analytics,
  public.admin_daily_transactions,
  public.admin_monthly_revenue,
  public.admin_nelayan_monthly_report,
  public.admin_nelayan_performance,
  public.admin_nelayan_top_products,
  public.admin_nelayan_transaction_report,
  public.admin_pending_applications,
  public.admin_product_analytics,
  public.admin_system_overview,
  public.admin_system_summary,
  public.admin_transaction_summary
from anon;

commit;
