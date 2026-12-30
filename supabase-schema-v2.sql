-- Finance Dashboard Phase 1 — Real Accounting Core (schema v2)
-- Run this whole file once in Supabase Dashboard > SQL Editor. Safe to re-run.
-- Adds: Chart of Accounts, double-entry Journal, General Ledger source tables.
-- Every user sees ONLY their own rows (owner_id = auth.uid()).

create extension if not exists pgcrypto;

create table if not exists public.chart_accounts (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  code text not null,
  name text not null,
  account_type text not null check (account_type in ('Asset','Liability','Equity','Income','Expense')),
  normal_balance text not null check (normal_balance in ('Debit','Credit')),
  created_at timestamptz not null default now(),
  unique (owner_id, code)
);

create table if not exists public.journal_entries (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  entry_date date not null default current_date,
  memo text not null default '',
  source text not null default 'manual',
  created_at timestamptz not null default now()
);

create table if not exists public.journal_lines (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  entry_id uuid not null references public.journal_entries(id) on delete cascade,
  account_id uuid not null references public.chart_accounts(id) on delete restrict,
  debit numeric not null default 0 check (debit >= 0),
  credit numeric not null default 0 check (credit >= 0),
  created_at timestamptz not null default now(),
  check (not (debit > 0 and credit > 0)),
  check (debit > 0 or credit > 0)
);

-- Link transactions to a stable account id + their journal entry (snapshot name kept in `account`)
alter table public.transactions add column if not exists account_id uuid;
alter table public.transactions add column if not exists journal_entry_id uuid references public.journal_entries(id) on delete set null;

create index if not exists chart_accounts_owner_idx on public.chart_accounts(owner_id, code);
create index if not exists journal_entries_owner_idx on public.journal_entries(owner_id, entry_date desc);
create index if not exists journal_lines_owner_idx on public.journal_lines(owner_id);
create index if not exists journal_lines_entry_idx on public.journal_lines(entry_id);
create index if not exists journal_lines_account_idx on public.journal_lines(account_id);

-- Row Level Security: owner-only CRUD
do $$
declare t text;
begin
  foreach t in array array['chart_accounts','journal_entries','journal_lines']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "%s owner select" on public.%I', t, t);
    execute format('create policy "%s owner select" on public.%I for select using (owner_id = auth.uid())', t, t);
    execute format('drop policy if exists "%s owner insert" on public.%I', t, t);
    execute format('create policy "%s owner insert" on public.%I for insert with check (owner_id = auth.uid())', t, t);
    execute format('drop policy if exists "%s owner update" on public.%I', t, t);
    execute format('create policy "%s owner update" on public.%I for update using (owner_id = auth.uid()) with check (owner_id = auth.uid())', t, t);
    execute format('drop policy if exists "%s owner delete" on public.%I', t, t);
    execute format('create policy "%s owner delete" on public.%I for delete using (owner_id = auth.uid())', t, t);
  end loop;
end $$;

-- Table privileges (REQUIRED — without GRANTs, queries fail with "permission denied")
grant select, insert, update, delete on public.chart_accounts to authenticated;
grant select, insert, update, delete on public.journal_entries to authenticated;
grant select, insert, update, delete on public.journal_lines to authenticated;
