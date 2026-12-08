-- Return identifiers only. Keep incident text, operator notes and reporter identities private.
create function tata_private.hidden_subjects() returns table(subject text)
language sql stable security definer set search_path='' as $$
 select r.subject from public.tata_reports r where auth.uid() is not null and
 (r.status='removed' or (r.status='open' and r.owner=auth.uid()))
 union select b.owner::text from public.tata_blocks b where b.target=auth.uid()::text
$$;
create function public.tata_hidden_subjects() returns table(subject text)
language sql stable security invoker set search_path='' as $$
 select * from tata_private.hidden_subjects()
$$;
revoke all on function tata_private.hidden_subjects(),public.tata_hidden_subjects() from public,anon;
grant execute on function tata_private.hidden_subjects(),public.tata_hidden_subjects() to authenticated;
