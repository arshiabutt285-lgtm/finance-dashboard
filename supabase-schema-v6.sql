-- Finance Dashboard Phase 6 — Multi-business workspaces + Auto late-payment reminders
-- Run this whole file once in Supabase Dashboard > SQL Editor. Safe to re-run.
-- Existing data is kept: a default "My Business" is created per workspace owner
-- and all existing rows are assigned to it. Requires Phase 3 (v4) workspace-role RLS.
-- One purchase, many businesses (restaurant / clinic / agency / shop / general):
-- every data row carries business_id and the app filters by the selected business.
-- Team roles stay workspace-level (admin/accountant/viewer across all businesses).

create extension if not exists pgcrypto;

-- ---------- Businesses ----------
create table if not exists public.businesses (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  business_type text not null default 'general'
    check (business_type in ('general','restaurant','clinic','agency','shop','other')),
  currency text not null default 'PKR',
  created_at timestamptz not null default now()
);
create index if not exists businesses_owner_idx on public.businesses(owner_id, created_at);

-- Default business for every existing workspace owner (idempotent)
insert into public.businesses (owner_id, name, business_type, currency)
select distinct t.owner_id, 'My Business', 'general', 'PKR'
from (
  select owner_id from public.transactions
  union select owner_id from public.invoices
  union select owner_id from public.chart_accounts
  union select id from public.profiles
) t
where not exists (select 1 from public.businesses b where b.owner_id = t.owner_id);

-- ---------- business_id on every data table + backfill ----------
do $$
declare t text;
begin
  foreach t in array array[
    'accounts','transactions','invoices','bills','budgets','payroll',
    'chart_accounts','journal_entries','journal_lines',
    'customers','vendors','invoice_items','bill_items','payments',
    'recurring_templates','audit_log','attachments',
    'products','stock_movements','projects','payroll_runs','payslips']
  loop
    execute format(
      'alter table public.%I add column if not exists business_id uuid references public.businesses(id) on delete cascade', t);
    -- assign legacy rows to the owner's first (default) business
    execute format(
      'update public.%I x set business_id = (
         select b.id from public.businesses b
         where b.owner_id = x.owner_id order by b.created_at limit 1)
       where x.business_id is null', t);
    execute format(
      'create index if not exists %I on public.%I(owner_id, business_id)',
      t || '_owner_business_idx', t);
  end loop;
end $$;

-- ---------- Auto late-payment reminders ----------
alter table public.invoices add column if not exists last_reminder_at timestamptz;
alter table public.invoices add column if not exists reminder_count integer not null default 0;
alter table public.profiles add column if not exists reminder_enabled boolean not null default true;
alter table public.profiles add column if not exists reminder_days text not null default '1,7,14';

-- ---------- RLS: businesses follow the same workspace-role pattern ----------
alter table public.businesses enable row level security;
drop policy if exists "businesses workspace select" on public.businesses;
create policy "businesses workspace select" on public.businesses for select
  using (public.finance_workspace_role(owner_id) is not null);
drop policy if exists "businesses workspace insert" on public.businesses;
create policy "businesses workspace insert" on public.businesses for insert
  with check (public.finance_workspace_role(owner_id) in ('admin','accountant'));
drop policy if exists "businesses workspace update" on public.businesses;
create policy "businesses workspace update" on public.businesses for update
  using (public.finance_workspace_role(owner_id) in ('admin','accountant'))
  with check (public.finance_workspace_role(owner_id) in ('admin','accountant'));
drop policy if exists "businesses workspace delete" on public.businesses;
create policy "businesses workspace delete" on public.businesses for delete
  using (public.finance_workspace_role(owner_id) = 'admin');

-- ---------- Table privileges (REQUIRED — without GRANTs: "permission denied") ----------
grant select, insert, update, delete on public.businesses to authenticated;
