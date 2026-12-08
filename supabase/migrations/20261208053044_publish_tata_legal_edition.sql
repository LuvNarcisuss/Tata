insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('tata-legal', 'tata-legal', true, 1048576, array['application/pdf']);

-- The initial publisher session can insert exactly these two new objects.
create policy tata_publish_legal_20261208 on storage.objects for insert to authenticated
with check (bucket_id = 'tata-legal'
    and name in ('2026-12-08/TermsOfService.pdf', '2026-12-08/PrivacyPolicy.pdf')
    and (select auth.jwt() ->> 'session_id') = '127067e6-1908-47d5-8b87-386099fbbc0b'
    and now() < timestamptz '2026-12-08T05:42:26+00:00');
