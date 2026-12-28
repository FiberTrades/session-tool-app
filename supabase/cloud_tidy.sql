-- Dead accounts leave the cloud by themselves (22 Dec 2026, Nestor: "will the app now remove from the server accounts that are no longer
-- active?" ... "Yes, build it"). Three of the 12 places were an archived account and two expired demos. The rules:
--   refused   MT5's login refused by the broker for 7 days, the last refusal still fresh (a breached account the firm closed, an expired
--             demo, or a changed password - the 7 days are the member's time to fix that one): removed here.
--   archived  its journal account archived for a day (an archive pressed by mistake can be undone): only the server can tell whether a trade
--             is open, so cloud-agent hands it "leaving", the agent starts that MT5 once more, and only a fresh "0 positions, 0 orders" from
--             the broker answers {op:"gone"}. One not signed in for 7 days has nothing running to look after: removed here.
--   A breached account is never removed on the app's word (its rules can be typed wrong): the app asks the member.
-- Only the cloud's copy goes. The journal is never touched. The member is told (cloud_mt5_removed -> nudge-cron's cloudWatch).
alter table public.cloud_mt5 add column if not exists refused_since  timestamptz;
alter table public.cloud_mt5 add column if not exists down_since     timestamptz;
alter table public.cloud_mt5 add column if not exists archived_since timestamptz;
grant select (refused_since, down_since, archived_since) on public.cloud_mt5 to authenticated;

create or replace function public.st_cloud_mt5_since() returns trigger language plpgsql set search_path to 'public' as $$
begin
  if new.status = 'running' then new.refused_since := null; new.down_since := null;
  else
    new.down_since := coalesce(old.down_since, now());
    if new.status = 'error' and new.status_msg like 'MT5 could not sign in (%' then new.refused_since := coalesce(old.refused_since, now()); end if;
  end if;
  return new;
end $$;
drop trigger if exists cloud_mt5_since on public.cloud_mt5;
create trigger cloud_mt5_since before update of status on public.cloud_mt5 for each row execute function public.st_cloud_mt5_since();

create table if not exists public.cloud_mt5_removed (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users(id) on delete cascade,
  login      bigint not null,
  server     text not null,
  reason     text not null check (reason in ('refused', 'archived')),
  removed_at timestamptz not null default now(),
  told_at    timestamptz
);
create index if not exists cloud_mt5_removed_user on public.cloud_mt5_removed (user_id, removed_at desc);
alter table public.cloud_mt5_removed enable row level security;
revoke all on public.cloud_mt5_removed from anon, authenticated;
grant select on public.cloud_mt5_removed to authenticated;
drop policy if exists cloud_mt5_removed_own on public.cloud_mt5_removed;
create policy cloud_mt5_removed_own on public.cloud_mt5_removed for select to authenticated using (user_id = auth.uid());

-- the archived state, from the member's journal: the account this login is linked to
create or replace function public.st_cloud_login_archived(p_user uuid, p_login bigint) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.journals j, lateral jsonb_array_elements(case when jsonb_typeof(j.data->'accounts') = 'array' then j.data->'accounts' else '[]'::jsonb end) a
    where j.user_id = p_user and a->>'id' = j.data->'mt5LoginMap'->>(p_login::text) and a->>'status' = 'archived');
$$;
revoke all on function public.st_cloud_login_archived(uuid, bigint) from public, anon, authenticated;

create or replace function public.st_cloud_drop(p_id uuid, p_reason text) returns boolean
language plpgsql security definer set search_path to 'public' as $$
declare r public.cloud_mt5;
begin
  delete from public.cloud_mt5 where id = p_id returning * into r;
  if r.id is null then return false; end if;
  insert into public.cloud_mt5_removed (user_id, login, server, reason) values (r.user_id, r.login, r.server, p_reason);
  return true;
end $$;
revoke all on function public.st_cloud_drop(uuid, text) from public, anon, authenticated;

-- the agent's answer "no position, no order": still archived this second, for at least a day, or it stays
create or replace function public.st_cloud_gone(p_id uuid, p_host text) returns boolean
language plpgsql security definer set search_path to 'public' as $$
declare r public.cloud_mt5;
begin
  select * into r from public.cloud_mt5 where id = p_id and host_id = p_host;
  if r.id is null or r.archived_since is null or r.archived_since > now() - interval '1 day'
     or not public.st_cloud_login_archived(r.user_id, r.login) then return false; end if;
  return public.st_cloud_drop(p_id, 'archived');
end $$;
revoke all on function public.st_cloud_gone(uuid, text) from public, anon, authenticated;
grant execute on function public.st_cloud_gone(uuid, text) to service_role;

create or replace function public.st_cloud_tidy() returns int
language plpgsql security definer set search_path to 'public' as $$
declare r record; n int := 0;
begin
  update public.cloud_mt5 c set archived_since = case when x.a then now() end
    from (select id, public.st_cloud_login_archived(user_id, login) a from public.cloud_mt5) x
   where x.id = c.id and x.a is distinct from (c.archived_since is not null);
  for r in select id, case when refused_since is not null then 'refused' else 'archived' end why from public.cloud_mt5
            where (status = 'error' and refused_since is not null and status_at >= refused_since + interval '7 days')
               or (archived_since < now() - interval '7 days' and status <> 'running' and down_since < now() - interval '7 days') loop
    if public.st_cloud_drop(r.id, r.why) then n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke all on function public.st_cloud_tidy() from public, anon, authenticated;

create or replace function public.st_cloud_watch_due() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (
    select 1 from public.cloud_mt5
     where (status in ('running', 'starting') and coalesce(status_at, created_at) < now() - interval '10 minutes' and coalesce(alert_state, '') <> 'down')
        or (status = 'error' and coalesce(alert_state, '') <> 'error'
            and (coalesce(status_msg, '') not like 'The EA stopped answering%' or down_since < now() - interval '10 minutes'))   -- 28 Dec 2026: one that heals by itself is not told
        or (alert_state is not null and status = 'running' and status_at > now() - interval '2 minutes')
  ) or exists (select 1 from public.cloud_mt5_removed where told_at is null)
  or exists (
    select 1 from public.st_cloud_fleet() f
     where f.level > f.told or (f.level < f.told and f.used * 100 < f.cap * (f.told - 10))
  );
$$;
revoke all on function public.st_cloud_watch_due() from public, anon, authenticated;

select cron.schedule('st-cloud-tidy', '17 * * * *', 'select public.st_cloud_tidy()');
