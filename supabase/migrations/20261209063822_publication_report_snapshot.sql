alter table public.tata_reports add column publication_snapshot jsonb;

create function tata_private.capture_publication_report() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if new.kind = 'work' and new.subject ~ '^published-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    select jsonb_build_object('title', w.title, 'authorName', a.name, 'authorHandle', a.handle)
      into new.publication_snapshot
      from public.tata_works w join public.tata_artists a on a.id = w.author
     where w.id = substr(new.subject, 11)::uuid and w.author <> new.owner;
  elsif new.kind = 'film' then
    select jsonb_build_object('title', f.title, 'authorName', a.name, 'authorHandle', a.handle)
      into new.publication_snapshot
      from public.tata_films f join public.tata_artists a on a.id = f.author
     where f.id = new.subject and f.author <> new.owner;
  end if;
  return new;
end;
$$;
revoke all on function tata_private.capture_publication_report() from public, anon, authenticated;
create trigger capture_publication_report before insert on public.tata_reports
for each row when (new.kind in ('work', 'film')) execute function tata_private.capture_publication_report();

-- An open report already hides its subject. Recover only existing publications
-- whose authors are still visible to the reporter and which have not been removed.
do $$
declare
  reporter uuid;
  previous_sub text := current_setting('request.jwt.claim.sub', true);
begin
  for reporter in select distinct owner from public.tata_reports where kind in ('work', 'film') loop
    perform set_config('request.jwt.claim.sub', reporter::text, true);
    with publications(kind, subject, title, author, created_at) as (
      select 'work', 'published-' || id::text, title, author, created_at from public.tata_works
      union all
      select 'film', id, title, author, created_at from public.tata_films
    )
    update public.tata_reports r
       set publication_snapshot = jsonb_build_object('title', p.title, 'authorName', a.name, 'authorHandle', a.handle)
      from publications p join public.tata_artists a on a.id = p.author
     where r.owner = reporter and r.kind = p.kind and lower(r.subject) = p.subject
       and r.publication_snapshot is null and p.created_at <= r.created_at and p.author <> reporter
       and tata_private.visible(a.id::text, 'artist', a.id::text)
       and not exists (select 1 from public.tata_reports removed
                        where removed.kind = r.kind and removed.subject = r.subject and removed.status = 'removed');
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(previous_sub, ''), true);
end;
$$;
