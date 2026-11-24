-- Mary's Guest House: reservation-verified room reviews.
-- ADDITIVE MIGRATION, PREPARED ONLY: do not run until the owner has reviewed it.
-- It creates a separate review relation and new RPCs. It does not alter booking
-- functions, reservation rows/amounts, availability, existing triggers, or the
-- existing testimonials system. The real reservation link uses reservations.reference.

begin;

do $preflight$
declare
  v_reservations oid := to_regclass('public.reservations');
  v_rooms oid := to_regclass('public.rooms');
  v_admins oid := to_regclass('public.mgh_booking_admins');
  v_reference_attnum smallint;
  v_admin_user_attnum smallint;
  v_auth_id_attnum smallint;
  v_missing text[];
begin
  if v_reservations is null or v_rooms is null then
    raise exception 'Room reviews migration stopped: public.reservations and public.rooms must both exist.';
  end if;

  if to_regclass('public.room_reviews') is not null then
    raise exception 'Room reviews migration stopped: public.room_reviews already exists; inspect it before applying this migration.';
  end if;

  select array_agg(required.column_name order by required.table_name, required.column_name)
    into v_missing
    from (values
      ('reservations','reference','text'),
      ('reservations','room_id','text'),
      ('reservations','check_in','date'),
      ('reservations','check_out','date'),
      ('reservations','status','text'),
      ('reservations','email','text'),
      ('reservations','first_name','text'),
      ('reservations','last_name','text'),
      ('rooms','id','text'),
      ('rooms','active','boolean'),
      ('rooms','name_fr','text'),
      ('rooms','name_en','text')
    ) as required(table_name,column_name,expected_type)
   where not exists (
     select 1
       from information_schema.columns c
      where c.table_schema='public'
        and c.table_name=required.table_name
        and c.column_name=required.column_name
        and c.data_type=required.expected_type
   );

  if v_missing is not null then
    raise exception 'Room reviews migration stopped: required columns are missing or have unexpected types: %.', array_to_string(v_missing, ', ');
  end if;

  select a.attnum into v_reference_attnum
    from pg_attribute a
   where a.attrelid=v_reservations and a.attname='reference' and not a.attisdropped;

  if not exists (
    select 1
      from pg_index i
     where i.indrelid=v_reservations
       and i.indisunique
       and i.indisvalid
       and i.indimmediate
       and i.indpred is null
       and i.indnkeyatts=1
       and i.indkey[0]=v_reference_attnum
  ) then
    raise exception 'Room reviews migration stopped: public.reservations.reference must have a valid single-column UNIQUE or PRIMARY KEY index to guarantee one review per real reservation.';
  end if;

  if v_admins is null or to_regprocedure('auth.uid()') is null then
    raise exception 'Room reviews migration stopped: the existing public.mgh_booking_admins membership table and auth.uid() are required.';
  end if;

  select a.attnum into v_admin_user_attnum
    from pg_attribute a
   where a.attrelid=v_admins and a.attname='user_id' and a.atttypid='uuid'::regtype and a.attnotnull and not a.attisdropped;

  select a.attnum into v_auth_id_attnum
    from pg_attribute a
   where a.attrelid=to_regclass('auth.users') and a.attname='id' and a.atttypid='uuid'::regtype and not a.attisdropped;

  if v_admin_user_attnum is null or v_auth_id_attnum is null
     or not (select c.relrowsecurity from pg_class c where c.oid=v_admins)
     or not exists (
       select 1 from pg_constraint c
        where c.conrelid=v_admins and c.contype='p'
          and array_length(c.conkey,1)=1 and c.conkey[1]=v_admin_user_attnum
     )
     or not exists (
       select 1 from pg_constraint c
        where c.conrelid=v_admins and c.contype='f' and c.convalidated
          and c.confrelid=to_regclass('auth.users') and c.confdeltype='c'
          and array_length(c.conkey,1)=1 and c.conkey[1]=v_admin_user_attnum
          and array_length(c.confkey,1)=1 and c.confkey[1]=v_auth_id_attnum
     ) then
    raise exception 'Room reviews migration stopped: mgh_booking_admins must be RLS-protected and map its UUID primary key to auth.users(id) with ON DELETE CASCADE.';
  end if;

  if has_table_privilege('anon', v_admins, 'SELECT')
     or has_table_privilege('anon', v_admins, 'INSERT')
     or has_table_privilege('anon', v_admins, 'UPDATE')
     or has_table_privilege('anon', v_admins, 'DELETE')
     or has_table_privilege('authenticated', v_admins, 'SELECT')
     or has_table_privilege('authenticated', v_admins, 'INSERT')
     or has_table_privilege('authenticated', v_admins, 'UPDATE')
     or has_table_privilege('authenticated', v_admins, 'DELETE') then
    raise exception 'Room reviews migration stopped: anon/authenticated must not have direct privileges on mgh_booking_admins.';
  end if;

  if to_regprocedure('public.is_mgh_booking_admin()') is null then
    raise exception 'Room reviews migration stopped: public.is_mgh_booking_admin() is required.';
  end if;

  if not exists (
    select 1 from pg_proc p
    where p.oid=to_regprocedure('public.is_mgh_booking_admin()')
      and p.prosecdef
      and p.prorettype='boolean'::regtype
      and p.prolang=(select l.oid from pg_language l where l.lanname='sql')
      and p.provolatile='s'
      and not p.proretset
      and coalesce(p.proconfig @> array['search_path=pg_catalog, public']::text[], false)
      and regexp_replace(
            regexp_replace(lower(btrim(p.prosrc)), '[[:space:]]+', '', 'g'),
            ';+$', '', 'g'
          ) = 'selectexists(select1frompublic.mgh_booking_adminswhereuser_id=auth.uid())'
  ) then
    raise exception 'Room reviews migration stopped: is_mgh_booking_admin() must be the stable SECURITY DEFINER lookup of auth.uid() in the protected mgh_booking_admins table.';
  end if;

  if exists (
    select 1 from pg_proc p
    where p.oid in (
      to_regprocedure('public.submit_room_review(text,text,text,integer,text)'),
      to_regprocedure('public.get_public_room_reviews(text)'),
      to_regprocedure('public.admin_list_room_reviews()'),
      to_regprocedure('public.admin_set_room_review_status(bigint,text)'),
      to_regprocedure('public.admin_update_room_review(bigint,integer,text)'),
      to_regprocedure('public.admin_delete_room_review(bigint)')
    )
  ) then
    raise exception 'Room reviews migration stopped: one or more new room review RPC signatures already exist; inspect them rather than replacing them.';
  end if;
