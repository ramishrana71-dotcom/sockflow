-- SockFlow update: ONE invoice can now carry MANY items for a customer.
-- Run this ONCE in Supabase -> SQL Editor -> New query -> Run.
-- It is safe: no data is deleted and old invoices keep working.

-- 1) An invoice number may now repeat (one row per item on the same invoice).
alter table public.dispatches drop constraint if exists dispatches_invoice_no_key;
create index if not exists dispatches_invoice_no_idx on public.dispatches (invoice_no);

-- 2) Replace the dispatch function with one that can attach items to an existing invoice.
drop function if exists public.create_dispatch(uuid, text, int, numeric, text, date, uuid);

create or replace function public.create_dispatch(
  p_customer_id uuid,
  p_article     text,
  p_pairs       int,
  p_amount      numeric,
  p_tracking    text,
  p_date        date,
  p_order_id    uuid default null,
  p_invoice_no  text default null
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

  perform pg_advisory_xact_lock(hashtext(v_owner::text || v_key));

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
