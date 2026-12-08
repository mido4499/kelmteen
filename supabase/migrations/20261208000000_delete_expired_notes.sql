-- Deletes notes once they expire, so notes really only last a day (as the privacy policy says).
-- The app and widget already hide expired notes; this removes them from the database too.

create extension if not exists pg_cron;

-- Runs every hour, at minute 0. Scheduling under the same name again replaces the job.
select cron.schedule(
    'delete-expired-notes',
    '0 * * * *',
    $$delete from public.notes where expires_at < now()$$
);
