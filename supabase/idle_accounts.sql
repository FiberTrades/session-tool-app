-- A prop firm account about to be closed for inactivity (29 Dec 2026: a member's OneFunded account was closed for it, nobody had been told.
-- Nestor: "Yes, build it"). The firm's limit is kept per firm in firm_lookups; the member is told twice: a week before the last trading day
-- that still saves the account, then in its last two days. A prop firm whose limit isn't known: once, after 21 days without a trade.
--   idle      { "eval": 60, "funded": 30 }  calendar days without a trade before the firm closes it (funded also covers instant funding)
--   idle_url  the firm's own page that says so
-- Only an account the server can see trading is judged: its EA heard from in the last 3 days, not archived, not kept separate, nudges on.
-- The last trade is the last one OPENED (FTMO counts openings), so the date given is never too late. None at all: since the cloud account was added.
alter table public.firm_lookups add column if not exists idle jsonb, add column if not exists idle_url text;
update public.firm_lookups set idle = '{"eval":30,"funded":30}', idle_url = 'https://cdn.ftmo.com/docs/terms-and-conditions/b1d80f4da76c4bd4bcd42a5807727e34' where firm = 'FTMO' and idle is null;
update public.firm_lookups set idle = '{"eval":60,"funded":30}', idle_url = 'https://help.onefunded.com/inactivity-rule/' where firm = 'OneFunded' and idle is null;
update public.firm_lookups set idle = '{"eval":30,"funded":30}', idle_url = 'https://help.tttmarkets.com/help/2-step-challenge/account-activation-inactivity-policy' where firm = 'TTT' and idle is null;
update public.firm_lookups set idle = '{"eval":30,"funded":30}', idle_url = 'https://help.tradeifyfx.co/en/articles/16976076-trading-rules-overview' where firm = 'Tradeify' and idle is null;

-- told once a step for each quiet spell: a new trade changes last_at, and so starts again
create table if not exists public.idle_told (
  user_id uuid not null references auth.users(id) on delete cascade,
  login   text not null,
  last_at timestamptz not null,
  step    int  not null,
  told_at timestamptz not null default now(),
  primary key (user_id, login, last_at, step)
);
alter table public.idle_told enable row level security;
revoke all on public.idle_told from anon, authenticated;

-- the last weekday before p_day that isn't Christmas or New Year's Day
create or replace function public.st_trade_day_before(p_day date) returns date language plpgsql immutable set search_path to 'public' as $$
declare d date := p_day - 1;
begin
  while extract(isodow from d) > 5 or to_char(d, 'MMDD') in ('1225', '0101') loop d := d - 1; end loop;
  return d;
end $$;

-- a time zone Postgres knows, else the other. Not pg_timezone_names: that view reads every zone file, and took this to 50 seconds
create or replace function public.st_tz_or(p_tz text, p_else text) returns text language plpgsql stable set search_path to 'public' as $$
begin
  if coalesce(p_tz, '') = '' then return p_else; end if;
  perform now() at time zone p_tz; return p_tz;
exception when others then return p_else;
end $$;

