-- Adds a recommendation comment to each title. Run once in Supabase > SQL Editor.
alter table items add column if not exists comment text
  check (comment is null or char_length(comment) <= 1000);

drop function if exists wl_add(text, text, text);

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

grant execute on function wl_add(text, text, text, text), wl_state(text) to anon;
