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
