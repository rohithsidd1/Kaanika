-- Attachments: public storage bucket for catalog/raw-material files
-- (PDFs, images, invoices, datasheets etc.). Public so the app can render
-- inline image previews without needing signed URLs.
--
-- The bucket creation is idempotent; the policies guard inserts/updates so
-- only authenticated users can upload or delete.

insert into storage.buckets (id, name, public)
values ('attachments', 'attachments', true)
on conflict (id) do update set public = excluded.public;

-- Storage policies. Existing policy named "authenticated_attachments_*" is
-- dropped first so re-running the migration is safe.
do $$
begin
  if exists (
    select 1 from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and policyname = 'authenticated_attachments_read'
  ) then
    drop policy "authenticated_attachments_read" on storage.objects;
  end if;
  if exists (
    select 1 from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and policyname = 'authenticated_attachments_write'
  ) then
    drop policy "authenticated_attachments_write" on storage.objects;
  end if;
end $$;

-- Public read (the bucket is public anyway, but keep a row-level policy so
-- listing via the API works for anonymous + authenticated alike).
create policy "authenticated_attachments_read"
  on storage.objects for select
  using (bucket_id = 'attachments');

-- Only authenticated users can write / update / delete.
create policy "authenticated_attachments_write"
  on storage.objects for all to authenticated
  using (bucket_id = 'attachments')
  with check (bucket_id = 'attachments');
