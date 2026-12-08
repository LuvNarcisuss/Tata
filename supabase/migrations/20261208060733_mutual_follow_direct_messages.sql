create or replace function tata_private.check_correspondence()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
    follow_count integer;
begin
    if new.recipient is null then
        return new;
    end if;

    if exists (
        select from public.tata_blocks
        where (owner = new.author and target = new.recipient::text)
           or (owner = new.recipient and target = new.author::text)
    ) then
        raise exception 'Conversation unavailable.';
    end if;

    -- Hold both follows until the message commits so an unfollow cannot slip past this check.
    perform 1 from public.tata_follows
    where (owner = new.author and target = new.recipient::text)
       or (owner = new.recipient and target = new.author::text)
    order by owner, target
    for key share;
    get diagnostics follow_count = row_count;
    if follow_count <> 2 then
        raise exception using errcode = 'PT403', message = 'Direct messages require a mutual follow.';
    end if;
    return new;
end;
$$;
