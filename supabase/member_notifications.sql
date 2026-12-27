-- The bell's list (22 Dec 2026, Nestor: "i get lots of notifications on my phone but then once they are gone there is no way to find them
-- again" ... "Build the bell"). Everything the server tells a member's phone - trades, nudges, price alerts, cloud MT5, the weekly summary - is
-- kept here for 30 days, also what the phone never showed (quiet hours, no device set up, already seen in the app: read_at is set then).
-- Community messages stay in Community. Written by the edge functions only (_shared/nudges.ts keep()).
create table if not exists public.member_notifications (
  id      bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  at      timestamptz not null default now(),
  kind    text not null,                       -- trade | nudge | news | alert | cloud | weekly
  title   text not null default '',
  body    text not null default '',
  ref     jsonb not null default '{}'::jsonb,  -- what it is about: { rule, ticket, sym, login }
  read_at timestamptz
);
create index if not exists member_notifications_user on public.member_notifications (user_id, at desc);
alter table public.member_notifications enable row level security;
revoke all on public.member_notifications from anon, authenticated;
grant select, update (read_at) on public.member_notifications to authenticated;
drop policy if exists member_notifications_read on public.member_notifications;
create policy member_notifications_read on public.member_notifications for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists member_notifications_mark on public.member_notifications;
create policy member_notifications_mark on public.member_notifications for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- a member deletes their own, one by one or all at once (27 Dec 2026)
grant delete on public.member_notifications to authenticated;
drop policy if exists member_notifications_delete on public.member_notifications;
create policy member_notifications_delete on public.member_notifications for delete to authenticated using (user_id = (select auth.uid()));

-- a type the member switched off is not kept either; quiet hours only silence the phone
create or replace function public.st_notif_wanted(p_user uuid, p_kind text) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select not st_is_user_banned(p_user) and coalesce((select case p_kind when 'nudge' then coalesce(p.nudge, true) when 'trade' then coalesce(p.trade, true) else true end
    from notification_prefs p where p.user_id = p_user), true);
$$;
revoke all on function public.st_notif_wanted(uuid, text) from public, anon, authenticated;
grant execute on function public.st_notif_wanted(uuid, text) to service_role;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'member_notifications') then
    alter publication supabase_realtime add table public.member_notifications;
  end if;
end $$;
select cron.schedule('member-notifications-cleanup', '23 3 * * *', $$delete from public.member_notifications where at < now() - interval '30 days'$$);
