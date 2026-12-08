-- Only the two participants can read their direct conversation's read position.
create function tata_private.peer_read_at(p_peer uuid) returns timestamptz
language sql stable security definer set search_path='' as $$
 select r.seen_at from public.tata_read_positions r where auth.uid() is not null
 and auth.uid() <> p_peer and r.owner=p_peer and r.thread=auth.uid()::text
 and tata_private.visible(p_peer::text,'artist',p_peer::text)
$$;
create function public.tata_peer_read_at(p_peer uuid) returns timestamptz
language sql stable security invoker set search_path='' return tata_private.peer_read_at(p_peer);
revoke all on function public.tata_peer_read_at(uuid),tata_private.peer_read_at(uuid) from public,anon;
grant execute on function public.tata_peer_read_at(uuid),tata_private.peer_read_at(uuid) to authenticated;

-- Remove text-keyed cross-references alongside the UUID foreign-key cascades.
create function tata_private.erase_artist_references() returns trigger language plpgsql security definer set search_path='' as $$
begin
 delete from public.tata_follows where target=old.id::text;
 delete from public.tata_blocks where target=old.id::text;
 delete from public.tata_read_positions where thread=old.id::text;
 delete from public.tata_marks where item in (select 'published-'||id::text from public.tata_works where author=old.id
 union all select id from public.tata_films where author=old.id);
 delete from public.tata_comments where film in (select id from public.tata_films where author=old.id);
 return old;
end $$;
revoke all on function tata_private.erase_artist_references() from public,anon,authenticated;
create trigger erase_artist_references before delete on public.tata_artists for each row execute function tata_private.erase_artist_references();
