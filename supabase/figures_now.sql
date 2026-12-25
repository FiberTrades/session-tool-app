-- Figures seconds after a release (25 Dec 2026, Nestor: "can i have the news break after a few seconds and not minutes"). See functions/figures-now.
-- 1) A figure read from its publisher is final: no later AI read changes it (the publisher revises next month, as the next release's "previous").
create or replace function public.calendar_events_actual_trg() returns trigger language plpgsql as $f$
begin
  if tg_op = 'UPDATE' then
    if old.actual is not null and (new.actual is null or old.actual_src = 'official') then
      new.actual := old.actual; new.actual_src := old.actual_src;
    elsif new.actual is not null and old.actual is null then
      new.actual_at := now();
    elsif new.actual is not null and old.actual is not null and new.actual is distinct from old.actual
          and public.st_fig_num(new.actual) is distinct from public.st_fig_num(old.actual) then
      new.actual_prev := old.actual;
      new.actual_at := now();
    end if;
  elsif new.actual is not null and new.actual_at is null then
    new.actual_at := now();
  end if;
  return new;
end $f$;

-- 2) The AI's web search, for everything figures-now does not read: four tries, the first ones sooner (+2, +5, +9, +15 minutes instead of +3, +8, +18).
create or replace function public.st_actuals_due(e calendar_events) returns boolean language sql stable as $f$
  select lower(coalesce(e.impact, '')) in ('high', 'medium')
     and coalesce(e.timed, true)
     and (coalesce(e.forecast, '') ~ '\d' or coalesce(e.previous, '') ~ '\d')
     and e.actual is null
     and e.at >  now() - interval '40 minutes'
     and e.quick_tries < 4
     and e.at <= now() - (array[interval '2 minutes', interval '5 minutes', interval '9 minutes', interval '15 minutes'])[e.quick_tries + 1]
     and (e.quick_last is null or e.quick_last < now() - interval '90 seconds');
$f$;

-- 3) Called at the minute of a release and two and four minutes later while a figure is missing; ten minutes before a US one, to note what BLS has.
do $do$
declare d text := pg_get_functiondef('public.st_minute_tick()'::regprocedure);
begin
  if position('figures-now' in d) = 0 then
    d := regexp_replace(d, '\nend\s*\n\$function\$', E'\n\n  begin\n    -- the figure from its publisher, seconds after the release (25 Dec 2026)\n    if exists (select 1 from public.calendar_events e where lower(e.impact) in (''high'', ''medium'') and coalesce(e.timed, true) and e.actual is null\n                 and e.currency in (''USD'', ''GBP'', ''CAD'', ''EUR'') and e.at <= now() and e.at > now() - interval ''5 minutes''\n                 and floor(extract(epoch from now() - e.at) / 60)::int in (0, 2, 4)) then\n      perform net.http_post(url := base || ''figures-now'', headers := hdr, body := ''{}''::jsonb, timeout_milliseconds := 140000);\n    end if;\n    if exists (select 1 from public.calendar_events e where e.currency = ''USD'' and lower(e.impact) in (''high'', ''medium'') and coalesce(e.timed, true)\n                 and e.title ~* ''CPI|PPI|Non-Farm|Unemployment Rate|Hourly Earnings|JOLTS'' and e.title !~* ''ADP'' and e.at > now() + interval ''9 minutes'' and e.at <= now() + interval ''10 minutes'') then\n      perform net.http_post(url := base || ''figures-now'', headers := hdr, body := ''{"mode":"warm"}''::jsonb, timeout_milliseconds := 30000);\n    end if;\n  exception when others then raise warning ''st_minute_tick figures-now: %'', sqlerrm;\n  end;\nend\n$function$');
    if position('figures-now' in d) = 0 then raise exception 'st_minute_tick: end not found'; end if;
    execute d;
  end if;
end $do$;
