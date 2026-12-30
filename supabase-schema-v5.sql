-- Finance Dashboard Phase 4 — Products/Inventory, Payroll Runs/Payslips,
-- Projects/Cost Centers, Notifications, JSON Backup (schema v5)
-- Run this whole file once in Supabase Dashboard > SQL Editor. Safe to re-run.
-- Existing data is kept. Requires Phase 3 (v4) for workspace-role RLS:
-- owner always admin (finance_workspace_role), accountant read/write,
-- viewer read-only, delete admin-only (journal/item lines accountant too).

create extension if not exists pgcrypto;

-- ---------- Products & stock movements ----------
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  sku text not null default '',
  price numeric not null default 0 check (price >= 0),
  cost numeric not null default 0 check (cost >= 0),
  stock_qty numeric not null default 0,
  reorder_level numeric not null default 0 check (reorder_level >= 0),
  created_at timestamptz not null default now()
);
create index if not exists products_owner_idx on public.products(owner_id);
create unique index if not exists products_owner_sku_uidx
  on public.products(owner_id, lower(sku)) where sku <> '';

create table if not exists public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  product_id uuid references public.products(id) on delete cascade,
  product_name text not null default '',
  movement_type text not null default 'adjust'
    check (movement_type in ('in','out','adjust','sale','purchase','reversal')),
  qty_change numeric not null default 0,
  reason text not null default '',
  ref_type text not null default '',
  ref_id uuid,
  created_at timestamptz not null default now()
);
create index if not exists stock_movements_owner_idx on public.stock_movements(owner_id, created_at desc);
create index if not exists stock_movements_product_idx on public.stock_movements(product_id);

-- ---------- Projects / cost centers ----------
create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  code text not null default '',
  status text not null default 'active' check (status in ('active','completed','paused')),
  notes text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists projects_owner_idx on public.projects(owner_id);

-- Tag transactions / invoices / bills with a project (nullable = untagged)
alter table public.transactions add column if not exists project_id uuid references public.projects(id) on delete set null;
alter table public.invoices     add column if not exists project_id uuid references public.projects(id) on delete set null;
alter table public.bills        add column if not exists project_id uuid references public.projects(id) on delete set null;

-- Invoice/bill line items can reference a product; stock posting guards
alter table public.invoice_items add column if not exists product_id uuid references public.products(id) on delete set null;
alter table public.bill_items    add column if not exists product_id uuid references public.products(id) on delete set null;
alter table public.invoices add column if not exists cogs_journal_entry_id uuid;
alter table public.invoices add column if not exists stock_posted boolean not null default false;
alter table public.bills    add column if not exists restock boolean not null default false;
alter table public.bills    add column if not exists stock_posted boolean not null default false;

-- ---------- Payroll upgrade: salary structure, runs, payslips ----------
alter table public.payroll add column if not exists allowances numeric not null default 0;
alter table public.payroll add column if not exists deductions numeric not null default 0;
alter table public.payroll add column if not exists role_title text not null default '';

create table if not exists public.payroll_runs (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  month text not null check (month ~ '^\d{4}-\d{2}$'),
  total_gross numeric not null default 0,
  total_deductions numeric not null default 0,
  total_net numeric not null default 0,
  journal_entry_id uuid,
  created_at timestamptz not null default now()
);
-- Duplicate-month guard at database level: one run per workspace per month.
create unique index if not exists payroll_runs_owner_month_uidx
  on public.payroll_runs(owner_id, month);

create table if not exists public.payslips (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  run_id uuid references public.payroll_runs(id) on delete cascade,
  employee_id uuid references public.payroll(id) on delete set null,
  employee_name text not null default '',
  month text not null check (month ~ '^\d{4}-\d{2}$'),
  basic numeric not null default 0,
  allowances numeric not null default 0,
  deductions numeric not null default 0,
  net numeric not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists payslips_owner_idx on public.payslips(owner_id, month desc);
create unique index if not exists payslips_run_employee_uidx
  on public.payslips(run_id, employee_id) where employee_id is not null;

-- ---------- RLS: same workspace-role pattern as Phase 3 ----------
do $$
declare t text;
begin
  foreach t in array array[
    'products','stock_movements','projects','payroll_runs','payslips']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "%s owner select" on public.%I', t, t);
    execute format('drop policy if exists "%s owner insert" on public.%I', t, t);
    execute format('drop policy if exists "%s owner update" on public.%I', t, t);
    execute format('drop policy if exists "%s owner delete" on public.%I', t, t);
    execute format('drop policy if exists "%s workspace select" on public.%I', t, t);
    execute format('drop policy if exists "%s workspace insert" on public.%I', t, t);
    execute format('drop policy if exists "%s workspace update" on public.%I', t, t);
    execute format('drop policy if exists "%s workspace delete" on public.%I', t, t);
    execute format(
      'create policy "%s workspace select" on public.%I for select
         using (public.finance_workspace_role(owner_id) is not null)', t, t);
    execute format(
      'create policy "%s workspace insert" on public.%I for insert
         with check (public.finance_workspace_role(owner_id) in (''admin'',''accountant''))', t, t);
    execute format(
      'create policy "%s workspace update" on public.%I for update
         using (public.finance_workspace_role(owner_id) in (''admin'',''accountant''))
         with check (public.finance_workspace_role(owner_id) in (''admin'',''accountant''))', t, t);
    execute format(
      'create policy "%s workspace delete" on public.%I for delete
         using (public.finance_workspace_role(owner_id) = ''admin'')', t, t);
  end loop;
end $$;

-- ---------- Table privileges (REQUIRED — without GRANTs: "permission denied") ----------
grant select, insert, update, delete on public.products to authenticated;
grant select, insert, update, delete on public.stock_movements to authenticated;
grant select, insert, update, delete on public.projects to authenticated;
grant select, insert, update, delete on public.payroll_runs to authenticated;
grant select, insert, update, delete on public.payslips to authenticated;
