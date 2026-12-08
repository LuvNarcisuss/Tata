create schema if not exists tata_private;
revoke all on schema tata_private from public, anon, authenticated;

create table tata_private.entry_limits (
    window_start timestamptz not null,
    scope text not null,
    attempts integer not null,
    primary key (window_start, scope)
);

create table tata_private.registration_offers (
    ticket uuid primary key default gen_random_uuid(),
    address_key text not null,
    expires_at timestamptz not null
);
create index registration_offers_expiry on tata_private.registration_offers (expires_at);
revoke all on tata_private.entry_limits, tata_private.registration_offers from public, anon, authenticated;

-- Only the hosted entry function may classify a failed password sign-in or consume an offer.
create function public.tata_registration_gate(
    p_email text, p_address_key text, p_network_key text, p_ticket uuid default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    started timestamptz := date_bin(interval '10 minutes', now(), timestamptz '2020-01-01');
    scope_key text;
    maximum integer;
    new_ticket uuid;
begin
    delete from tata_private.entry_limits where window_start < started;
    delete from tata_private.registration_offers where expires_at <= now();
    for scope_key, maximum in select * from (values
        ('total', 600), ('net/' || p_network_key, 30), ('email/' || p_address_key, 12)
    ) as limits(scope, cap) loop
        insert into tata_private.entry_limits as limits values (started, scope_key, 1)
        on conflict (window_start, scope) do update set attempts = limits.attempts + 1
        where limits.attempts < maximum;
        if not found then return jsonb_build_object('status', 'limited'); end if;
    end loop;

    if p_ticket is not null then
        delete from tata_private.registration_offers
        where ticket = p_ticket and address_key = p_address_key and expires_at > now();
        if not found then return jsonb_build_object('status', 'expired'); end if;
    end if;

    if exists (select 1 from auth.users where lower(email) = p_email) then
        return jsonb_build_object('status', 'existing');
    end if;
    if p_ticket is not null then return jsonb_build_object('status', 'permitted'); end if;

    insert into tata_private.registration_offers(address_key, expires_at)
    values (p_address_key, now() + interval '10 minutes') returning ticket into new_ticket;
    return jsonb_build_object('status', 'offer', 'ticket', new_ticket);
end;
$$;
revoke all on function public.tata_registration_gate(text,text,text,uuid) from public, anon, authenticated;
grant execute on function public.tata_registration_gate(text,text,text,uuid) to service_role;
