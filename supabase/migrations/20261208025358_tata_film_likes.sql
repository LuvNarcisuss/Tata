-- Only the shared catalog participates in community totals. Imported films stay on the device.
create index tata_film_liked_items on public.tata_marks (item) where kind = 'liked';

create function tata_private.film_likes(p_film text, p_liked boolean)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    viewer uuid := auth.uid();
begin
    if viewer is null or coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
        raise exception 'Sign in to continue.' using errcode = '42501';
    end if;
    if p_film is distinct from 'cobalt-coast' then
        raise exception 'Unknown shared film.' using errcode = '22023';
    end if;

    if p_liked is true then
        insert into public.tata_marks (owner, item, kind) values (viewer, p_film, 'liked')
        on conflict (owner, item, kind) do nothing;
    elsif p_liked is false then
        delete from public.tata_marks where owner = viewer and item = p_film and kind = 'liked';
    end if;

    return (
        select jsonb_build_object('total', count(*), 'liked', coalesce(bool_or(owner = viewer), false))
        from public.tata_marks where item = p_film and kind = 'liked'
    );
end;
$$;

-- Bind the private function at definition time without granting access to the private schema.
create function public.tata_film_likes(p_film text, p_liked boolean default null)
returns jsonb language sql security invoker set search_path = ''
return tata_private.film_likes(p_film, p_liked);

revoke all on function tata_private.film_likes(text, boolean) from public, anon, authenticated, service_role;
revoke all on function public.tata_film_likes(text, boolean) from public, anon, authenticated, service_role;
grant execute on function tata_private.film_likes(text, boolean), public.tata_film_likes(text, boolean) to authenticated;
