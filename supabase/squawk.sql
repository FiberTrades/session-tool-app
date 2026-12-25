-- The squawk bar's headlines (25 Dec 2026, Nestor: "cant you build the economic squawk and the headlines?"). Written by the edge function
-- squawk-feed from official sources; every signed-in member reads the same lines. keep=false: seen, not market news. Kept 14 days.
create table if not exists public.squawk_lines (
  id         bigint generated always as identity primary key,
  guid       text not null unique,
  src        text not null,
  title      text not null,
  url        text not null,
  at         timestamptz not null,
  created_at timestamptz not null default now(),
  keep       boolean not null default false,
  hot        boolean not null default false,
  en         text not null default '',
  es         text not null default ''
);
create index if not exists squawk_lines_kept on public.squawk_lines (id desc) where keep;
alter table public.squawk_lines enable row level security;
revoke all on public.squawk_lines from anon, authenticated;
grant select on public.squawk_lines to authenticated;
drop policy if exists squawk_lines_read on public.squawk_lines;
create policy squawk_lines_read on public.squawk_lines for select to authenticated using (keep);
select cron.schedule('squawk-cleanup', '41 3 * * *', $$delete from public.squawk_lines where at < now() - interval '14 days'$$);

-- st_minute_tick (minute_tick.sql) calls the reader: every minute Monday to Friday, every five at the weekend. Its live definition is newer than
-- the file, so the block is put in before its last "end".
do $do$
declare d text := pg_get_functiondef('public.st_minute_tick()'::regprocedure);
begin
  if position('squawk-feed' in d) = 0 then
    d := regexp_replace(d, '\nend\s*\n\$function\$', E'\n\n  begin\n    -- the squawk bar''s headlines (25 Dec 2026)\n    if extract(isodow from now()) < 6 or mi % 5 = 0 then\n      perform net.http_post(url := base || ''squawk-feed'', headers := hdr, body := ''{}''::jsonb, timeout_milliseconds := 90000);\n    end if;\n  exception when others then raise warning ''st_minute_tick squawk-feed: %'', sqlerrm;\n  end;\nend\n$function$');
    if position('squawk-feed' in d) = 0 then raise exception 'st_minute_tick: end not found'; end if;
    execute d;
  end if;
end $do$;
