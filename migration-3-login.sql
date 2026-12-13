-- Username + password login. Run once in Supabase > SQL Editor.
--
-- How it works:
-- * The personal link still works until that person picks a username and password.
-- * On first visit with the link, the page asks them to choose both.
-- * After that the link stops working; they sign in with username + password.
-- * Passwords are stored only as bcrypt hashes.

alter table members add column if not exists username text unique
  check (username is null or username ~ '^[a-z0-9_.-]{3,30}$');
alter table members add column if not exists pw_hash text;

create table if not exists sessions (
  token      text primary key default encode(extensions.gen_random_bytes(24), 'hex'),
  member_id  smallint not null references members(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table sessions enable row level security;

-- A token is either a login session, or a personal link of someone who has
-- not set a password yet.
create or replace function _member_for(p_token text) returns members
language plpgsql security definer set search_path = public as $$
declare m members;
begin
  select mm.* into m from sessions s join members mm on mm.id = s.member_id where s.token = p_token;
  if found then return m; end if;
  select * into m from members where token = p_token and pw_hash is null;
  if found then return m; end if;
  raise exception 'bad link';
end $$;
revoke all on function _member_for(text) from public, anon, authenticated;

create or replace function wl_state(p_token text) returns json
language plpgsql security definer set search_path = public as $$
declare me members;
begin
  me := _member_for(p_token);
  return json_build_object(
    'me', me.id,
    'needs_credentials', me.pw_hash is null,
    'members', (select json_agg(json_build_object('id', id, 'name', name) order by id) from members),
    'items', coalesce((
      select json_agg(json_build_object(
        'id', i.id, 'title', i.title, 'kind', i.kind, 'added_by', i.added_by, 'comment', i.comment,
        'seen', coalesce((select json_agg(s.member_id) from seen s where s.item_id = i.id), '[]'::json)
      ) order by i.created_at desc)
      from items i), '[]'::json)
  );
end $$;

-- First login: personal link -> choose username + password. Returns a session token.
create or replace function wl_set_credentials(p_token text, p_username text, p_password text) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare m members; u text := lower(trim(p_username)); s text;
begin
  select * into m from members where token = p_token and pw_hash is null;
  if not found then raise exception 'This link has already been used. Sign in with your username and password.'; end if;
  if u !~ '^[a-z0-9_.-]{3,30}$' then
    raise exception 'Username: 3 to 30 characters, letters, digits, dot, dash or underscore.';
  end if;
  if char_length(p_password) < 8 then raise exception 'Password needs at least 8 characters.'; end if;
  if exists (select 1 from members where username = u and id <> m.id) then
    raise exception 'That username is taken.';
  end if;
  update members set username = u, pw_hash = crypt(p_password, gen_salt('bf', 10)),
         token = encode(gen_random_bytes(18), 'hex')   -- old link stops working
   where id = m.id;
  insert into sessions (member_id) values (m.id) returning token into s;
  return s;
end $$;

create or replace function wl_login(p_username text, p_password text) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare m members; s text;
begin
  select * into m from members where username = lower(trim(p_username)) and pw_hash is not null;
  if not found or m.pw_hash <> crypt(p_password, m.pw_hash) then
    perform pg_sleep(1);   -- slow down guessing
    raise exception 'Wrong username or password.';
  end if;
  insert into sessions (member_id) values (m.id) returning token into s;
  return s;
end $$;

create or replace function wl_logout(p_token text) returns void
language sql security definer set search_path = public as $$
  delete from sessions where token = p_token;
$$;

grant execute on function wl_state(text), wl_set_credentials(text, text, text),
  wl_login(text, text), wl_logout(text) to anon;

-- To reset someone's password (they then get a fresh personal link):
--   update members set pw_hash = null, username = null,
--          token = encode(extensions.gen_random_bytes(18), 'hex') where id = 2;
--   delete from sessions where member_id = 2;
--   select 'https://neverbalnost.github.io/watch-list/#t=' || token from members where id = 2;
