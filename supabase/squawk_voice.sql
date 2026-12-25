-- The squawk's recordings (25 Dec 2026, Nestor: "i hate the voice you have use for the squawk" -> George and Alex). Public files: they hold nothing but
-- market news. Written only by the edge function squawk-voice, with the sentences recorded on our server (cloud/voice). Kept 3 days.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('squawk-voice', 'squawk-voice', true, 1048576, array['audio/mpeg'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.squawk_voice (
  file       text primary key,
  said       text not null,
  ms         integer,
  created_at timestamptz not null default now()
);
create index if not exists squawk_voice_at on public.squawk_voice (created_at);
alter table public.squawk_voice enable row level security;
revoke all on public.squawk_voice from anon, authenticated;
