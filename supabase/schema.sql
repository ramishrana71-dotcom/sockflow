-- ============================================================================
-- SockFlow - Supabase schema
-- Run this ONCE: Supabase dashboard -> SQL Editor -> New query -> paste -> Run.
-- Safe to re-run (uses "if not exists" / "create or replace"). Re-running on a
-- database from an older version upgrades it and keeps all existing data (it all
-- goes to the first Admin's factory).
-- ============================================================================

create extension if not exists pgcrypto;

-- ------------------------------------------------------------------ profiles
-- One row per login. role: Admin (an owner) | GM. ('Pending' is a leftover from
-- the old approval step; nobody becomes Pending any more.)
--
-- EVERY OWNER HAS THEIR OWN SEPARATE FACTORY. profiles.owner_id says whose
-- factory a login belongs to: an owner's owner_id is their own id, a GM's is the
-- owner who approved them. All business data carries the same owner_id and
-- row-level security shows each person only their owner's data.
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  email      text not null,
  role       text not null default 'Pending' check (role in ('Admin', 'GM', 'Pending')),
  created_at timestamptz not null default now()
);

-- Older versions allowed only one Admin - any number of owners is fine now.
drop index if exists public.profiles_one_admin;


-- Sign-up details (full name, username, phone, the role the person asked for).
alter table public.profiles add column if not exists full_name      text not null default '';
alter table public.profiles add column if not exists username       text;
alter table public.profiles add column if not exists phone          text not null default '';
alter table public.profiles add column if not exists requested_role text;
alter table public.profiles add column if not exists owner_id       uuid;
alter table public.profiles add column if not exists created_by     uuid;  -- the owner who approved / added this GM

-- A username can only be used once (case-insensitive). Older accounts have none.
create unique index if not exists profiles_username_unique
  on public.profiles (lower(username)) where username is not null;
create index if not exists profiles_owner_idx on public.profiles (owner_id);

-- New sign-up:
--  * asked for Admin  -> becomes an owner with a brand-new, empty factory of their own
--  * asked for GM     -> must name an existing owner (owner_username = that owner's
--                        username or e-mail); is a GM of that owner's factory at once
-- A GM can never pick a role or an owner by editing anything but the owner name,
-- (no approval step).
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  m       jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_req   text  := case when m->>'requested_role' in ('Admin', 'GM') then m->>'requested_role' else 'Admin' end;
  v_key   text  := lower(trim(coalesce(m->>'owner_username', '')));
  v_owner uuid;
begin
  if v_req = 'GM' then
    select id into v_owner from public.profiles
     where role = 'Admin' and v_key <> ''
       and (lower(username) = v_key or lower(email) = v_key)
     limit 1;
    if v_owner is null then raise exception 'No owner found with that username.'; end if;
  else
    v_owner := new.id;
  end if;

  insert into public.profiles (id, email, role, owner_id, full_name, username, phone, requested_role)
  values (
    new.id,
    new.email,
    case when v_req = 'Admin' then 'Admin' else 'GM' end,
    v_owner,
    left(coalesce(m->>'full_name', ''), 120),
    nullif(left(trim(coalesce(m->>'username', '')), 20), ''),
    left(coalesce(m->>'phone', ''), 30),
    v_req
  );
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Login screen helpers (usable before logging in).
-- Is this username still free?
create or replace function public.username_available(p_username text)
returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from public.profiles where lower(username) = lower(trim(p_username)));
$$;

-- Supabase signs in with an e-mail, so the app asks which e-mail belongs to a username.
create or replace function public.email_for_username(p_username text)
returns text language sql stable security definer set search_path = public as $$
  select email from public.profiles where lower(username) = lower(trim(p_username)) limit 1;
$$;

-- Does an owner with this username / e-mail exist? (GM sign-up asks this first.)
create or replace function public.owner_exists(p_key text)
returns boolean language sql stable security definer set search_path = public as $$
  select trim(coalesce(p_key, '')) <> '' and exists (
    select 1 from public.profiles
     where role = 'Admin'
       and (lower(username) = lower(trim(p_key)) or lower(email) = lower(trim(p_key))));