end;
$preflight$;

create table public.room_reviews (
  id bigint generated always as identity primary key,
  reservation_reference text not null unique
    references public.reservations(reference) on delete restrict,
  rating integer not null check (rating between 1 and 5),
  comment text not null check (char_length(btrim(comment)) between 15 and 2000),
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  created_at timestamp with time zone not null default now(),
  updated_at timestamp with time zone not null default now()
);

create index room_reviews_status_created_idx
  on public.room_reviews(status, created_at desc);

alter table public.room_reviews enable row level security;
revoke all on public.room_reviews from public, anon, authenticated;

create function public.submit_room_review(
  p_room_id text,
  p_reservation_reference text,
  p_email text,
  p_rating integer,
  p_comment text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_reservation public.reservations%rowtype;
  v_review_id bigint;
begin
  if p_room_id is null
     or nullif(btrim(p_reservation_reference), '') is null
     or length(p_reservation_reference) > 100
     or nullif(btrim(p_email), '') is null
     or length(p_email) > 254
     or p_rating is null or p_rating < 1 or p_rating > 5
     or p_comment is null
     or char_length(btrim(p_comment)) < 15
     or char_length(btrim(p_comment)) > 2000 then
    raise exception using errcode='22023', message='Review details are invalid.';
  end if;

  select r.* into v_reservation
    from public.reservations r
   where r.reference = btrim(p_reservation_reference)
     and r.room_id = p_room_id
     and lower(btrim(r.email)) = lower(btrim(p_email))
     and r.status = 'confirmed'
     and r.check_out < current_date;

  if not found then
    raise exception using errcode='42501', message='A matching confirmed reservation with a completed stay could not be verified.';
  end if;

  insert into public.room_reviews(reservation_reference, rating, comment, status)
  values (v_reservation.reference, p_rating, btrim(p_comment), 'pending')
  returning id into v_review_id;

  return jsonb_build_object('id', v_review_id, 'status', 'pending');
exception
  when unique_violation then
    raise exception using errcode='23505', message='This reservation has already submitted a room review.';
end;
$function$;

create function public.get_public_room_reviews(p_room_id text)
returns jsonb
language sql
stable
security definer
set search_path = pg_catalog, public
as $function$
  select jsonb_build_object(
    'average_rating', coalesce(round(avg(rv.rating)::numeric, 1), 0),
    'review_count', count(rv.id),
    'reviews', coalesce(
      jsonb_agg(jsonb_build_object(
        'rating', rv.rating,
        'comment', rv.comment,
        'created_at', rv.created_at
      ) order by rv.created_at desc) filter (where rv.id is not null),
      '[]'::jsonb
    )
  )
  from public.rooms rm
  left join public.reservations r on r.room_id = rm.id
  left join public.room_reviews rv
    on rv.reservation_reference = r.reference and rv.status = 'approved'
  where rm.id = p_room_id and rm.active;
$function$;

create function public.admin_list_room_reviews()
returns jsonb
language plpgsql
stable
security definer
set search_path = pg_catalog, public
as $function$
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode='42501', message='Administrator access is required.';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', rv.id,
      'reservation_reference', rv.reservation_reference,
      'rating', rv.rating,
      'comment', rv.comment,
      'status', rv.status,
      'created_at', rv.created_at,
      'room_id', rm.id,
      'room_name_fr', rm.name_fr,
      'room_name_en', rm.name_en,
      'guest_name', concat_ws(' ', r.first_name, r.last_name),
      'guest_email', r.email,
      'check_in', r.check_in,
      'check_out', r.check_out
    ) order by rv.created_at desc)
    from public.room_reviews rv
    join public.reservations r on r.reference = rv.reservation_reference
    join public.rooms rm on rm.id = r.room_id
  ), '[]'::jsonb);
