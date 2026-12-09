-- My Attendance Tracker: run this whole script in Supabase SQL Editor.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.attendance_subjects (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 80),
  code text not null default '',
  days text[] not null default '{}',
  limit_count integer not null default 3 check (limit_count between 1 and 30),
  created_at timestamptz not null default now()
);

create table if not exists public.attendance_absences (
  id uuid primary key default gen_random_uuid(),
  subject_id uuid not null references public.attendance_subjects(id) on delete cascade,
  absence_date date not null,
  created_at timestamptz not null default now(),
  unique(subject_id, absence_date)
);

drop policy if exists "Users manage own subjects" on public.attendance_subjects;
drop policy if exists "Users manage absences for own subjects" on public.attendance_absences;
drop index if exists public.attendance_subjects_user_id_idx;
alter table public.attendance_subjects drop column if exists user_id;

create or replace function public.enforce_absence_limit()
returns trigger
language plpgsql
as $$
declare
  absence_total integer;
begin
  perform 1 from public.attendance_subjects where id = new.subject_id for update;
  select count(*) into absence_total
  from public.attendance_absences
  where subject_id = new.subject_id;
  if absence_total >= 3 then
    raise exception 'ABSENCE_LIMIT_REACHED' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists attendance_absences_limit_before_insert on public.attendance_absences;
create trigger attendance_absences_limit_before_insert
before insert on public.attendance_absences
for each row execute function public.enforce_absence_limit();

create table if not exists public.attendance_vault_settings (
  singleton boolean primary key default true check (singleton),
  key_hash text not null
);

create table if not exists public.attendance_sync_guard (
  singleton boolean primary key default true check (singleton),
  failed_attempts integer not null default 0,
  locked_until timestamptz
);

insert into public.attendance_sync_guard(singleton)
values (true)
on conflict (singleton) do nothing;

alter table public.attendance_vault_settings enable row level security;
alter table public.attendance_sync_guard enable row level security;
revoke all on public.attendance_vault_settings from public, anon, authenticated;
revoke all on public.attendance_sync_guard from public, anon, authenticated;

create or replace function public.set_attendance_sync_key(p_key text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if trim(coalesce(p_key, '')) !~ '^[0-9]{6,}$' then
    raise exception 'SYNC_KEY_MUST_BE_6_DIGITS';
  end if;
  insert into public.attendance_vault_settings(singleton, key_hash)
  values (true, extensions.crypt(trim(p_key), extensions.gen_salt('bf')))
  on conflict (singleton) do update set key_hash = excluded.key_hash;
  update public.attendance_sync_guard set failed_attempts = 0, locked_until = null where singleton = true;
end;
$$;

revoke all on function public.set_attendance_sync_key(text) from public, anon, authenticated;

create or replace function public.attendance_api(p_key text, p_action text, p_payload jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  stored_hash text;
  subject_id uuid;
  result jsonb;
  v_failed_attempts integer;
  v_locked_until timestamptz;
begin
  select g.failed_attempts, g.locked_until into v_failed_attempts, v_locked_until
  from public.attendance_sync_guard g
  where g.singleton = true
  for update;

  if v_locked_until is not null and v_locked_until > clock_timestamp() then
    return jsonb_build_object(
      'error', 'SYNC_KEY_LOCKED',
      'retry_after_seconds', greatest(1, ceil(extract(epoch from v_locked_until - clock_timestamp()))::integer)
    );
  end if;
  if v_locked_until is not null then
    v_failed_attempts := 0;
  end if;

  select key_hash into stored_hash
  from public.attendance_vault_settings
  where singleton = true;
  if stored_hash is null then
    return jsonb_build_object('error', 'SYNC_KEY_NOT_SET');
  end if;
  if p_key is null or extensions.crypt(trim(p_key), stored_hash) <> stored_hash then
    v_failed_attempts := coalesce(v_failed_attempts, 0) + 1;
    v_locked_until := case when v_failed_attempts >= 5 then clock_timestamp() + interval '5 minutes' else null end;
    update public.attendance_sync_guard
    set failed_attempts = v_failed_attempts,
      locked_until = v_locked_until
    where singleton = true;
    if v_locked_until is not null then
      return jsonb_build_object('error', 'SYNC_KEY_LOCKED', 'retry_after_seconds', 300);
    end if;
    return jsonb_build_object('error', 'INVALID_SYNC_KEY');
  end if;
  update public.attendance_sync_guard set failed_attempts = 0, locked_until = null where singleton = true;

  case p_action
    when 'list' then
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'id', s.id,
          'name', s.name,
          'code', s.code,
          'days', s.days,
          'limit_count', s.limit_count,
          'created_at', s.created_at,
          'absences', coalesce((
            select jsonb_agg(to_char(a.absence_date, 'YYYY-MM-DD') order by a.absence_date)
            from public.attendance_absences a
            where a.subject_id = s.id
          ), '[]'::jsonb)
        ) order by s.created_at
      ), '[]'::jsonb)
      into result
      from public.attendance_subjects s;
      return result;
    when 'create_subject' then
      insert into public.attendance_subjects(name, code, days, limit_count)
      values (
        p_payload->>'name',
        coalesce(p_payload->>'code', ''),
        array(select jsonb_array_elements_text(coalesce(p_payload->'days', '[]'::jsonb))),
        3
      ) returning id into subject_id;
      return jsonb_build_object('id', subject_id);
    when 'update_subject' then
      update public.attendance_subjects
      set name = p_payload->>'name',
          code = coalesce(p_payload->>'code', ''),
          days = array(select jsonb_array_elements_text(coalesce(p_payload->'days', '[]'::jsonb))),
          limit_count = 3
      where id = (p_payload->>'id')::uuid
      returning id into subject_id;
      if subject_id is null then
        raise exception 'SUBJECT_NOT_FOUND';
      end if;
      return jsonb_build_object('id', subject_id);
    when 'delete_subject' then
      delete from public.attendance_subjects where id = (p_payload->>'id')::uuid;
      return jsonb_build_object('ok', true);
    when 'add_absence' then
      insert into public.attendance_absences(subject_id, absence_date)
      values ((p_payload->>'subject_id')::uuid, (p_payload->>'absence_date')::date)
      returning id into subject_id;
      return jsonb_build_object('id', subject_id);
    when 'remove_absence' then
      delete from public.attendance_absences
      where subject_id = (p_payload->>'subject_id')::uuid
        and absence_date = (p_payload->>'absence_date')::date;
      return jsonb_build_object('ok', true);
    else
      raise exception 'UNKNOWN_ATTENDANCE_ACTION';
  end case;
end;
$$;

revoke all on function public.attendance_api(text, text, jsonb) from public;
grant execute on function public.attendance_api(text, text, jsonb) to anon, authenticated;

alter table public.attendance_subjects enable row level security;
alter table public.attendance_absences enable row level security;

revoke all on public.attendance_subjects, public.attendance_absences from public, anon, authenticated;

create index if not exists attendance_absences_subject_id_idx on public.attendance_absences(subject_id);
