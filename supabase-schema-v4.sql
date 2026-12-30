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
