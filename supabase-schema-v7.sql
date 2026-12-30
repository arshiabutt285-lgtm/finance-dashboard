-- Finance Dashboard Phase 7 — Multi-business unique keys fix
-- Run this whole file once in Supabase Dashboard > SQL Editor. Safe to re-run.
-- Bug: chart account codes were unique per owner only, so a second business
-- could not seed its own chart (duplicate key chart_accounts_owner_id_code_key),
-- which also aborted business switching (stale totals/list on screen).
-- Fix: codes (and product SKU, payroll month) are unique PER BUSINESS.

-- ---------- Chart accounts: unique(owner_id, business_id, code) ----------
do $$
declare c text;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.chart_accounts'::regclass and contype = 'u'
  loop
    execute format('alter table public.chart_accounts drop constraint %I', c);
  end loop;
end $$;
drop index if exists public.chart_accounts_owner_code_uidx;
create unique index if not exists chart_accounts_owner_business_code_uidx
  on public.chart_accounts(owner_id, business_id, code);

-- ---------- Products: SKU unique per business ----------
drop index if exists public.products_owner_sku_uidx;
create unique index if not exists products_owner_business_sku_uidx
  on public.products(owner_id, business_id, lower(sku)) where sku <> '';

-- ---------- Payroll: one run per business per month ----------
drop index if exists public.payroll_runs_owner_month_uidx;
create unique index if not exists payroll_runs_owner_business_month_uidx
  on public.payroll_runs(owner_id, business_id, month);
