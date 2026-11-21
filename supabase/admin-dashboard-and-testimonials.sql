-- LEGACY DRAFT: do not execute. Its pending-booking and manual accept/reject
-- workflow conflicts with the required automatically confirmed booking flow.
-- Use final-implementation.sql after read-only preflight and owner verification.

begin;

create or replace function public.set_reservation_defaults()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $function$
declare
  v_room public.rooms%rowtype;
  v_total bigint;
  v_recalculate boolean;
  v_room_changed boolean;
begin
  select *
    into v_room
    from public.rooms
   where id = new.room_id;

  if not found then
    raise exception using
      errcode = '23514',
      message = 'The selected room does not exist.';
  end if;

  if tg_op = 'UPDATE' then
    v_room_changed := new.room_id is distinct from old.room_id;
    v_recalculate :=
      v_room_changed
      or new.check_in is distinct from old.check_in
      or new.check_out is distinct from old.check_out
      or new.adults is distinct from old.adults
      or new.children is distinct from old.children;
  else
    v_room_changed := true;
    v_recalculate := true;
  end if;

  if v_room_changed and not v_room.active then
    raise exception using
      errcode = '23514',
      message = 'The selected room is not active.';
  end if;

  if v_recalculate then
    if new.check_in < current_date or new.check_out <= new.check_in then
      raise exception using
        errcode = '22023',
        message = 'The reservation dates are invalid.';
    end if;

    if new.adults + new.children > v_room.capacity then
      raise exception using
        errcode = '23514',
        message = 'The number of guests exceeds the room capacity.';
    end if;

    v_total := v_room.price_xof::bigint * (new.check_out - new.check_in);

    if v_total > 2147483647 then
      raise exception using
        errcode = '22003',
        message = 'The reservation total exceeds the supported amount.';
    end if;

    new.total_xof := v_total::integer;
  end if;

  if tg_op = 'INSERT' then
    new.status := 'pending';
    new.reference := coalesce(
      nullif(btrim(new.reference), ''),
      'MGH-' || to_char(current_date, 'YYYYMMDD') || '-' ||
        upper(replace(gen_random_uuid()::text, '-', ''))
    );
  end if;

  return new;
end;
$function$;

