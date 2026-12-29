-- Pending orders placed, moved, cancelled or expired (EA 9.26, 29 Dec 2026, Nestor: nudges for what is done by hand). Written by live-trade
-- only (event "order"); the app shows each as a trade alert, the server pushes it to the phone when no window showed it. Kept 7 days.
create table if not exists public.order_events (
  user_id uuid not null references auth.users(id) on delete cascade,
  login   text not null,
  ticket  text not null,
  act     text not null,              -- placed | moved | cancelled | expired
  kind    text not null,              -- buy_limit, sell_stop, ...
  symbol  text,
  price   numeric not null,
  digits  integer not null default 5,
  lots    numeric,
  at      timestamptz not null default now(),
  primary key (user_id, login, ticket, act)
);
alter table public.order_events enable row level security;
revoke all on public.order_events from anon, authenticated;
grant select on public.order_events to authenticated;
drop policy if exists order_events_own on public.order_events;
create policy order_events_own on public.order_events for select to authenticated using (user_id = (select auth.uid()));
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'order_events') then
    alter publication supabase_realtime add table public.order_events;
  end if;
end $$;
