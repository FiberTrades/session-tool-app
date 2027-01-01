-- Two-step sign-in (1 Jan 2027). A member who turned it on has a verified factor in auth.mfa_factors; from then on a
-- session that only gave the password (aal1) gets nothing: not through the API or an RPC (the pre-request check below, one
-- place for all of them), not through Realtime (the restrictive policies), and not as the admin (st_is_admin).
-- A member without a factor is never affected. The EA and the cloud server do not use a member's session at all.

create or replace function public.st_mfa_ok() returns boolean
language sql stable security definer set search_path to '' as $$
  select coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
      or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status::text = 'verified');
$$;
revoke all on function public.st_mfa_ok() from public;
grant execute on function public.st_mfa_ok() to anon, authenticated, service_role;

-- PostgREST runs this before every request. 403 "mfa_required", never an empty answer: an empty journal would look like a new one.
create or replace function public.st_pre_request() returns void
language plpgsql stable security definer set search_path to '' as $$
begin
  if coalesce(auth.jwt() ->> 'role', '') <> 'authenticated' then return; end if;
  if coalesce(current_setting('request.path', true), '') = '/rpc/st_mfa_recover' then return; end if;
  if not public.st_mfa_ok() then
    raise sqlstate 'PT403' using message = 'mfa_required';
  end if;
end $$;
revoke all on function public.st_pre_request() from public;
grant execute on function public.st_pre_request() to anon, authenticated, service_role;

-- One recovery code per member, for a lost phone: kept as a hash, 80 random bits. Using it turns two-step sign-in off.
create table if not exists public.mfa_recovery (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  code_hash  text not null,
  created_at timestamptz not null default now()
);
alter table public.mfa_recovery enable row level security;
revoke all on public.mfa_recovery from anon, authenticated;

create or replace function public.st_mfa_new_recovery() returns text
language plpgsql security definer set search_path to '' as $$
declare c text; uid uuid := auth.uid();
begin
  if uid is null or coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then raise exception 'mfa_required'; end if;
  c := upper(encode(extensions.gen_random_bytes(10), 'hex'));
  insert into public.mfa_recovery (user_id, code_hash, created_at)
    values (uid, encode(extensions.digest(c, 'sha256'), 'hex'), now())
    on conflict (user_id) do update set code_hash = excluded.code_hash, created_at = now();
  return regexp_replace(c, '(.{5})(?=.)', '\1-', 'g');
end $$;
revoke all on function public.st_mfa_new_recovery() from public, anon;
grant execute on function public.st_mfa_new_recovery() to authenticated;

create or replace function public.st_mfa_recover(p_code text) returns boolean
language plpgsql security definer set search_path to '' as $$
declare uid uuid := auth.uid(); c text := upper(regexp_replace(coalesce(p_code, ''), '[^0-9A-Fa-f]', '', 'g'));
begin
  if uid is null or length(c) <> 20 then return false; end if;
  delete from public.mfa_recovery where user_id = uid and code_hash = encode(extensions.digest(c, 'sha256'), 'hex');
  if not found then return false; end if;
  delete from auth.mfa_factors where user_id = uid;
  return true;
end $$;
revoke all on function public.st_mfa_recover(text) from public, anon;
grant execute on function public.st_mfa_recover(text) to authenticated;

create or replace function public.st_is_admin() returns boolean
language sql stable security definer set search_path to 'public', 'auth' as $$
  select coalesce(lower(coalesce(auth.jwt() ->> 'email', '')) = 'be.o2@hotmail.com', false) and public.st_mfa_ok();
$$;

-- Realtime does not pass through PostgREST: the tables it sends, and the ones that matter most, check by themselves too.
do $$
declare t text;
begin
  foreach t in array array['messages','channel_messages','dm_messages','channel_reactions','dm_reactions','live_trades','live_sessions',
    'live_participants','live_messages','ea_settings','ea_settings_log','copy_refusals','member_notifications','order_events',
    'profiles','journals','journal_versions','cloud_mt5','trades_inbox'] loop
    execute format('drop policy if exists two_step on public.%I', t);
    execute format('create policy two_step on public.%I as restrictive for all to authenticated using ((select public.st_mfa_ok())) with check ((select public.st_mfa_ok()))', t);
  end loop;
end $$;
