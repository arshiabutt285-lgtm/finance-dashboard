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
