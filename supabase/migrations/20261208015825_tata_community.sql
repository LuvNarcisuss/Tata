create table public.tata_artists (
    id uuid primary key references auth.users on delete cascade default auth.uid(),
    name text not null check (length(btrim(name)) between 1 and 80),
    handle text not null check (handle ~ '^[A-Za-z0-9_]{1,30}$'),
    bio text not null default '' check (length(bio) <= 500),
    portrait text not null default '',
    "portraitData" text check (length("portraitData") <= 420000)
);
create unique index tata_artist_handle on public.tata_artists (lower(handle));

create table public.tata_works (
    id uuid primary key default gen_random_uuid(),
    author uuid not null references public.tata_artists on delete cascade,
    client_id uuid not null,
    digest text not null,
    title text not null check (length(btrim(title)) between 1 and 120),
    caption text not null check (length(caption) <= 500),
    medium text not null check (length(medium) between 1 and 32),
    preview text not null check (length(preview) between 4 and 600000),
    image_path text not null unique,
    created_at timestamptz not null default now(),
    unique (author, client_id)
);
create index tata_works_feed on public.tata_works (created_at desc, id desc);

create table public.tata_messages (
    id uuid primary key default gen_random_uuid(),
    author uuid not null references public.tata_artists on delete cascade,
    recipient uuid references public.tata_artists on delete cascade,
    client_id uuid not null,
    digest text not null,
    body text not null check (length(body) <= 4000),
    attachment jsonb,
    created_at timestamptz not null default now(),
    check (recipient is distinct from author),
    check (length(btrim(body)) > 0 or attachment is not null),
    unique (author, client_id)
);
create index tata_messages_received on public.tata_messages(recipient, created_at desc, id desc);
create index tata_messages_sent on public.tata_messages(author, created_at desc, id desc);

create table public.tata_marks (
    owner uuid not null default auth.uid() references auth.users on delete cascade,
    item text not null check (length(item) between 1 and 100),
    kind text not null check (kind in ('saved','liked')),
    primary key (owner, item, kind)
);
create table public.tata_comments (
    id uuid primary key,
    author uuid not null default auth.uid() references public.tata_artists on delete cascade,
    film text not null check (film = 'cobalt-coast'),
    text text not null check (length(btrim(text)) between 1 and 2000),
    created_at timestamptz not null default now()
);
create index tata_comments_feed on public.tata_comments(film, created_at, id);
create index tata_comments_author on public.tata_comments(author);

alter table public.tata_artists enable row level security;
alter table public.tata_works enable row level security;
alter table public.tata_messages enable row level security;
alter table public.tata_marks enable row level security;
alter table public.tata_comments enable row level security;

revoke all on public.tata_artists, public.tata_works, public.tata_messages, public.tata_marks, public.tata_comments from public, anon, authenticated;
grant select on public.tata_artists, public.tata_works, public.tata_comments to anon, authenticated;
grant insert (id, name, handle, bio, portrait, "portraitData"), update (name, handle, bio, portrait, "portraitData") on public.tata_artists to authenticated;
grant select on public.tata_messages to authenticated;
grant select, insert, delete on public.tata_marks to authenticated;
grant insert (id, author, film, text) on public.tata_comments to authenticated;
grant select, insert on public.tata_messages, public.tata_works to service_role;
grant select on public.tata_artists to service_role;

create policy artists_read on public.tata_artists for select to anon, authenticated using (true);
create policy artists_create on public.tata_artists for insert to authenticated with check (id = (select auth.uid()));
create policy artists_edit on public.tata_artists for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy works_read on public.tata_works for select to anon, authenticated using (true);
create policy chat_read on public.tata_messages for select to authenticated using (
    recipient is null or author = (select auth.uid()) or recipient = (select auth.uid())
);
create policy marks_read on public.tata_marks for select to authenticated using (owner = (select auth.uid()));
create policy marks_add on public.tata_marks for insert to authenticated with check (owner = (select auth.uid()));
create policy marks_remove on public.tata_marks for delete to authenticated using (owner = (select auth.uid()));
create policy comments_read on public.tata_comments for select to anon, authenticated using (true);
create policy comments_add on public.tata_comments for insert to authenticated with check (author = (select auth.uid()));

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('tata-artwork', 'tata-artwork', false, 8388608, array['image/jpeg']);
create policy tata_published_images on storage.objects for select to anon, authenticated
using (bucket_id = 'tata-artwork' and exists (
    select 1 from public.tata_works w where w.image_path = objects.name
));

