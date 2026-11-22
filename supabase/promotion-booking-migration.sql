-- Mary's Guest House — apply room promotions to newly created reservations only.
-- PREPARED ONLY: do not run until the owner has reviewed the read-only preflight
-- and confirmed that the deployed function matches automatic-booking.sql.
--
-- Source body: supabase/automatic-booking.sql, the normal-price implementation
-- (not final-implementation.sql, whose function body already contains an older
-- promotion design). This script replaces only create_confirmed_reservation's
-- body. It does not change the signature, grants, other RPCs, triggers,
-- constraints, or existing reservations.
--
-- Promotion semantics: room-specific promotions beat global (NULL room_id)
-- promotions; among equal scopes, the highest percentage wins, then lowest id.
-- A promotion must cover every occupied night in [check_in, check_out):
-- start_date <= check_in and end_date >= check_out - 1 day.
-- Discount rounding is nearest whole XOF, half up, calculated as NUMERIC to
-- avoid bigint multiplication overflow. The total is then range-checked for
-- reservations.total_xof (integer). Without a matching promotion, total_xof is
-- exactly room.price_xof * nights, as in the current normal-price function.

begin;

do $guard$
declare
  v_proc record;
  v_column record;
begin
  if to_regclass('public.rooms') is null
     or to_regclass('public.reservations') is null then
    raise exception 'Expected public.rooms and public.reservations tables are missing; no booking function was changed.';
  end if;

  if to_regclass('public.room_promotions') is null then
    raise exception 'public.room_promotions is missing. Review and apply the administrative migration first; this script will not create the table.';
  end if;

  for v_column in
    select * from (values
      ('id', 'bigint'),
      ('room_id', 'text'),
      ('name', 'text'),
      ('discount_percent', 'integer'),
      ('start_date', 'date'),
      ('end_date', 'date'),
      ('active', 'boolean'),
      ('created_at', 'timestamp with time zone')
    ) as expected(column_name, data_type)
  loop
    if not exists (
      select 1 from information_schema.columns c
       where c.table_schema = 'public'
         and c.table_name = 'room_promotions'
         and c.column_name = v_column.column_name
         and c.data_type = v_column.data_type
    ) then
      raise exception 'public.room_promotions.%. Expected type %; inspect the live schema before proceeding.',
        v_column.column_name, v_column.data_type;
    end if;
  end loop;

  for v_column in
    select * from (values
      ('rooms', 'id', 'text'),
      ('rooms', 'price_xof', 'integer'),
      ('rooms', 'active', 'boolean'),
      ('rooms', 'capacity', 'integer'),
      ('reservations', 'total_xof', 'integer')
    ) as expected(table_name, column_name, data_type)
  loop
    if not exists (
      select 1 from information_schema.columns c
       where c.table_schema = 'public'
         and c.table_name = v_column.table_name
         and c.column_name = v_column.column_name
         and c.data_type = v_column.data_type
    ) then
      raise exception 'public.%.% must have type %; inspect live schema before proceeding.',
        v_column.table_name, v_column.column_name, v_column.data_type;
    end if;
  end loop;

  if exists (
    select 1
      from information_schema.columns c
     where c.table_schema = 'public'
       and ((c.table_name = 'rooms' and c.column_name in ('price_xof', 'active'))
         or (c.table_name = 'reservations' and c.column_name = 'total_xof'))
       and c.is_nullable <> 'NO'
  ) then
    raise exception 'rooms.price_xof, rooms.active and reservations.total_xof must be NOT NULL for the promotion calculation and response to be safe; no function was changed.';
  end if;

  if not exists (
    select 1 from pg_constraint c
    where c.conrelid = 'public.rooms'::regclass
      and c.contype = 'c'
      and c.convalidated
      and position(
        'price_xof>=0'
        in regexp_replace(lower(pg_get_constraintdef(c.oid)), '[[:space:]()]', '', 'g')
      ) > 0
  ) then
    raise exception 'public.rooms must have a validated nonnegative price_xof constraint; no booking function was changed.';
  end if;

  if exists (
    select 1 from information_schema.columns c
     where c.table_schema = 'public'
       and c.table_name = 'room_promotions'
       and c.column_name = 'room_id'
       and c.is_nullable <> 'YES'
  ) then
    raise exception 'public.room_promotions.room_id must be nullable so global promotions can use NULL, as defined by admin-dashboard-only.sql.';
  end if;

  if exists (
    select 1 from information_schema.columns c
     where c.table_schema = 'public'
       and c.table_name = 'room_promotions'
       and c.column_name in ('id', 'name', 'discount_percent', 'start_date', 'end_date', 'active', 'created_at')
       and c.is_nullable <> 'NO'
  ) then
    raise exception 'room_promotions is missing a required NOT NULL property from admin-dashboard-only.sql.';
  end if;

  if not exists (
    select 1 from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = 'room_promotions'
       and c.column_name = 'id' and c.is_identity = 'YES'
  ) then
    raise exception 'room_promotions.id must be an identity column, as defined by admin-dashboard-only.sql.';
  end if;

  if not exists (
    select 1 from pg_constraint c
    where c.conrelid = 'public.room_promotions'::regclass
      and c.contype = 'p'
      and array_length(c.conkey, 1) = 1
      and c.conkey[1] = (
        select a.attnum from pg_attribute a
         where a.attrelid = c.conrelid and a.attname = 'id' and not a.attisdropped
      )
  ) then
    raise exception 'room_promotions.id must be the primary key, as defined by admin-dashboard-only.sql.';
  end if;

  if not exists (
    select 1 from pg_constraint c
    where c.conrelid = 'public.room_promotions'::regclass
      and c.contype = 'c'
      and c.convalidated
      and (
        position(
          'discount_percent>=1anddiscount_percent<=100'
          in regexp_replace(lower(pg_get_constraintdef(c.oid)), '[[:space:]()]', '', 'g')
        ) > 0
        or position(
          'discount_percentbetween1and100'
          in regexp_replace(lower(pg_get_constraintdef(c.oid)), '[[:space:]()]', '', 'g')
        ) > 0
      )
  ) then
    raise exception 'room_promotions must enforce discount_percent between 1 and 100; check constraint missing or incompatible.';
  end if;

  if not exists (
    select 1 from pg_constraint c
    where c.conrelid = 'public.room_promotions'::regclass
      and c.contype = 'c'
      and c.convalidated
      and position(
        'end_date>=start_date'
        in regexp_replace(lower(pg_get_constraintdef(c.oid)), '[[:space:]()]', '', 'g')
      ) > 0
  ) then
    raise exception 'room_promotions must enforce end_date >= start_date; check constraint missing or incompatible.';
  end if;

  if not exists (
    select 1
      from pg_constraint c
      join pg_class rooms_table on rooms_table.oid = c.confrelid
      join pg_namespace rooms_schema on rooms_schema.oid = rooms_table.relnamespace
     where c.conrelid = 'public.room_promotions'::regclass
       and c.contype = 'f'
       and c.convalidated
       and rooms_schema.nspname = 'public'
       and rooms_table.relname = 'rooms'
       and c.confdeltype = 'c'
       and array_length(c.conkey, 1) = 1
       and array_length(c.confkey, 1) = 1
       and c.conkey[1] = (
         select a.attnum from pg_attribute a
          where a.attrelid = c.conrelid and a.attname = 'room_id' and not a.attisdropped
       )
       and c.confkey[1] = (
         select a.attnum from pg_attribute a
          where a.attrelid = c.confrelid and a.attname = 'id' and not a.attisdropped
       )
  ) then
    raise exception 'room_promotions.room_id must reference public.rooms(id) with ON DELETE CASCADE; foreign key missing or incompatible.';
  end if;

  select p.prosrc, p.proargnames, p.proargmodes, p.pronargdefaults,
         p.proconfig, p.prosecdef, p.prorettype, p.prolang, p.prokind,
         p.proretset, p.proisstrict, p.provolatile, p.proparallel, p.proleakproof
    into v_proc
    from pg_proc p
   where p.oid = to_regprocedure(
     'public.create_confirmed_reservation(text,date,date,integer,integer,text,text,text,text,text,text,text)'
   );

  if not found then
    raise exception 'The expected create_confirmed_reservation signature was not found; no function was changed.';
  end if;

  if md5(replace(btrim(v_proc.prosrc, E' \t\n\r'), E'\r\n', E'\n')) <> 'aaec8e7dec3a174bca26d2fd503855ff'
     or v_proc.proargnames is distinct from array[
       'p_room_id', 'p_check_in', 'p_check_out', 'p_adults', 'p_children',
       'p_first_name', 'p_last_name', 'p_email', 'p_phone', 'p_country',
       'p_arrival_time', 'p_notes'
     ]::text[]
     or v_proc.proargmodes is not null
     or v_proc.pronargdefaults <> 0
     or v_proc.prorettype <> 'jsonb'::regtype
     or v_proc.prolang <> (select l.oid from pg_language l where l.lanname = 'plpgsql')
     or v_proc.prokind <> 'f'
     or v_proc.proretset
     or v_proc.proisstrict
     or v_proc.provolatile <> 'v'
     or v_proc.proparallel <> 'u'
     or v_proc.proleakproof
     or not v_proc.prosecdef
     or not coalesce(v_proc.proconfig @> array['search_path=pg_catalog, public']::text[], false) then
    raise exception 'The deployed function definition does not exactly match the normalized source body and security attributes of automatic-booking.sql; no function was changed.';
  end if;
