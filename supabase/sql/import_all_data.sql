-- エクスポートJSON（version 1）で、ログイン中のユーザー自身のデータを全置換する。
-- Supabase の SQL Editor で実行する。何度実行しても同じ結果になる（create or replace）。
--
-- ・全体が1トランザクション。途中で失敗したら、既存のデータはそのまま残る
-- ・IDは採番し直す（他ユーザーのIDと衝突しない）。sessionId / exerciseId の対応は保つ
-- ・種目マスタに無い exerciseId を持つセット（削除済み種目）は、
--   どの種目にも一致しない新しいIDに振り替える（画面では「(削除済み種目)」になる）

create or replace function public.import_all_data(p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid        uuid := auth.uid();
  v_exercises  jsonb;
  v_sessions   jsonb;
  v_sets       jsonb;
  v_ex_seq     regclass := pg_get_serial_sequence('public.exercise_masters', 'exerciseId')::regclass;
  v_ss_seq     regclass := pg_get_serial_sequence('public.workout_sessions', 'sessionId')::regclass;
  v_n_exercise int;
  v_n_session  int;
  v_n_set      int;
begin
  if v_uid is null then
    raise exception 'authentication required' using errcode = '28000';
  end if;

  if jsonb_typeof(p_data) is distinct from 'object'
     or p_data ->> 'version' is distinct from '1' then
    raise exception 'unsupported export format (version must be 1)' using errcode = '22023';
  end if;

  v_exercises := p_data -> 'exercises';
  v_sessions  := p_data -> 'sessions';
  v_sets      := p_data -> 'sets';
  if jsonb_typeof(v_exercises) is distinct from 'array'
     or jsonb_typeof(v_sessions) is distinct from 'array'
     or jsonb_typeof(v_sets) is distinct from 'array' then
    raise exception 'exercises, sessions and sets must be arrays' using errcode = '22023';
  end if;

  delete from workout_sets      where user_id = v_uid;
  delete from workout_sessions  where user_id = v_uid;
  delete from exercise_masters  where user_id = v_uid;

  drop table if exists pg_temp._import_ex_map;
  drop table if exists pg_temp._import_ss_map;
  create temp table _import_ex_map (old_id bigint primary key, new_id bigint not null) on commit drop;
  create temp table _import_ss_map (old_id bigint primary key, new_id bigint not null) on commit drop;

  -- 種目
  insert into _import_ex_map (old_id, new_id)
  select (e ->> 'exerciseId')::bigint, nextval(v_ex_seq)
  from jsonb_array_elements(v_exercises) as t(e);

  insert into exercise_masters ("exerciseId", name, "sortOrder", "createdAt")
  overriding system value
  select m.new_id,
         e ->> 'name',
         (e ->> 'sortOrder')::int,
         (e ->> 'createdAt')::timestamptz
  from jsonb_array_elements(v_exercises) as t(e)
  join _import_ex_map m on m.old_id = (e ->> 'exerciseId')::bigint;
  get diagnostics v_n_exercise = row_count;

  -- セッション
  insert into _import_ss_map (old_id, new_id)
  select (s ->> 'sessionId')::bigint, nextval(v_ss_seq)
  from jsonb_array_elements(v_sessions) as t(s);

  insert into workout_sessions ("sessionId", "date", "focusLevel", memo, "createdAt")
  overriding system value
  select m.new_id,
         (s ->> 'date')::timestamptz,
         (s ->> 'focusLevel')::int,
         s ->> 'memo',
         (s ->> 'createdAt')::timestamptz
  from jsonb_array_elements(v_sessions) as t(s)
  join _import_ss_map m on m.old_id = (s ->> 'sessionId')::bigint;
  get diagnostics v_n_session = row_count;

  -- 削除済み種目のセット：種目マスタに無いIDは、未使用の新しいIDに振り替える
  insert into _import_ex_map (old_id, new_id)
  select o.old_id, nextval(v_ex_seq)
  from (
    select distinct (s ->> 'exerciseId')::bigint as old_id
    from jsonb_array_elements(v_sets) as t(s)
  ) o
  where not exists (select 1 from _import_ex_map m where m.old_id = o.old_id);

  -- セット
  insert into workout_sets ("sessionId", "exerciseId", "setOrder", "weightKg", reps, rir, "createdAt")
  select sm.new_id,
         em.new_id,
         (s ->> 'setOrder')::int,
         (s ->> 'weightKg')::float8,
         (s ->> 'reps')::int,
         (s ->> 'rir')::int,
         (s ->> 'createdAt')::timestamptz
  from jsonb_array_elements(v_sets) as t(s)
  join _import_ss_map sm on sm.old_id = (s ->> 'sessionId')::bigint
  join _import_ex_map em on em.old_id = (s ->> 'exerciseId')::bigint
  order by (s ->> 'setId')::bigint;
  get diagnostics v_n_set = row_count;

  if v_n_set <> jsonb_array_length(v_sets) then
    raise exception 'a set refers to an unknown session' using errcode = '23503';
  end if;

  return jsonb_build_object(
    'exercises', v_n_exercise,
    'sessions',  v_n_session,
    'sets',      v_n_set
  );
end;
$$;

revoke all on function public.import_all_data(jsonb) from public;
revoke all on function public.import_all_data(jsonb) from anon;
grant execute on function public.import_all_data(jsonb) to authenticated;
