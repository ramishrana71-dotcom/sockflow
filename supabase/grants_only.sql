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
