-- Switches the check in supabase/two_step.sql on. Off again at once: alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';
alter role authenticator set pgrst.db_pre_request = 'public.st_pre_request';
notify pgrst, 'reload config';
