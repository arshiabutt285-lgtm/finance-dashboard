-- Finance Dashboard (general, live version) — Supabase schema
-- Run this whole file once in Supabase Dashboard > SQL Editor. Safe to re-run.
-- Every user sees ONLY their own rows (owner_id = auth.uid()).

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  currency text not null default 'PKR',
  created_at timestamptz not null default now()
);

create table if not exists public.accounts (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  type text not null default 'Bank',
  balance numeric not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.transactions (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  tx_date date not null default current_date,
  description text not null,
  category text not null default 'General',
  tx_type text not null default 'expense' check (tx_type in ('income','expense')),
  amount numeric not null default 0,
  account text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.invoices (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  client text not null,
  amount numeric not null default 0,
  due_date date not null default current_date,
  status text not null default 'pending' check (status in ('pending','paid','overdue')),
  created_at timestamptz not null default now()
);

create table if not exists public.bills (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  amount numeric not null default 0,
  due_date date not null default current_date,
  status text not null default 'pending' check (status in ('pending','paid','overdue')),
  created_at timestamptz not null default now()
);

create table if not exists public.budgets (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  category text not null,
  limit_amount numeric not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.payroll (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  salary numeric not null default 0,
  paid boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists transactions_owner_idx on public.transactions(owner_id, tx_date desc);
create index if not exists accounts_owner_idx on public.accounts(owner_id);
create index if not exists invoices_owner_idx on public.invoices(owner_id);
create index if not exists bills_owner_idx on public.bills(owner_id);
create index if not exists budgets_owner_idx on public.budgets(owner_id);
create index if not exists payroll_owner_idx on public.payroll(owner_id);

-- Auto-create profile on signup
create or replace function public.handle_new_finance_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email) values (new.id, new.email)
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_finance_user_created on auth.users;
create trigger on_finance_user_created
  after insert on auth.users
  for each row execute function public.handle_new_finance_user();

-- Row Level Security: owner-only CRUD on every table
do $$
declare t text;
begin
  foreach t in array array['accounts','transactions','invoices','bills','budgets','payroll']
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

alter table public.profiles enable row level security;
drop policy if exists "profiles own select" on public.profiles;
create policy "profiles own select" on public.profiles for select using (id = auth.uid());
drop policy if exists "profiles own update" on public.profiles;
create policy "profiles own update" on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());

-- Table privileges (REQUIRED — without GRANTs, queries fail with "permission denied")
grant select, insert, update, delete on public.accounts to authenticated;
grant select, insert, update, delete on public.transactions to authenticated;
grant select, insert, update, delete on public.invoices to authenticated;
grant select, insert, update, delete on public.bills to authenticated;
grant select, insert, update, delete on public.budgets to authenticated;
grant select, insert, update, delete on public.payroll to authenticated;
grant select, update on public.profiles to authenticated;

-- ===== Phase 1 accounting core (v2) — same as supabase-schema-v2.sql =====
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

-- ===== Phase 2 business features (v3) — same as supabase-schema-v3.sql =====
-- Finance Dashboard Phase 2 — Business Features (schema v3)
-- Run this whole file once in Supabase Dashboard > SQL Editor. Safe to re-run.
-- Adds: Customers, Vendors, invoice/bill line items, partial Payments,
-- Recurring templates, invoice/bill links + balances, transaction reconciled flag.
-- Existing data is kept. Every user sees ONLY their own rows (owner_id = auth.uid()).

create extension if not exists pgcrypto;

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  email text not null default '',
  phone text not null default '',
  address text not null default '',
  notes text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.vendors (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  email text not null default '',
  phone text not null default '',
  address text not null default '',
  notes text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.invoice_items (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  invoice_id uuid not null references public.invoices(id) on delete cascade,
  description text not null default 'Item',
  qty numeric not null default 1 check (qty > 0),
  rate numeric not null default 0 check (rate >= 0),
  created_at timestamptz not null default now()
);

create table if not exists public.bill_items (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  bill_id uuid not null references public.bills(id) on delete cascade,
  description text not null default 'Item',
  qty numeric not null default 1 check (qty > 0),
  rate numeric not null default 0 check (rate >= 0),
  created_at timestamptz not null default now()
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('invoice','bill')),
  invoice_id uuid references public.invoices(id) on delete cascade,
  bill_id uuid references public.bills(id) on delete cascade,
  amount numeric not null check (amount > 0),
  paid_date date not null default current_date,
  method text not null default 'Cash',
  journal_entry_id uuid references public.journal_entries(id) on delete set null,
  created_at timestamptz not null default now(),
  check ((kind = 'invoice' and invoice_id is not null) or (kind = 'bill' and bill_id is not null))
);

create table if not exists public.recurring_templates (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  tx_type text not null default 'expense' check (tx_type in ('income','expense')),
  category text not null default 'General',
  amount numeric not null check (amount > 0),
  frequency text not null default 'monthly' check (frequency in ('monthly','weekly')),
  next_date date not null default current_date,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

-- New columns on existing tables
alter table public.invoices add column if not exists customer_id uuid references public.customers(id) on delete set null;
alter table public.invoices add column if not exists tax_percent numeric not null default 0;
alter table public.invoices add column if not exists discount numeric not null default 0;
alter table public.invoices add column if not exists amount_paid numeric not null default 0;
alter table public.invoices add column if not exists issue_date date not null default current_date;
alter table public.invoices add column if not exists journal_entry_id uuid references public.journal_entries(id) on delete set null;

alter table public.bills add column if not exists vendor_id uuid references public.vendors(id) on delete set null;
alter table public.bills add column if not exists amount_paid numeric not null default 0;
alter table public.bills add column if not exists category text not null default 'Utilities';
alter table public.bills add column if not exists journal_entry_id uuid references public.journal_entries(id) on delete set null;

alter table public.transactions add column if not exists reconciled boolean not null default false;

-- Widen status values: invoices draft/sent/partial/paid/overdue, bills pending/partial/paid/overdue
alter table public.invoices drop constraint if exists invoices_status_check;
alter table public.invoices add constraint invoices_status_check
  check (status in ('draft','sent','partial','paid','overdue','pending'));
alter table public.bills drop constraint if exists bills_status_check;
alter table public.bills add constraint bills_status_check
  check (status in ('pending','partial','paid','overdue'));

create index if not exists customers_owner_idx on public.customers(owner_id);
create index if not exists vendors_owner_idx on public.vendors(owner_id);
create index if not exists invoice_items_owner_idx on public.invoice_items(owner_id);
create index if not exists invoice_items_invoice_idx on public.invoice_items(invoice_id);
create index if not exists bill_items_owner_idx on public.bill_items(owner_id);
create index if not exists bill_items_bill_idx on public.bill_items(bill_id);
create index if not exists payments_owner_idx on public.payments(owner_id, paid_date desc);
create index if not exists payments_invoice_idx on public.payments(invoice_id);
create index if not exists payments_bill_idx on public.payments(bill_id);
create index if not exists recurring_owner_idx on public.recurring_templates(owner_id, next_date);

-- Row Level Security: owner-only CRUD
do $$
declare t text;
begin
  foreach t in array array['customers','vendors','invoice_items','bill_items','payments','recurring_templates']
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
grant select, insert, update, delete on public.customers to authenticated;
grant select, insert, update, delete on public.vendors to authenticated;
grant select, insert, update, delete on public.invoice_items to authenticated;
grant select, insert, update, delete on public.bill_items to authenticated;
grant select, insert, update, delete on public.payments to authenticated;
grant select, insert, update, delete on public.recurring_templates to authenticated;

-- ===== Phase 3 team/audit/attachments/multi-currency (v4) — same as supabase-schema-v4.sql =====
-- Finance Dashboard Phase 3 — Team/Roles, Audit Log, Attachments, Multi-Currency, Tax (schema v4)
-- Run this whole file once in Supabase Dashboard > SQL Editor. Safe to re-run.
-- Existing data is kept.
--
-- HOW ACCESS WORKS (read before running):
-- * owner_id on every row = the WORKSPACE OWNER. The owner always has full
--   admin access to their own rows (finance_workspace_role returns 'admin'
--   when owner_id = auth.uid()) — this file can never lock the owner out.
-- * Invited team members (team_members) get access to the owner's workspace:
--     admin      = full access incl. delete + team management
--     accountant = read + create/update entries (no deleting business records;
--                  journal/item line deletes allowed only so edits can repost)
--     viewer     = read-only
-- * Invite flow: owner adds email+role (status 'pending'). NO email is sent
--   by this system. The member registers/logs in with that email, the app
--   calls claim_team_invites(), and the invite becomes 'active'.
-- * Attachments live in private Storage bucket 'receipts',
--   path = <workspace_owner_id>/<entity_type>/<entity_id>/<file>.

create extension if not exists pgcrypto;

-- ---------- Profiles: role mirror + exchange rates ----------
alter table public.profiles add column if not exists role text not null default 'admin';
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('admin','accountant','viewer'));
alter table public.profiles add column if not exists exchange_rates jsonb
  not null default '{"PKR":1,"USD":280,"EUR":300,"GBP":355}'::jsonb;

-- ---------- Team members ----------
create table if not exists public.team_members (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  owner_email text not null default '',
  email text not null,
  role text not null default 'viewer' check (role in ('admin','accountant','viewer')),
  status text not null default 'pending' check (status in ('pending','active')),
  member_user_id uuid references auth.users(id) on delete set null,
  invited_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index if not exists team_members_owner_email_uidx
  on public.team_members(owner_id, lower(email));
create index if not exists team_members_member_idx on public.team_members(member_user_id);
create index if not exists team_members_email_idx on public.team_members(lower(email));

-- ---------- Audit log ----------
create table if not exists public.audit_log (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  actor_email text not null default '',
  action text not null check (action in ('create','update','delete')),
  entity text not null,
  entity_id text,
  summary text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists audit_log_owner_idx on public.audit_log(owner_id, created_at desc);

-- ---------- Attachments (metadata; files in Storage bucket 'receipts') ----------
create table if not exists public.attachments (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  entity_type text not null check (entity_type in ('transaction','invoice','bill')),
  entity_id uuid not null,
  file_name text not null,
  storage_path text not null unique,
  mime_type text not null default '',
  size_bytes bigint not null default 0 check (size_bytes >= 0 and size_bytes <= 5242880),
  uploaded_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists attachments_owner_idx on public.attachments(owner_id);
create index if not exists attachments_entity_idx on public.attachments(entity_type, entity_id);

-- ---------- Multi-currency + bill tax columns ----------
-- currency = entry currency, exchange_rate = base-currency units per 1 unit,
-- base_amount = amount * exchange_rate (reports/journals use base_amount).
alter table public.transactions add column if not exists currency text not null default 'PKR';
alter table public.transactions add column if not exists exchange_rate numeric not null default 1;
alter table public.transactions add column if not exists base_amount numeric;
alter table public.invoices add column if not exists currency text not null default 'PKR';
alter table public.invoices add column if not exists exchange_rate numeric not null default 1;
alter table public.invoices add column if not exists base_amount numeric;
alter table public.bills add column if not exists currency text not null default 'PKR';
alter table public.bills add column if not exists exchange_rate numeric not null default 1;
alter table public.bills add column if not exists base_amount numeric;
alter table public.bills add column if not exists tax_percent numeric not null default 0;
alter table public.bills add column if not exists issue_date date not null default current_date;
alter table public.payments add column if not exists currency text not null default 'PKR';
alter table public.payments add column if not exists exchange_rate numeric not null default 1;
alter table public.payments add column if not exists base_amount numeric;

-- Backfill: existing rows were base-currency amounts, rate 1.
update public.transactions set base_amount = amount where base_amount is null;
update public.invoices     set base_amount = amount where base_amount is null;
update public.bills        set base_amount = amount where base_amount is null;
update public.payments     set base_amount = amount where base_amount is null;

-- ---------- Role helper (SECURITY DEFINER: reads team_members without RLS recursion) ----------
create or replace function public.finance_workspace_role(ws uuid)
returns text
language sql stable security definer set search_path = public as $$
  select case
    when ws is null then null
    when ws = auth.uid() then 'admin'   -- owner fallback: never locked out
    else (
      select tm.role from public.team_members tm
      where tm.owner_id = ws
        and (tm.member_user_id = auth.uid()
             or lower(tm.email) = lower(coalesce(auth.jwt() ->> 'email', '')))
      limit 1
    )
  end
$$;
revoke all on function public.finance_workspace_role(uuid) from public;
grant execute on function public.finance_workspace_role(uuid) to authenticated;

-- Claim pending invites matching my login email; returns how many were linked.
create or replace function public.claim_team_invites()
returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update public.team_members
     set member_user_id = auth.uid(), status = 'active'
   where member_user_id is null
     and lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''));
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.claim_team_invites() from public;
grant execute on function public.claim_team_invites() to authenticated;

-- ---------- RLS: owner OR team member by role, on every data table ----------
do $$
declare t text;
begin
  foreach t in array array[
    'accounts','transactions','invoices','bills','budgets','payroll',
    'chart_accounts','journal_entries','journal_lines',
    'customers','vendors','invoice_items','bill_items','payments',
    'recurring_templates','audit_log','attachments']
  loop
    execute format('alter table public.%I enable row level security', t);
    -- drop old owner-only policies (v1-v3) and any previous v4 policies
    execute format('drop policy if exists "%s owner select" on public.%I', t, t);
    execute format('drop policy if exists "%s owner insert" on public.%I', t, t);
    execute format('drop policy if exists "%s owner update" on public.%I', t, t);
    execute format('drop policy if exists "%s owner delete" on public.%I', t, t);
    execute format('drop policy if exists "%s workspace select" on public.%I', t, t);
    execute format('drop policy if exists "%s workspace insert" on public.%I', t, t);
    execute format('drop policy if exists "%s workspace update" on public.%I', t, t);
    execute format('drop policy if exists "%s workspace delete" on public.%I', t, t);
    -- read: any workspace role (admin/accountant/viewer) or the owner
    execute format(
      'create policy "%s workspace select" on public.%I for select
         using (public.finance_workspace_role(owner_id) is not null)', t, t);
    -- create/update: admin or accountant (viewer is read-only)
    execute format(
      'create policy "%s workspace insert" on public.%I for insert
         with check (public.finance_workspace_role(owner_id) in (''admin'',''accountant''))', t, t);
    execute format(
      'create policy "%s workspace update" on public.%I for update
         using (public.finance_workspace_role(owner_id) in (''admin'',''accountant''))
         with check (public.finance_workspace_role(owner_id) in (''admin'',''accountant''))', t, t);
    -- delete: admin only, EXCEPT journal/item lines where accountant delete is
    -- needed internally so editing an entry can repost its journal/items.
    if t in ('journal_entries','journal_lines','invoice_items','bill_items') then
      execute format(
        'create policy "%s workspace delete" on public.%I for delete
           using (public.finance_workspace_role(owner_id) in (''admin'',''accountant''))', t, t);
    else
      execute format(
        'create policy "%s workspace delete" on public.%I for delete
           using (public.finance_workspace_role(owner_id) = ''admin'')', t, t);
    end if;
  end loop;
end $$;

-- ---------- team_members RLS ----------
alter table public.team_members enable row level security;
drop policy if exists "team_members select" on public.team_members;
create policy "team_members select" on public.team_members for select
  using (owner_id = auth.uid()
         or member_user_id = auth.uid()
         or lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
         or public.finance_workspace_role(owner_id) = 'admin');
drop policy if exists "team_members insert" on public.team_members;
create policy "team_members insert" on public.team_members for insert
  with check (public.finance_workspace_role(owner_id) = 'admin');
drop policy if exists "team_members update" on public.team_members;
create policy "team_members update" on public.team_members for update
  using (public.finance_workspace_role(owner_id) = 'admin')
  with check (public.finance_workspace_role(owner_id) = 'admin');
drop policy if exists "team_members delete" on public.team_members;
create policy "team_members delete" on public.team_members for delete
  using (public.finance_workspace_role(owner_id) = 'admin');

-- ---------- profiles RLS: own profile + workspace owner profile (currency/rates) ----------
alter table public.profiles enable row level security;
drop policy if exists "profiles own select" on public.profiles;
drop policy if exists "profiles workspace select" on public.profiles;
create policy "profiles workspace select" on public.profiles for select
  using (id = auth.uid() or public.finance_workspace_role(id) is not null);
drop policy if exists "profiles own update" on public.profiles;
create policy "profiles own update" on public.profiles for update
  using (id = auth.uid()) with check (id = auth.uid());

-- ---------- Storage bucket 'receipts' (private) + policies ----------
insert into storage.buckets (id, name, public)
values ('receipts', 'receipts', false)
on conflict (id) do nothing;

-- Path first folder must be the workspace owner uuid; role decides access.
drop policy if exists "receipts workspace select" on storage.objects;
create policy "receipts workspace select" on storage.objects for select
  using (bucket_id = 'receipts'
    and (storage.foldername(name))[1] ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    and public.finance_workspace_role(((storage.foldername(name))[1])::uuid) is not null);
drop policy if exists "receipts workspace insert" on storage.objects;
create policy "receipts workspace insert" on storage.objects for insert
  with check (bucket_id = 'receipts'
    and (storage.foldername(name))[1] ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    and public.finance_workspace_role(((storage.foldername(name))[1])::uuid) in ('admin','accountant'));
drop policy if exists "receipts workspace update" on storage.objects;
create policy "receipts workspace update" on storage.objects for update
  using (bucket_id = 'receipts'
    and (storage.foldername(name))[1] ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    and public.finance_workspace_role(((storage.foldername(name))[1])::uuid) in ('admin','accountant'))
  with check (bucket_id = 'receipts'
    and (storage.foldername(name))[1] ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    and public.finance_workspace_role(((storage.foldername(name))[1])::uuid) in ('admin','accountant'));
drop policy if exists "receipts workspace delete" on storage.objects;
create policy "receipts workspace delete" on storage.objects for delete
  using (bucket_id = 'receipts'
    and (storage.foldername(name))[1] ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    and public.finance_workspace_role(((storage.foldername(name))[1])::uuid) = 'admin');

-- ---------- Table privileges (REQUIRED — without GRANTs: "permission denied") ----------
grant select, insert, update, delete on public.team_members to authenticated;
grant select, insert, update, delete on public.audit_log to authenticated;
grant select, insert, update, delete on public.attachments to authenticated;
grant select, update on public.profiles to authenticated;

-- ============================================================
-- Phase 4+5 (schema v5) appended — same content as supabase-schema-v5.sql
-- ============================================================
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
