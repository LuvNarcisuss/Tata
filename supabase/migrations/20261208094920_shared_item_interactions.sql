-- Artwork and film IDs already occupy separate namespaces in the shared marks table.
-- Resolve the publisher before applying the caller's block and moderation rules.
create function tata_private.visible_item(p_item text) returns boolean
language sql stable security definer set search_path = '' as $$
  select case
    when p_item ~ '^published-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      exists (select 1 from public.tata_works w where w.id = substr(p_item, 11)::uuid
              and tata_private.visible(w.author::text, 'work', p_item))
    else exists (
      select 1 from (values ('cobalt-coast','theo','film'), ('the-long-way','jun','work'),
        ('pinewater','theo','work'), ('lemon-check','nora','work'), ('red-collar','alma','work'),
        ('poppy-study','nora','work'), ('red-chair','nora','work'), ('studio-light','jun','work')
      ) as starter(item, artist, kind)
      where starter.item = p_item and tata_private.visible(starter.artist, starter.kind, p_item)
    ) or exists (select 1 from public.tata_films f where f.id = p_item
                 and tata_private.visible(f.author::text, 'film', p_item))
  end
$$;
revoke all on function tata_private.visible_item(text) from public, anon, authenticated;
grant execute on function tata_private.visible_item(text) to anon, authenticated;

alter policy valid_comment_film on public.tata_comments
  with check (tata_private.visible_item(film));
alter policy valid_comment_film on public.tata_comments rename to valid_comment_item;
alter policy visible_comments on public.tata_comments using (
  tata_private.visible(author::text, 'comment', id::text) and tata_private.visible_item(film)
);
create policy valid_mark_item on public.tata_marks as restrictive for insert to authenticated
  with check (tata_private.visible_item(item));

-- Row ownership remains private. Expose only totals and the caller's own selections.
create index tata_marks_item_kind on public.tata_marks (item, kind);
create function tata_private.item_reactions(p_item text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null or coalesce((auth.jwt()->>'is_anonymous')::boolean, false)
     or not tata_private.visible_item(p_item) then
    raise exception 'Item unavailable.' using errcode = '42501';
  end if;
  return (select jsonb_build_object(
      'likes', count(*) filter (where kind = 'liked'),
      'saves', count(*) filter (where kind = 'saved'),
      'liked', coalesce(bool_or(owner = viewer and kind = 'liked'), false),
      'saved', coalesce(bool_or(owner = viewer and kind = 'saved'), false)
    ) from public.tata_marks where item = p_item
      and tata_private.visible(owner::text, 'artist', owner::text));
end
$$;
create function public.tata_item_reactions(p_item text) returns jsonb
language sql stable security invoker set search_path = '' return tata_private.item_reactions(p_item);
revoke all on function public.tata_item_reactions(text), tata_private.item_reactions(text) from public, anon, authenticated;
grant execute on function public.tata_item_reactions(text), tata_private.item_reactions(text) to authenticated;

create function tata_private.erase_work_discussion() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.tata_comments where film = 'published-' || old.id::text;
  delete from public.tata_marks where item = 'published-' || old.id::text;
  return old;
end
$$;
revoke all on function tata_private.erase_work_discussion() from public, anon, authenticated;
create trigger erase_work_discussion after delete on public.tata_works
  for each row execute function tata_private.erase_work_discussion();