create or replace function public.create_pending_reservation(
  p_room_id text,
  p_check_in date,
  p_check_out date,
  p_adults integer,
  p_children integer,
  p_first_name text,
  p_last_name text,
  p_email text,
  p_phone text,
  p_country text,
  p_arrival_time text,
  p_notes text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_room public.rooms%rowtype;
  v_nights integer;
  v_total bigint;
  v_reference text;
begin
  if p_check_in is null
     or p_check_out is null
     or p_check_in < current_date
     or p_check_out <= p_check_in then
    raise exception using
      errcode = '22023',
      message = 'The reservation dates are invalid.';
  end if;

  if p_adults is null
     or p_adults < 1
     or p_children is null
     or p_children < 0 then
    raise exception using
      errcode = '22023',
      message = 'The guest count is invalid.';
  end if;

  if nullif(btrim(p_first_name), '') is null
     or nullif(btrim(p_last_name), '') is null
     or nullif(btrim(p_phone), '') is null
     or length(p_first_name) > 100
     or length(p_last_name) > 100
     or length(coalesce(p_email, '')) > 254
     or length(p_phone) > 32
     or length(coalesce(p_country, '')) > 8
     or length(coalesce(p_notes, '')) > 2000 then
    raise exception using
      errcode = '22023',
      message = 'One or more guest details are invalid.';
  end if;

  select *
    into v_room
    from public.rooms
   where id = p_room_id
   for update;

  if not found or not v_room.active then
    raise exception using
      errcode = '23514',
      message = 'The selected room is not active.';
  end if;

  if v_room.capacity is null then
    raise exception using
      errcode = '23514',
      message = 'The selected room does not have a configured capacity.';
  end if;

  if p_adults + p_children > v_room.capacity then
    raise exception using
      errcode = '23514',
      message = 'The number of guests exceeds the room capacity.';
  end if;

  if exists (
    select 1
      from public.reservations as r
     where r.room_id = p_room_id
       and r.status in ('pending', 'confirmed')
       and r.check_in < p_check_out
       and r.check_out > p_check_in
  ) then
    raise exception using
      errcode = '23P01',
      message = 'The room is already occupied for the requested dates.';
  end if;

  v_nights := p_check_out - p_check_in;
  v_total := v_room.price_xof::bigint * v_nights;

  if v_total > 2147483647 then
    raise exception using
      errcode = '22003',
      message = 'The reservation total exceeds the supported amount.';
  end if;

  v_reference :=
    'MGH-' || to_char(current_date, 'YYYYMMDD') || '-' ||
    upper(replace(gen_random_uuid()::text, '-', ''));

  insert into public.reservations (
    reference, room_id, check_in, check_out, adults, children,
    first_name, last_name, email, phone, country, arrival_time,
    notes, total_xof, status
  ) values (
    v_reference, p_room_id, p_check_in, p_check_out, p_adults, p_children,
    btrim(p_first_name), btrim(p_last_name), coalesce(btrim(p_email), ''),
    btrim(p_phone), nullif(btrim(p_country), ''),
    nullif(btrim(p_arrival_time), ''), nullif(btrim(p_notes), ''),
    v_total::integer, 'pending'
  );

  return jsonb_build_object(
    'reference', v_reference,
    'status', 'pending',
    'nights', v_nights,
    'nightly_rate_xof', v_room.price_xof,
    'total_xof', v_total
  );
end;
$function$;

create or replace function public.admin_set_reservation_status(
  p_reservation_reference text,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_reservation public.reservations%rowtype;
  v_room public.rooms%rowtype;
  v_room_id text;
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode = '42501', message = 'Administrator access required.';
  end if;

  if p_status is null or p_status not in ('confirmed', 'rejected', 'cancelled') then
    raise exception using errcode = '22023', message = 'Invalid reservation status.';
  end if;

  select r.room_id
    into v_room_id
    from public.reservations as r
   where r.reference = p_reservation_reference;

  if not found then
    raise exception using errcode = 'P0002', message = 'Reservation not found.';
  end if;

  select *
    into v_room
    from public.rooms
   where id = v_room_id
   for update;

  select *
    into v_reservation
    from public.reservations as r
   where r.reference = p_reservation_reference
   for update;

  if p_status in ('confirmed', 'rejected')
     and v_reservation.status <> 'pending' then
    raise exception using
      errcode = '55000',
      message = 'Only pending reservations can be accepted or rejected.';
  end if;

  if p_status = 'cancelled'
     and v_reservation.status not in ('pending', 'confirmed') then
    raise exception using
      errcode = '55000',
      message = 'Only pending or confirmed reservations can be cancelled.';
  end if;

  if p_status = 'confirmed'
     and (not v_room.active or v_reservation.check_in < current_date) then
    raise exception using
      errcode = '23514',
      message = 'The room or reservation dates are no longer valid.';
  end if;

  if p_status = 'confirmed' and exists (
    select 1
      from public.reservations as r
     where r.room_id = v_reservation.room_id
       and r.reference <> p_reservation_reference
       and r.status in ('pending', 'confirmed')
       and r.check_in < v_reservation.check_out
       and r.check_out > v_reservation.check_in
  ) then
    raise exception using
      errcode = '23P01',
      message = 'The room is no longer available for these dates.';
  end if;

  update public.reservations
     set status = p_status
   where reference = p_reservation_reference;

  return jsonb_build_object(
    'reference', p_reservation_reference,
    'status', p_status
  );
end;
$function$;

revoke all on function public.create_confirmed_reservation(
  text, date, date, integer, integer, text, text, text, text, text, text, text
) from public, anon, authenticated;
revoke all on function public.create_pending_reservation(
  text, date, date, integer, integer, text, text, text, text, text, text, text
) from public, anon, authenticated;
grant execute on function public.create_pending_reservation(
  text, date, date, integer, integer, text, text, text, text, text, text, text
) to anon, authenticated;
revoke all on function public.admin_set_reservation_status(text, text)
  from public, anon, authenticated;
grant execute on function public.admin_set_reservation_status(text, text)
  to authenticated;

revoke all on public.reservations from public, anon;
alter table public.reservations enable row level security;
drop policy if exists "reservations_owner_manage" on public.reservations;
create policy "reservations_owner_manage"
  on public.reservations for all to authenticated
  using (public.is_mgh_booking_admin())
  with check (public.is_mgh_booking_admin());

do $$
declare
  v_column record;
begin
  for v_column in
    select distinct column_name, grantee
      from information_schema.column_privileges
     where table_schema = 'public'
       and table_name = 'reservations'
       and privilege_type = 'SELECT'
       and grantee in ('PUBLIC', 'anon')
  loop
    if v_column.grantee = 'PUBLIC' then
      execute format(
        'revoke select (%I) on public.reservations from public',
        v_column.column_name
      );
    else
      execute format(
        'revoke select (%I) on public.reservations from %I',
        v_column.column_name,
        v_column.grantee
      );
    end if;
  end loop;
end;
$$;

create or replace function public.submit_public_testimonial(
  p_author text,
  p_rating integer,
  p_message text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
begin
  if nullif(btrim(p_author), '') is null
     or length(p_author) > 100
     or p_rating is null
     or p_rating not between 1 and 5
     or nullif(btrim(p_message), '') is null
     or length(btrim(p_message)) < 15
     or length(p_message) > 1000 then
    raise exception using
      errcode = '22023',
      message = 'The testimonial details are invalid.';
  end if;

  insert into public.testimonials (author, rating, message, status)
  values (btrim(p_author), p_rating, btrim(p_message), 'pending');
end;
$function$;

revoke all on function public.submit_public_testimonial(text, integer, text)
  from public, anon, authenticated;
grant execute on function public.submit_public_testimonial(text, integer, text)
  to anon, authenticated;

do $$
declare
  v_constraint record;
  v_definition text;
begin
  for v_constraint in
    select c.oid, c.conname
      from pg_constraint as c
     where c.conrelid = 'public.reservations'::regclass
       and c.contype = 'c'
       and lower(pg_get_constraintdef(c.oid, true)) like '%status%'
  loop
    v_definition := lower(pg_get_constraintdef(v_constraint.oid, true));
    if (v_definition like '%any%' or v_definition like '% in %')
       and (v_definition not like '%rejected%'
         or v_definition not like '%cancelled%') then
      raise exception using
        errcode = '55000',
        message = format(
          'Reservation status constraint %I must be reviewed before this migration.',
          v_constraint.conname
        );
    end if;
  end loop;

  if not exists (
    select 1
      from pg_constraint
     where conrelid = 'public.reservations'::regclass
       and conname = 'reservations_status_allowed_check'
  ) then
    alter table public.reservations
      add constraint reservations_status_allowed_check
      check (status in ('pending', 'confirmed', 'rejected', 'cancelled'))
      not valid;
  end if;
end;
$$;

alter table public.testimonials enable row level security;

drop policy if exists "testimonials_public_approved_read" on public.testimonials;
drop policy if exists "testimonials_public_pending_insert" on public.testimonials;
drop policy if exists "testimonials_anon_approved_guard" on public.testimonials;
drop policy if exists "testimonials_owner_manage" on public.testimonials;

create policy "testimonials_public_approved_read"
  on public.testimonials for select to anon, authenticated
  using (status = 'approved');
create policy "testimonials_anon_approved_guard"
  on public.testimonials as restrictive for select to anon
  using (status = 'approved');
create policy "testimonials_owner_manage"
  on public.testimonials for all to authenticated
  using (public.is_mgh_booking_admin())
  with check (public.is_mgh_booking_admin());

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.testimonials'::regclass
       and conname = 'testimonials_rating_range_check'
  ) then
    alter table public.testimonials
      add constraint testimonials_rating_range_check
      check (rating between 1 and 5) not valid;
  end if;

  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.testimonials'::regclass
       and conname = 'testimonials_author_nonempty_check'
  ) then
    alter table public.testimonials
      add constraint testimonials_author_nonempty_check
      check (length(btrim(author)) between 1 and 100) not valid;
  end if;

  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.testimonials'::regclass
       and conname = 'testimonials_message_length_check'
  ) then
    alter table public.testimonials
      add constraint testimonials_message_length_check
      check (length(btrim(message)) between 1 and 1000) not valid;
  end if;
end;
$$;

revoke all on public.testimonials from public, anon, authenticated;

do $$
declare
  v_column record;
begin
  for v_column in
    select distinct column_name, grantee
      from information_schema.column_privileges
     where table_schema = 'public'
       and table_name = 'testimonials'
       and privilege_type = 'SELECT'
       and grantee in ('PUBLIC', 'anon')
  loop
    if v_column.grantee = 'PUBLIC' then
      execute format(
        'revoke select (%I) on public.testimonials from public',
        v_column.column_name
      );
    else
      execute format(
        'revoke select (%I) on public.testimonials from %I',
        v_column.column_name,
        v_column.grantee
      );
    end if;
  end loop;
end;
$$;

grant select (author, rating, message, created_at)
  on public.testimonials to anon;
grant select, insert, update, delete on public.testimonials to authenticated;

notify pgrst, 'reload schema';

commit;
