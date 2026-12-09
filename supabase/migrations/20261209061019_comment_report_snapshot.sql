alter table public.tata_reports add column comment_snapshot jsonb;

-- Capture only what the reporting account can read, before its own report hides the comment.
create function tata_private.capture_comment_report() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if new.subject ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    select jsonb_build_object('text', c.text, 'authorName', a.name, 'authorHandle', a.handle,
                              'isReply', c.parent_id is not null)
      into new.comment_snapshot
      from public.tata_comments c join public.tata_artists a on a.id = c.author
     where c.id = new.subject::uuid and c.author <> new.owner;
  end if;
  return new;
end;
$$;
revoke all on function tata_private.capture_comment_report() from public, anon, authenticated;

create trigger capture_comment_report before insert on public.tata_reports
for each row when (new.kind = 'comment') execute function tata_private.capture_comment_report();

-- Recover legacy context only when the source still exists and the author and publication
-- are accessible to that reporter. Never resurface globally removed comments.
do $$
declare
  reporter uuid;
  previous_sub text := current_setting('request.jwt.claim.sub', true);
begin
  for reporter in select distinct owner from public.tata_reports where kind = 'comment' loop
    perform set_config('request.jwt.claim.sub', reporter::text, true);
    update public.tata_reports r
       set comment_snapshot = jsonb_build_object('text', c.text, 'authorName', a.name,
                                                 'authorHandle', a.handle, 'isReply', c.parent_id is not null)
      from public.tata_comments c join public.tata_artists a on a.id = c.author
     where r.owner = reporter and r.kind = 'comment' and r.comment_snapshot is null
       and lower(r.subject) = c.id::text and c.created_at <= r.created_at and c.author <> reporter
       and tata_private.visible(a.id::text, 'artist', a.id::text) and tata_private.visible_item(c.film)
       and not exists (select 1 from public.tata_reports removed
                        where removed.kind = 'comment' and removed.subject = r.subject and removed.status = 'removed');
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(previous_sub, ''), true);
end;
$$;