end;
$function$;

create function public.admin_set_room_review_status(p_review_id bigint, p_status text)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_result jsonb;
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode='42501', message='Administrator access is required.';
  end if;
  if p_review_id is null or p_status is null or p_status not in ('approved','rejected') then
    raise exception using errcode='22023', message='A valid review and moderation status are required.';
  end if;

  update public.room_reviews
     set status=p_status, updated_at=now()
   where id=p_review_id
  returning jsonb_build_object('id', id, 'status', status) into v_result;
  if v_result is null then
    raise exception using errcode='P0002', message='Room review not found.';
  end if;
  return v_result;
end;
$function$;

create function public.admin_update_room_review(p_review_id bigint, p_rating integer, p_comment text)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_result jsonb;
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode='42501', message='Administrator access is required.';
  end if;
  if p_review_id is null or p_rating is null or p_rating not between 1 and 5
     or p_comment is null or char_length(btrim(p_comment)) not between 15 and 2000 then
    raise exception using errcode='22023', message='Review details are invalid.';
  end if;

  update public.room_reviews
     set rating=p_rating, comment=btrim(p_comment), updated_at=now()
   where id=p_review_id
  returning jsonb_build_object('id', id, 'rating', rating, 'comment', comment, 'status', status) into v_result;
  if v_result is null then
    raise exception using errcode='P0002', message='Room review not found.';
  end if;
  return v_result;
end;
$function$;

create function public.admin_delete_room_review(p_review_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_deleted_id bigint;
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode='42501', message='Administrator access is required.';
  end if;
  delete from public.room_reviews where id=p_review_id returning id into v_deleted_id;
  if v_deleted_id is null then
    raise exception using errcode='P0002', message='Room review not found.';
  end if;
  return jsonb_build_object('id', v_deleted_id, 'deleted', true);
end;
$function$;

revoke all on function public.submit_room_review(text,text,text,integer,text) from public;
revoke all on function public.get_public_room_reviews(text) from public;
revoke all on function public.admin_list_room_reviews() from public;
revoke all on function public.admin_set_room_review_status(bigint,text) from public;
revoke all on function public.admin_update_room_review(bigint,integer,text) from public;
revoke all on function public.admin_delete_room_review(bigint) from public;

grant execute on function public.submit_room_review(text,text,text,integer,text) to anon, authenticated;
grant execute on function public.get_public_room_reviews(text) to anon, authenticated;
grant execute on function public.admin_list_room_reviews() to authenticated;
grant execute on function public.admin_set_room_review_status(bigint,text) to authenticated;
grant execute on function public.admin_update_room_review(bigint,integer,text) to authenticated;
grant execute on function public.admin_delete_room_review(bigint) to authenticated;

commit;
