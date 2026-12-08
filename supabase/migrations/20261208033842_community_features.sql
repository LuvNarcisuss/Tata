alter table public.tata_works add column category text not null default 'Painting'
    check (category in ('Painting','Portraits','Manga'));
create table public.tata_films (
    id text primary key default gen_random_uuid()::text,
    author uuid not null references public.tata_artists on delete cascade,
    title text not null check(length(btrim(title)) between 1 and 120),
    caption text not null default '' check(length(caption)<=500),
    object_path text not null unique check(object_path = author::text || '/' || id || '.mp4'),
    thumbnail text not null check(length(thumbnail) between 4 and 800000),
    created_at timestamptz not null default now()
);
create index tata_films_author on public.tata_films(author);
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
('tata-films','tata-films',false,52428800,array['video/mp4']),
('tata-agreements','tata-agreements',false,5242880,array['application/pdf']);

create table public.tata_follows (
    owner uuid not null default auth.uid() references public.tata_artists on delete cascade,
    target text not null check(length(target) between 1 and 64 and target <> owner::text),
    primary key(owner,target)
);
create index tata_followers on public.tata_follows(target);
create table public.tata_blocks (
    owner uuid not null default auth.uid() references auth.users on delete cascade,
    target text not null check(length(target) between 1 and 64 and target <> owner::text),
    primary key(owner,target)
);
create index tata_blocked_targets on public.tata_blocks(target);
create table public.tata_reports (
    owner uuid not null default auth.uid() references auth.users on delete cascade,
    subject text not null check(length(subject) between 1 and 110),
    kind text not null check(kind in ('artist','work','film','comment','message')),
    reason text not null check(length(btrim(reason)) between 1 and 500),
    status text not null default 'open' check(status in ('open','dismissed','removed')),
    created_at timestamptz not null default now(), primary key(owner,kind,subject)
);
create index tata_review_queue on public.tata_reports(status,created_at);
create index tata_report_subject on public.tata_reports(kind,subject);
create table public.tata_read_positions (
    owner uuid not null default auth.uid() references auth.users on delete cascade,
    thread text not null, seen_at timestamptz not null, primary key(owner,thread)
);
alter table public.tata_comments drop constraint tata_comments_film_check;
alter table public.tata_comments add column parent_id uuid;
alter table public.tata_comments add unique(film,id);
alter table public.tata_comments add foreign key (film,parent_id) references public.tata_comments(film,id) on delete cascade;
create index tata_reply_parent on public.tata_comments(film,parent_id);
alter table public.tata_films enable row level security;
alter table public.tata_follows enable row level security;
alter table public.tata_blocks enable row level security;
alter table public.tata_reports enable row level security;
alter table public.tata_read_positions enable row level security;
revoke all on public.tata_films,public.tata_blocks,public.tata_follows,public.tata_reports,public.tata_read_positions from public,anon,authenticated;
grant select on public.tata_films,public.tata_follows,public.tata_blocks,public.tata_reports,public.tata_read_positions to authenticated;
grant insert(owner,target),delete on public.tata_follows,public.tata_blocks to authenticated;
grant insert(owner,subject,kind,reason) on public.tata_reports to authenticated;
grant insert(parent_id) on public.tata_comments to authenticated;
grant select,insert on public.tata_films to service_role;
grant select on public.tata_blocks,public.tata_reports to service_role;
create policy my_blocks on public.tata_blocks for all to authenticated using(owner=(select auth.uid())) with check(owner=(select auth.uid()));
create policy my_reports on public.tata_reports for select to authenticated using(owner=(select auth.uid()));
create policy report_content on public.tata_reports for insert to authenticated with check(owner=(select auth.uid()));
create policy my_positions on public.tata_read_positions for select to authenticated using(owner=(select auth.uid()));

create or replace function tata_private.visible(artist text,kind text,subject text) returns boolean
language sql stable security definer set search_path='' as $$
select not exists(select 1 from public.tata_blocks b where
 (b.owner=auth.uid() and b.target=$1) or (b.owner::text=$1 and b.target=auth.uid()::text))
and not exists(select 1 from public.tata_reports r where
 ((r.kind=$2 and r.subject=$3) or (r.kind='artist' and r.subject=$1))
 and (r.status='removed' or (r.owner=auth.uid() and r.status='open')))
$$;
revoke all on function tata_private.visible(text,text,text) from public;
grant execute on function tata_private.visible(text,text,text) to anon,authenticated;
create policy visible_artists on public.tata_artists as restrictive for select using(tata_private.visible(id::text,'artist',id::text));
create policy visible_works on public.tata_works as restrictive for select using(tata_private.visible(author::text,'work','published-'||id::text));
create policy visible_comments on public.tata_comments as restrictive for select using(tata_private.visible(author::text,'comment',id::text));
create policy visible_messages on public.tata_messages as restrictive for select using(tata_private.visible(author::text,'message',id::text));
create policy visible_films on public.tata_films for select to authenticated using(tata_private.visible(author::text,'film',id));
create policy visible_follows on public.tata_follows for select to authenticated using(tata_private.visible(owner::text,'artist',owner::text) and tata_private.visible(target,'artist',target));
create policy follow_artist on public.tata_follows for insert to authenticated with check(owner=(select auth.uid()) and tata_private.visible(target,'artist',target)
 and (exists(select 1 from public.tata_artists a where a.id::text=target) or target in ('nora','theo','alma','jun')));