$$;

-- --------------------------------------------------------- permission helpers
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'Admin');
$$;

create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('Admin', 'GM'));
$$;

-- Whose factory is the logged-in person working in? (null for Pending / logged out)
create or replace function public.my_owner()
returns uuid language sql stable security definer set search_path = public as $$
  select owner_id from public.profiles where id = auth.uid() and role in ('Admin', 'GM');
$$;

create or replace function public.admin_exists()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where role = 'Admin');
$$;

-- An owner approves a GM request of THEIR OWN factory (or sets it back to Pending).
create or replace function public.set_user_role(p_id uuid, p_role text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only the Admin can do this.'; end if;
  if p_role not in ('GM', 'Pending') then raise exception 'Invalid role.'; end if;
  update public.profiles set role = p_role, created_by = auth.uid()
   where id = p_id and role <> 'Admin' and owner_id = public.my_owner();
  if not found then raise exception 'Account not found.'; end if;
end $$;

-- An owner removes a GM login of their own factory completely.
create or replace function public.remove_user(p_id uuid)
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  if not public.is_admin() then raise exception 'Only the Admin can do this.'; end if;
  if p_id = auth.uid() then raise exception 'You cannot remove your own account.'; end if;
  if exists (select 1 from public.profiles where id = p_id and role = 'Admin') then
    raise exception 'The Admin account cannot be removed.';
  end if;
  if not exists (select 1 from public.profiles where id = p_id and owner_id = public.my_owner()) then
    raise exception 'Account not found.';
  end if;
  delete from auth.users where id = p_id;
end $$;

-- ------------------------------------------------------------------- tables
create table if not exists public.raw_materials (
  id           uuid primary key default gen_random_uuid(),
  name         text not null,
  qty_kg       numeric(14,3) not null check (qty_kg >= 0),
  price_per_kg numeric(14,2) not null check (price_per_kg >= 0),
  created_at   timestamptz not null default now()
);

create table if not exists public.customers (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  phone      text not null default '',
  address    text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.productions (
  id              uuid primary key default gen_random_uuid(),
  prod_date       date not null,
  article         text not null,
  machine         text not null,
  total_pairs     int  not null check (total_pairs > 0),
  accepted_pairs  int  not null check (accepted_pairs >= 0),
  defective_pairs int  not null check (defective_pairs >= 0),
  transferred     boolean not null default true,
  created_at      timestamptz not null default now(),
  check (accepted_pairs + defective_pairs = total_pairs)
);

create table if not exists public.orders (
  id            uuid primary key default gen_random_uuid(),
  customer_id   uuid not null references public.customers(id) on delete restrict,
  customer_name text not null,
  article       text not null,
  pairs         int  not null check (pairs > 0),
  amount        numeric(14,2) not null check (amount >= 0),
  order_date    date not null,
  created_at    timestamptz not null default now()
);

create sequence if not exists public.invoice_seq;

create table if not exists public.dispatches (
  id            uuid primary key default gen_random_uuid(),
  invoice_no    text not null,   -- NOT unique: one invoice can carry many items
  tracking      text not null default '',
  dispatch_date date not null,
  customer_id   uuid not null references public.customers(id) on delete restrict,
  customer_name text not null,
  article       text not null,
  pairs         int  not null check (pairs > 0),
  amount        numeric(14,2) not null check (amount >= 0),
  order_id      uuid references public.orders(id) on delete restrict,
  created_at    timestamptz not null default now()
);

-- Manual finished-stock changes (+ add / - remove).
create table if not exists public.stock_adjustments (
  id         uuid primary key default gen_random_uuid(),
  article    text not null,
  pairs      int  not null check (pairs <> 0),
  note       text not null default '',
  adj_date   date not null,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);

create table if not exists public.activity (
  id         bigint generated always as identity primary key,
  message    text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.settings (
  key   text primary key,
  value text not null
);

-- ------------------------------------------------------ whose data is it?
-- Every business row belongs to one owner's factory.
alter table public.raw_materials     add column if not exists owner_id uuid;
alter table public.customers         add column if not exists owner_id uuid;
alter table public.productions       add column if not exists owner_id uuid;
alter table public.orders            add column if not exists owner_id uuid;
alter table public.dispatches        add column if not exists owner_id uuid;
alter table public.stock_adjustments add column if not exists owner_id uuid;
alter table public.activity          add column if not exists owner_id uuid;
alter table public.settings          add column if not exists owner_id uuid;

-- Upgrade from the single-factory version: everything that already exists
-- belongs to the first Admin.
do $$
declare v uuid; t text;
begin
  select id into v from public.profiles where role = 'Admin' order by created_at limit 1;
  if v is not null then
    update public.profiles set owner_id = id where role = 'Admin' and owner_id is null;
    update public.profiles set owner_id = v  where role <> 'Admin' and owner_id is null;
    foreach t in array array['raw_materials','customers','productions','orders','dispatches',
                             'stock_adjustments','activity','settings']
    loop
      execute format('update public.%I set owner_id = %L where owner_id is null', t, v);
    end loop;
  end if;
end $$;

-- There is no approval step any more: sign-ups that were still waiting become GMs.
update public.profiles set role = 'GM' where role = 'Pending' and owner_id is not null;

create index if not exists raw_materials_owner_idx     on public.raw_materials (owner_id);
create index if not exists customers_owner_idx         on public.customers (owner_id);
create index if not exists productions_owner_idx       on public.productions (owner_id);
create index if not exists orders_owner_idx            on public.orders (owner_id);
create index if not exists dispatches_owner_idx        on public.dispatches (owner_id);
create index if not exists stock_adjustments_owner_idx on public.stock_adjustments (owner_id);
create index if not exists activity_owner_idx          on public.activity (owner_id);

-- A customer name only has to be unique inside one factory.
drop index if exists public.customers_name_unique;
create unique index if not exists customers_owner_name_unique
  on public.customers (owner_id, lower(trim(name)));

-- Settings (business name) are per owner: the key is (owner_id, key).
do $$
begin
  if exists (select 1 from pg_constraint
              where conrelid = 'public.settings'::regclass and contype = 'p'
                and array_length(conkey, 1) = 1) then
    delete from public.settings where owner_id is null;   -- old unowned seed row
    alter table public.settings drop constraint settings_pkey;
    alter table public.settings add primary key (owner_id, key);
  end if;
end $$;

-- ------------------------------------------------- who entered each record
-- The database stamps every new row with the logged-in user (cannot be faked
-- from the app), so the Admin always sees which GM entered what.
alter table public.raw_materials     add column if not exists created_by uuid;
alter table public.raw_materials     add column if not exists created_by_name text not null default '';
alter table public.customers         add column if not exists created_by uuid;
alter table public.customers         add column if not exists created_by_name text not null default '';
alter table public.productions       add column if not exists created_by uuid;
alter table public.productions       add column if not exists created_by_name text not null default '';
alter table public.orders            add column if not exists created_by uuid;
alter table public.orders            add column if not exists created_by_name text not null default '';
alter table public.dispatches        add column if not exists created_by uuid;
alter table public.dispatches        add column if not exists created_by_name text not null default '';
alter table public.stock_adjustments add column if not exists created_by uuid;
alter table public.stock_adjustments add column if not exists created_by_name text not null default '';

create or replace function public.stamp_creator()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.created_by := auth.uid();
  new.created_by_name := coalesce((select coalesce(nullif(username, ''), email) from public.profiles where id = auth.uid()), '');
  new.owner_id := public.my_owner();      -- cannot be faked from the app
  return new;
end $$;

create or replace function public.stamp_owner()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.owner_id := public.my_owner();
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['raw_materials','customers','productions','orders','dispatches','stock_adjustments']
  loop
    execute format('drop trigger if exists stamp_creator on public.%I', t);
    execute format(
      'create trigger stamp_creator before insert on public.%I for each row execute function public.stamp_creator()', t);
  end loop;
  foreach t in array array['activity','settings']
  loop
    execute format('drop trigger if exists stamp_owner on public.%I', t);
    execute format(
      'create trigger stamp_owner before insert on public.%I for each row execute function public.stamp_owner()', t);
  end loop;
end $$;

-- An order may only point at a customer of the SAME factory.
create or replace function public.check_order_customer()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.customers c
                 where c.id = new.customer_id and c.owner_id = new.owner_id) then
    raise exception 'Customer not found.';
  end if;
  return new;
end $$;
drop trigger if exists zz_check_order_customer on public.orders;
create trigger zz_check_order_customer before insert or update of customer_id on public.orders
  for each row execute function public.check_order_customer();

-- ----------------------------------------------------------------------- RLS
alter table public.profiles          enable row level security;
alter table public.raw_materials     enable row level security;
alter table public.customers         enable row level security;
alter table public.productions       enable row level security;
alter table public.orders            enable row level security;
alter table public.dispatches        enable row level security;
alter table public.stock_adjustments enable row level security;
alter table public.activity          enable row level security;
alter table public.settings          enable row level security;

-- profiles: you can read your own row; an owner can also read the logins of
-- their own factory (their GMs and GM requests). Nobody can write directly
-- (only the functions above can).
drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select
  using (id = auth.uid() or (public.is_admin() and owner_id = public.my_owner()));

-- Staff (Admin + GM) work with the data of THEIR OWN factory only.
do $$
declare t text;
begin
  foreach t in array array['raw_materials','customers','productions','orders','stock_adjustments']
  loop
    execute format('drop policy if exists staff_all on public.%I', t);
    execute format(
      'create policy staff_all on public.%I for all using (public.is_staff() and owner_id = public.my_owner()) with check (public.is_staff() and owner_id = public.my_owner())', t);
  end loop;
end $$;

-- Dispatches can only be READ directly; they are created by create_dispatch().
drop policy if exists dispatches_read on public.dispatches;
create policy dispatches_read on public.dispatches for select
  using (public.is_staff() and owner_id = public.my_owner());

drop policy if exists activity_read on public.activity;
create policy activity_read on public.activity for select
  using (public.is_staff() and owner_id = public.my_owner());
drop policy if exists activity_add on public.activity;
create policy activity_add on public.activity for insert
  with check (public.is_staff() and owner_id = public.my_owner());

drop policy if exists settings_read on public.settings;
create policy settings_read on public.settings for select
  using (public.is_staff() and owner_id = public.my_owner());
drop policy if exists settings_write on public.settings;
create policy settings_write on public.settings for all
  using (public.is_admin() and owner_id = public.my_owner())
  with check (public.is_admin() and owner_id = public.my_owner());

-- Function access: logged-out users may only use the sign-up / login helpers.
revoke all on function public.admin_exists()  from public;
revoke all on function public.username_available(text) from public;
revoke all on function public.email_for_username(text)  from public;
revoke all on function public.owner_exists(text)        from public;
revoke all on function public.my_owner()                from public;
revoke all on function public.is_admin()      from public;
revoke all on function public.is_staff()      from public;
revoke all on function public.set_user_role(uuid, text) from public;
revoke all on function public.remove_user(uuid)         from public;
grant execute on function public.admin_exists()  to anon, authenticated;
grant execute on function public.username_available(text) to anon, authenticated;
grant execute on function public.email_for_username(text)  to anon, authenticated;
grant execute on function public.owner_exists(text)        to anon, authenticated;
grant execute on function public.my_owner()                to authenticated;
grant execute on function public.is_admin()      to authenticated;
grant execute on function public.is_staff()      to authenticated;
grant execute on function public.set_user_role(uuid, text) to authenticated;
grant execute on function public.remove_user(uuid)         to authenticated;

-- ------------------------------------------------------------------ dispatch
-- Atomic: checks stock + order balance and numbers the invoice in ONE
-- transaction, so two phones can never over-dispatch the same stock.
create or replace function public.create_dispatch(
  p_customer_id uuid,
  p_article     text,
  p_pairs       int,
  p_amount      numeric,
  p_tracking    text,
  p_date        date,
  p_order_id    uuid default null,
  p_invoice_no  text default null     -- reuse an invoice no. so many items share ONE invoice
) returns public.dispatches
language plpgsql security definer set search_path = public as $$
declare
  v_owner uuid := public.my_owner();
  v_key   text := lower(trim(p_article));
  v_cust  text;
  v_stock int;
  v_ord   public.orders;
  v_done  int;
  v_inv   text;
  v_row   public.dispatches;
begin
  if v_owner is null or not public.is_staff() then raise exception 'You do not have permission to dispatch.'; end if;
  if p_pairs <= 0  then raise exception 'Dispatch quantity must be greater than zero.'; end if;
  if p_amount < 0  then raise exception 'Bill amount cannot be negative.'; end if;

  perform pg_advisory_xact_lock(hashtext(v_owner::text || v_key));   -- serialise per factory + article

  select name into v_cust from public.customers where id = p_customer_id and owner_id = v_owner;
  if v_cust is null then raise exception 'Please select a customer.'; end if;

  select coalesce((select sum(accepted_pairs) from public.productions
                    where owner_id = v_owner and transferred and lower(trim(article)) = v_key), 0)
       + coalesce((select sum(pairs) from public.stock_adjustments
                    where owner_id = v_owner and lower(trim(article)) = v_key), 0)
       - coalesce((select sum(pairs) from public.dispatches
                    where owner_id = v_owner and lower(trim(article)) = v_key), 0)
    into v_stock;

  if p_pairs > v_stock then
    raise exception 'Insufficient stock: only % pairs of % available.', v_stock, p_article;
  end if;

  if p_order_id is not null then
    select * into v_ord from public.orders where id = p_order_id and owner_id = v_owner;
    if not found then raise exception 'Selected order no longer exists.'; end if;
    if lower(trim(v_ord.article)) <> v_key then
      raise exception 'Product does not match the selected order.';
    end if;
    select coalesce(sum(pairs), 0) into v_done from public.dispatches where order_id = p_order_id;
    if p_pairs > v_ord.pairs - v_done then
      raise exception 'Order only has % pairs remaining.', v_ord.pairs - v_done;
    end if;
  end if;

  if nullif(trim(p_invoice_no), '') is not null then
    -- Adding another item to an existing invoice: it must be this factory's and this customer's.
    if not exists (select 1 from public.dispatches
                    where owner_id = v_owner and invoice_no = trim(p_invoice_no) and customer_id = p_customer_id) then
      raise exception 'Invoice % does not belong to this customer.', p_invoice_no;
    end if;
    v_inv := trim(p_invoice_no);
  else
    v_inv := 'INV-' || to_char(p_date, 'YYYYMMDD') || '-' || lpad(nextval('public.invoice_seq')::text, 4, '0');
  end if;

  insert into public.dispatches
    (invoice_no, tracking, dispatch_date, customer_id, customer_name, article, pairs, amount, order_id)
  values
    (v_inv, coalesce(nullif(trim(p_tracking), ''), 'TRK' || v_inv), p_date, p_customer_id, v_cust,
     trim(p_article), p_pairs, p_amount, p_order_id)
  returning * into v_row;

  return v_row;
end $$;

revoke all on function public.create_dispatch(uuid, text, int, numeric, text, date, uuid, text) from public;
grant execute on function public.create_dispatch(uuid, text, int, numeric, text, date, uuid, text) to authenticated;

-- ---------------------------------------------------------------------- GRANTS
-- Newer Supabase projects do not give the "authenticated" (logged-in) role any
-- table privileges by default. RLS above still decides WHO may do WHAT.
grant usage on schema public to anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, update, delete on
  public.raw_materials, public.customers, public.productions,
  public.orders, public.stock_adjustments to authenticated;
grant select on public.dispatches to authenticated;
grant select, insert on public.activity to authenticated;
grant select, insert, update, delete on public.settings to authenticated;
grant usage, select on all sequences in schema public to authenticated;