create or replace function public.st_idle_state(p_now timestamptz default now())
returns table (user_id uuid, login text, name text, firm text, es boolean, tz text, never boolean, last_at timestamptz, days int, trade_by date, left_days int, idle_days int, step int)
language sql stable security definer set search_path to 'public' as $$
  with js as materialized (
    select j.user_id, jsonb_path_query_first(j.data, '$.accounts') accs, jsonb_path_query_first(j.data, '$.mt5LoginMap') map, jsonb_path_query_first(j.data, '$.settings') st
      from public.journals j where exists (select 1 from public.ea_settings s where s.user_id = j.user_id and s.updated_at > p_now - interval '3 days')
  ), jt as materialized (
    select js.user_id, js.accs, js.map, js.st->>'lang' = 'es' es, public.st_tz_or(js.st->>'tz', 'Europe/London') tz from js where coalesce(js.st->'nudges'->>'on', '') <> 'false'
  ), acc as materialized (
    select jt.user_id, a.value->>'name' name, a.value->>'kind' kind, a.value->>'program' program, m.key login, jt.es, jt.tz
      from jt, lateral jsonb_array_elements(case when jsonb_typeof(jt.accs) = 'array' then jt.accs else '[]'::jsonb end) a,
           lateral jsonb_each_text(case when jsonb_typeof(jt.map) = 'object' then jt.map else '{}'::jsonb end) m
     where m.value = a.value->>'id' and coalesce(a.value->>'status', 'active') = 'active' and coalesce(a.value->>'separate', '') <> 'true'
  ), seen as (
    select acc.*, e.company, e.server,
           case when e.company || ' ' || e.server ~* 'ftmo' then 'FTMO'
                else regexp_replace(split_part(regexp_replace(e.company, '^the\s+', '', 'i'), ' ', 1), '[^[:alnum:]&.''-]', '', 'g') end firm
      from acc join lateral (
        select coalesce(s.settings->>'company', '') company, coalesce(s.settings->>'server', '') server from public.ea_settings s
         where s.user_id = acc.user_id and s.login::text = acc.login and s.updated_at > p_now - interval '3 days' order by s.updated_at desc limit 1) e on true
     where not exists (select 1 from public.cloud_mt5 c where c.user_id = acc.user_id and c.login::text = acc.login and c.refused_since is not null)
  ), lim as materialized (
    select seen.*, f.is_prop,
           (f.idle->>case when seen.program = 'instant' or coalesce(seen.name, '') ~* '[-–—]\s*funded\s*$' then 'funded' else 'eval' end)::int days,
           (select max(t.open_time) from public.trades_inbox t where t.token = seen.user_id and t.login::text = seen.login) t1,
           (select max(n.opened_at) from public.nudge_trades n where n.user_id = seen.user_id and n.login = seen.login) t2,
           (select min(c.created_at) from public.cloud_mt5 c where c.user_id = seen.user_id and c.login::text = seen.login) t0
      from seen left join public.firm_lookups f on f.firm = seen.firm
     where seen.firm <> '' and (seen.kind = 'challenge' or (seen.kind is null and f.is_prop))
  ), at as (
    select lim.*, (t1 is null and t2 is null) never, coalesce(greatest(t1, t2), t0) last_at from lim where is_prop is distinct from false
  ), due as materialized (
    select at.*, (p_now at time zone tz)::date today, public.st_trade_day_before((last_at at time zone tz)::date + days) by_day,
           (p_now at time zone tz)::date - (last_at at time zone tz)::date idle_n
      from at where last_at is not null
  )
  select user_id, login, coalesce(nullif(name, ''), login), firm, coalesce(es, false), tz, never, last_at, days, by_day, by_day - today, idle_n,
         case when days is null then case when idle_n >= 21 then 21 end
              when by_day < today then null when by_day - today <= 2 then 2 when by_day - today <= 7 then 7 end
    from due;
$$;
revoke all on function public.st_idle_state(timestamptz) from public, anon, authenticated;
grant execute on function public.st_idle_state(timestamptz) to service_role;

-- what is to be told now: in the member's daytime, and not told yet
create or replace function public.st_idle_due(p_now timestamptz default now())
returns table (user_id uuid, login text, name text, firm text, es boolean, never boolean, last_at timestamptz, days int, trade_by date, left_days int, idle_days int, step int, last_day date)
language sql stable security definer set search_path to 'public' as $$
  select s.user_id, s.login, s.name, s.firm, s.es, s.never, s.last_at, s.days, s.trade_by, s.left_days, s.idle_days, s.step, (s.last_at at time zone s.tz)::date
    from public.st_idle_state(p_now) s
   where s.step is not null and extract(hour from p_now at time zone s.tz) between 9 and 19
     and not exists (select 1 from public.idle_told t where t.user_id = s.user_id and t.login = s.login and t.last_at = s.last_at and t.step <= s.step);
$$;
revoke all on function public.st_idle_due(timestamptz) from public, anon, authenticated;
grant execute on function public.st_idle_due(timestamptz) to service_role;

create or replace function public.st_idle_tick() returns void language plpgsql security definer set search_path to 'public' as $$
declare k text;
begin
  if not exists (select 1 from public.st_idle_due()) then return; end if;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'nudge_cron_key';
  perform net.http_post(url := 'https://figozyxoyobixadhqewr.supabase.co/functions/v1/nudge-cron', headers := jsonb_build_object('content-type', 'application/json', 'x-cron-key', k),
                        body := '{"mode":"idle"}'::jsonb, timeout_milliseconds := 60000);
end $$;
revoke all on function public.st_idle_tick() from public, anon, authenticated;
select cron.schedule('st-idle-check', '12 * * * *', 'select public.st_idle_tick()');