create policy unfollow_artist on public.tata_follows for delete to authenticated using(owner=(select auth.uid()));
create policy film_upload on storage.objects for insert to authenticated with check(bucket_id='tata-films' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy film_read on storage.objects for select to authenticated using(bucket_id='tata-films' and exists(select 1 from public.tata_films f where f.object_path=name));

create function tata_private.mark_read(p_thread text, p_message uuid) returns void language sql security definer set search_path='' as $$
insert into public.tata_read_positions(owner,thread,seen_at)
 select auth.uid(),p_thread,m.created_at from public.tata_messages m where auth.uid() is not null and m.id=p_message and
 ((p_thread='circle' and m.recipient is null) or (m.recipient=auth.uid() and m.author::text=p_thread) or (m.author=auth.uid() and m.recipient::text=p_thread))
 on conflict(owner,thread) do update set seen_at=greatest(excluded.seen_at,public.tata_read_positions.seen_at)
$$;
create function public.tata_mark_read(p_thread text,p_message uuid) returns void language sql security invoker set search_path=''
return tata_private.mark_read(p_thread,p_message);
revoke all on function public.tata_mark_read(text,uuid),tata_private.mark_read(text,uuid) from public,anon;
grant execute on function public.tata_mark_read(text,uuid),tata_private.mark_read(text,uuid) to authenticated;

create function public.tata_unread() returns table(thread text,total bigint) language sql stable security invoker set search_path='' as $$
select k.thread,count(*) from public.tata_messages m
cross join lateral (select case when m.recipient is null then 'circle' else m.author::text end as thread) k
left join public.tata_read_positions r on r.owner=auth.uid() and r.thread=k.thread
where m.author<>auth.uid() and (m.recipient is null or m.recipient=auth.uid()) and m.created_at>coalesce(r.seen_at,'-infinity')
group by k.thread
$$;

revoke all on function public.tata_unread() from public,anon;
grant execute on function public.tata_unread() to authenticated;

create policy valid_comment_film on public.tata_comments as restrictive for insert to authenticated with check
 ((film='cobalt-coast' or exists(select 1 from public.tata_films f where f.id=film)) and tata_private.visible(author::text,'film',film));
create function tata_private.like_count(p_item text) returns bigint language sql stable security definer set search_path='' as $$
 select count(*) from public.tata_marks m where auth.uid() is not null and m.kind='liked' and m.item=p_item
 and tata_private.visible(m.owner::text,'artist',m.owner::text)
$$;
create function public.tata_like_count(p_item text) returns bigint language sql stable security invoker set search_path='' return tata_private.like_count(p_item);
revoke all on function public.tata_like_count(text),tata_private.like_count(text) from public,anon;
grant execute on function public.tata_like_count(text),tata_private.like_count(text) to authenticated;
create or replace function tata_private.film_likes(p_film text, p_liked boolean)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    viewer uuid := auth.uid();
begin
    if viewer is null or coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
        raise exception 'Sign in to continue.' using errcode = '42501';
    end if;
    if not ((p_film='cobalt-coast' and tata_private.visible('theo','film',p_film)) or exists (select 1 from public.tata_films f where f.id=p_film and tata_private.visible(f.author::text,'film',f.id))) then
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


create table tata_private.content_filters (phrase text primary key);
revoke all on tata_private.content_filters from public,anon,authenticated;
insert into tata_private.content_filters values ('kill yourself'),('i will rape you'),('i will kill you');
create function tata_private.check_content() returns trigger language plpgsql security definer set search_path='' as $$
declare content text := lower(concat_ws(' ',to_jsonb(new)->>'text',to_jsonb(new)->>'title',to_jsonb(new)->>'caption',
 to_jsonb(new)->>'body',to_jsonb(new)->>'bio',to_jsonb(new)->>'name'));
begin
 if exists(select 1 from tata_private.content_filters where strpos(content,phrase)>0) then raise exception 'This content cannot be posted.'; end if;
 return new;
end $$;
revoke all on function tata_private.check_content() from public,anon,authenticated;
create trigger check_work before insert or update on public.tata_works for each row execute function tata_private.check_content();
create trigger check_film before insert or update on public.tata_films for each row execute function tata_private.check_content();
create trigger check_comment before insert or update on public.tata_comments for each row execute function tata_private.check_content();
create trigger check_message before insert or update on public.tata_messages for each row execute function tata_private.check_content();
create trigger check_profile before insert or update on public.tata_artists for each row execute function tata_private.check_content();

create function tata_private.check_correspondence() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.recipient is not null and exists(select 1 from public.tata_blocks b where (b.owner=new.author and b.target=new.recipient::text) or (b.owner=new.recipient and b.target=new.author::text)) then
 raise exception 'Conversation unavailable.'; end if;
 return new;
end $$;
revoke all on function tata_private.check_correspondence() from public,anon,authenticated;
create trigger check_correspondence before insert on public.tata_messages for each row execute function tata_private.check_correspondence();

create function tata_private.remove_follow_on_block() returns trigger language plpgsql security definer set search_path='' as $$
begin
 delete from public.tata_follows where (owner=new.owner and target=new.target) or (owner::text=new.target and target=new.owner::text);
 return new;
end $$;
revoke all on function tata_private.remove_follow_on_block() from public,anon,authenticated;
create trigger remove_follow_on_block after insert on public.tata_blocks for each row execute function tata_private.remove_follow_on_block();