end;
$guard$;

create or replace function public.create_confirmed_reservation(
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
  v_subtotal bigint;
  v_discount_percent integer;
  v_discount bigint;
  v_total bigint;
  v_saved_total integer;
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

  -- Preserve the existing room lock, active-room and capacity checks.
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

  -- Preserve the original normal-total range check before the overlap check.
  -- This also bounds normal_total_xof to integer-safe values returned to JS.
  v_nights := p_check_out - p_check_in;
  v_subtotal := v_room.price_xof::bigint * v_nights;
  if v_subtotal < 0 or v_subtotal > 2147483647 then
    raise exception using
      errcode = '22003',
      message = 'The reservation total exceeds the supported amount.';
  end if;

  -- Preserve the current overlap rejection exactly and in its original order.
  if exists (
    select 1
      from public.reservations r
     where r.room_id = p_room_id
       and r.status in ('pending', 'confirmed')
       and r.check_in < p_check_out
       and r.check_out > p_check_in
  ) then
    raise exception using
      errcode = '23P01',
      message = 'The room is already occupied for the requested dates.';
  end if;

  -- Read the promotion from the database; no client-supplied price or discount
  -- participates in this calculation. Checkout is exclusive, so checkout - 1
  -- is the last night that must be covered by the promotion.
  select p.discount_percent
    into v_discount_percent
    from public.room_promotions p
   where p.active
     and p.discount_percent between 1 and 100
     and p.start_date <= p.end_date
     and p.start_date <= p_check_in
     and p.end_date >= p_check_out - 1
     and (p.room_id = p_room_id or p.room_id is null)
   order by case when p.room_id = p_room_id then 0 else 1 end,
            p.discount_percent desc,
            p.id asc
   limit 1;

  if found then
    v_discount := floor(
      (v_subtotal::numeric * v_discount_percent::numeric + 50::numeric) / 100::numeric
    )::bigint;
    v_total := v_subtotal - v_discount;
  else
    -- Keep the no-promotion calculation identical to the current implementation.
    v_discount := 0;
    v_total := v_room.price_xof::bigint * v_nights;
  end if;

  if v_total < -2147483648 or v_total > 2147483647 then
    raise exception using
      errcode = '22003',
      message = 'The reservation total exceeds the supported amount.';
  end if;

  v_reference :=
    'MGH-' || to_char(current_date, 'YYYYMMDD') || '-' ||
    upper(replace(gen_random_uuid()::text, '-', ''));

  insert into public.reservations (
    reference,
    room_id,
    check_in,
    check_out,
    adults,
    children,
    first_name,
    last_name,
    email,
    phone,
    country,
    arrival_time,
    notes,
    total_xof,
    status
  ) values (
    v_reference,
    p_room_id,
    p_check_in,
    p_check_out,
    p_adults,
    p_children,
    btrim(p_first_name),
    btrim(p_last_name),
    coalesce(btrim(p_email), ''),
    btrim(p_phone),
    nullif(btrim(p_country), ''),
    nullif(btrim(p_arrival_time), ''),
    nullif(btrim(p_notes), ''),
    v_total::integer,
    'confirmed'
  )
  returning total_xof into v_saved_total;

  return jsonb_build_object(
    'reference', v_reference,
    'status', 'confirmed',
    'nights', v_nights,
    'nightly_rate_xof', v_room.price_xof,
    'normal_total_xof', v_subtotal,
    'promotion_percent', coalesce(v_discount_percent, 0),
    'discount_xof', v_discount,
    'total_xof', v_saved_total
  );
end;
$function$;

-- Expose only the offer applicable to one active room and requested stay.
-- This lookup is installed in the same transaction as the booking calculation,
-- so public pages cannot advertise a promotion before the server applies it.
create or replace function public.get_applicable_promotion(
  p_room_id text,
  p_check_in date,
  p_check_out date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_promotion record;
begin
  if p_room_id is null
     or p_check_in is null
     or p_check_out is null
     or p_check_in < current_date
     or p_check_out <= p_check_in then
    raise exception using
      errcode = '22023',
      message = 'The promotion lookup dates are invalid.';
  end if;

  if not exists (
    select 1 from public.rooms r
     where r.id = p_room_id and r.active
  ) then
    return null;
  end if;

  select p.discount_percent, p.start_date, p.end_date
    into v_promotion
    from public.room_promotions p
   where p.active
     and p.discount_percent between 1 and 100
     and p.start_date <= p.end_date
     and p.start_date <= p_check_in
     and p.end_date >= p_check_out - 1
     and (p.room_id = p_room_id or p.room_id is null)
   order by case when p.room_id = p_room_id then 0 else 1 end,
            p.discount_percent desc,
            p.id asc
   limit 1;

  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'room_id', p_room_id,
    'discount_percent', v_promotion.discount_percent,
    'start_date', v_promotion.start_date,
    'end_date', v_promotion.end_date
  );
end;
$function$;
revoke all on function public.get_applicable_promotion(text, date, date)
  from public, anon, authenticated;
grant execute on function public.get_applicable_promotion(text, date, date)
  to anon, authenticated;

notify pgrst, 'reload schema';

commit;
