-- Watch list backend for Supabase (free tier).
-- Paste this whole file into Supabase > SQL Editor and run it once.
--
-- How login works: each of the three people gets a secret token.
-- Their personal link is  https://<site>/#t=<token>
-- The page never reads tables directly. It calls the functions below,
-- which check the token first. Tables are locked with RLS and no policies,
-- so the public "anon" key on the page cannot read or write them on its own.

create extension if not exists pgcrypto;

create table if not exists members (
  id       smallint primary key,          -- 1, 2, 3 = column order on the page
  name     text not null,
  token    text not null unique default encode(gen_random_bytes(18), 'hex')
);

create table if not exists items (
  id         bigint generated always as identity primary key,
  title      text not null check (char_length(title) between 1 and 200),
  kind       text not null check (kind in ('movie', 'book', 'series', 'other')),
  added_by   smallint references members(id),
  comment    text check (comment is null or char_length(comment) <= 1000),
  created_at timestamptz not null default now()
);

create table if not exists seen (
  item_id   bigint   references items(id) on delete cascade,
  member_id smallint references members(id),
  seen_at   timestamptz not null default now(),
  primary key (item_id, member_id)
);

alter table members enable row level security;
alter table items   enable row level security;
alter table seen    enable row level security;

-- Names in column order. Change them here or later in Table Editor.
insert into members (id, name) values (1, 'Lena'), (2, 'Zsolt'), (3, 'Kitti')
on conflict (id) do nothing;

-- Returns the member for a token, or raises.
create or replace function _member_for(p_token text) returns members
language plpgsql security definer set search_path = public as $$
declare m members;
begin
  select * into m from members where token = p_token;
  if not found then raise exception 'bad link'; end if;
  return m;
end $$;

-- Everything the page needs in one call.
create or replace function wl_state(p_token text) returns json
language plpgsql security definer set search_path = public as $$
declare me members;
begin
  me := _member_for(p_token);
  return json_build_object(
    'me', me.id,
    'members', (select json_agg(json_build_object('id', id, 'name', name) order by id) from members),
    'items', coalesce((
      select json_agg(json_build_object(
        'id', i.id, 'title', i.title, 'kind', i.kind, 'added_by', i.added_by, 'comment', i.comment,
        'seen', coalesce((select json_agg(s.member_id) from seen s where s.item_id = i.id), '[]'::json)
      ) order by i.created_at desc)
      from items i), '[]'::json)
  );
end $$;

create or replace function wl_add(p_token text, p_title text, p_kind text, p_comment text default null)
returns bigint language plpgsql security definer set search_path = public as $$
declare me members; new_id bigint;
begin
  me := _member_for(p_token);
  insert into items (title, kind, added_by, comment)
  values (trim(p_title), p_kind, me.id, nullif(trim(p_comment), ''))
  returning id into new_id;
  return new_id;
end $$;

-- A person can only tick or untick their own column.
create or replace function wl_set_seen(p_token text, p_item bigint, p_seen boolean) returns void
language plpgsql security definer set search_path = public as $$
declare me members;
begin
  me := _member_for(p_token);
  if p_seen then
    insert into seen (item_id, member_id) values (p_item, me.id) on conflict do nothing;
  else
    delete from seen where item_id = p_item and member_id = me.id;
  end if;
end $$;

-- Only the person who added a title can delete it.
create or replace function wl_delete(p_token text, p_item bigint) returns void
language plpgsql security definer set search_path = public as $$
declare me members;
begin
  me := _member_for(p_token);
  delete from items where id = p_item and added_by = me.id;
end $$;

revoke all on function _member_for(text) from public, anon, authenticated;
grant execute on function wl_state(text), wl_add(text, text, text, text),
  wl_set_seen(text, bigint, boolean), wl_delete(text, bigint) to anon;

-- After running, get the three personal tokens with:
--   select id, name, token from members order by id;
