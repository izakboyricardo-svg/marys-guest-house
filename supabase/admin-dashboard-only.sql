-- Mary's Guest House: admin dashboard, promotions and testimonial support.
-- Review the output of preflight-readonly.sql before running this migration.
-- This migration does NOT create or replace create_confirmed_reservation,
-- availability functions, reservation triggers, overlap constraints, or
-- reservation totals. It must be applied only after reviewing the current
-- deployed schema and policies. It adds the offer-management store and public
-- offer lookup only; verify the deployed booking RPC already applies offers
-- server-side before activating any promotion. Do not replace that RPC here.

begin;

do $$
declare
  v_column text;
begin
  if to_regclass('public.rooms') is null
     or to_regclass('public.reservations') is null
     or to_regclass('public.testimonials') is null then
    raise exception 'Expected rooms, reservations and testimonials tables; run preflight-readonly.sql and review the schema first.';
  end if;
  if to_regprocedure('public.is_mgh_booking_admin()') is null then
    raise exception 'Required owner authorization function public.is_mgh_booking_admin() is missing.';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'rooms'
       and column_name = 'id' and data_type = 'text'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'rooms'
       and column_name = 'price_xof' and data_type = 'integer'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'rooms'
       and column_name = 'active' and data_type = 'boolean'
  ) then
    raise exception 'rooms columns do not match the expected id/price_xof/active contract; no dashboard changes were applied.';
  end if;
  foreach v_column in array array['name_fr', 'name_en', 'capacity'] loop
    if not exists (
      select 1 from information_schema.columns
       where table_schema = 'public' and table_name = 'rooms'
         and column_name = v_column
    ) then
      raise exception 'Required rooms column % is missing; no dashboard changes were applied.', v_column;
    end if;
  end loop;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'reservations'
       and column_name = 'reference' and data_type = 'text'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'reservations'
       and column_name = 'status'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'reservations'
       and column_name = 'total_xof'
  ) then
    raise exception 'reservations columns do not match the dashboard contract; no dashboard changes were applied.';
  end if;
  foreach v_column in array array[
    'room_id', 'check_in', 'check_out', 'adults', 'children', 'first_name',
    'last_name', 'email', 'phone', 'country', 'arrival_time', 'notes', 'created_at'
  ] loop
    if not exists (
      select 1 from information_schema.columns
       where table_schema = 'public' and table_name = 'reservations'
         and column_name = v_column
    ) then
      raise exception 'Required reservations column % is missing; no dashboard changes were applied.', v_column;
    end if;
  end loop;
  if exists (
    select 1 from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public' and t.relname = 'reservations'
      and c.contype = 'c' and pg_get_constraintdef(c.oid) ilike '%status%'
      and pg_get_constraintdef(c.oid) not ilike '%cancelled%'
  ) then
    raise exception 'An existing reservations status constraint does not allow cancelled; review it without changing booking rules.';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'testimonials'
       and column_name = 'author'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'testimonials'
       and column_name = 'rating'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'testimonials'
       and column_name = 'message'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'testimonials'
       and column_name = 'status'
  ) then
    raise exception 'testimonials columns do not match the dashboard contract; no dashboard changes were applied.';
  end if;
  foreach v_column in array array['id', 'created_at'] loop
    if not exists (
      select 1 from information_schema.columns
       where table_schema = 'public' and table_name = 'testimonials'
         and column_name = v_column
    ) then
      raise exception 'Required testimonials column % is missing; no dashboard changes were applied.', v_column;
    end if;
  end loop;
  if exists (
    select 1 from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public' and t.relname = 'testimonials'
      and c.contype = 'c' and pg_get_constraintdef(c.oid) ilike '%status%'
      and (pg_get_constraintdef(c.oid) not ilike '%pending%'
        or pg_get_constraintdef(c.oid) not ilike '%approved%'
        or pg_get_constraintdef(c.oid) not ilike '%rejected%')
  ) then
    raise exception 'An existing testimonials status constraint does not allow pending/approved/rejected; review the actual workflow before applying.';
  end if;
  if exists (
    select 1
      from pg_trigger t
      join pg_class c on c.oid = t.tgrelid
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
       and c.relname = 'reservations'
       and not t.tgisinternal
       and t.tgenabled <> 'D'
       and (t.tgtype & 16) = 16
  ) then
    raise exception 'An enabled UPDATE trigger exists on reservations. Review it before enabling dashboard cancellation so historical totals cannot be changed.';
  end if;
end;
$$;

-- A null room_id represents an offer applicable to every room.
create table if not exists public.room_promotions (
  id bigint generated by default as identity primary key,
  room_id text references public.rooms(id) on delete cascade,
  name text not null,
  discount_percent integer not null check (discount_percent between 1 and 100),
  start_date date not null,
  end_date date not null check (end_date >= start_date),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'room_promotions'
       and column_name = 'room_id' and data_type = 'text'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'room_promotions'
       and column_name = 'discount_percent' and data_type = 'integer'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'room_promotions'
       and column_name = 'start_date' and data_type = 'date'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'room_promotions'
       and column_name = 'end_date' and data_type = 'date'
  ) or not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'room_promotions'
       and column_name = 'active' and data_type = 'boolean'
  ) then
    raise exception 'room_promotions exists with an unexpected schema; review it before continuing.';
  end if;
end;
$$;

create index if not exists room_promotions_room_dates_dashboard_idx
  on public.room_promotions (room_id, start_date, end_date)
  where active = true;

-- Owner-only dashboard RPCs. None of these functions changes booking rules.
create or replace function public.admin_cancel_reservation(p_reference text)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_status text;
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode = '42501', message = 'Administrator access required.';
  end if;
  select status into v_status
    from public.reservations
   where reference = p_reference
   for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'Reservation not found.';
  end if;
  if v_status <> 'confirmed' then
    raise exception using errcode = '55000', message = 'Only confirmed reservations can be cancelled.';
  end if;
  update public.reservations set status = 'cancelled'
   where reference = p_reference;
  return jsonb_build_object('reference', p_reference, 'status', 'cancelled');
end;
$function$;
revoke all on function public.admin_cancel_reservation(text) from public, anon, authenticated;
grant execute on function public.admin_cancel_reservation(text) to authenticated;

create or replace function public.admin_set_room_price(p_room_id text, p_price_xof integer)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode = '42501', message = 'Administrator access required.';
  end if;
  if p_room_id is null or p_price_xof is null or p_price_xof < 0 then
    raise exception using errcode = '22023', message = 'Invalid room price.';
  end if;
  update public.rooms set price_xof = p_price_xof where id = p_room_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'Room not found.';
  end if;
  return jsonb_build_object('room_id', p_room_id, 'price_xof', p_price_xof);
end;
$function$;
revoke all on function public.admin_set_room_price(text, integer) from public, anon, authenticated;
grant execute on function public.admin_set_room_price(text, integer) to authenticated;

create or replace function public.admin_save_promotion(
  p_id bigint, p_room_id text, p_name text, p_discount_percent integer,
  p_start_date date, p_end_date date, p_active boolean
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_id bigint;
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode = '42501', message = 'Administrator access required.';
  end if;
  if nullif(btrim(p_name), '') is null
     or length(p_name) > 100
     or p_discount_percent is null
     or p_discount_percent not between 1 and 100
     or p_start_date is null or p_end_date is null
     or p_end_date < p_start_date
     or (p_room_id is not null and not exists (select 1 from public.rooms where id = p_room_id and active)) then
    raise exception using errcode = '22023', message = 'Invalid promotion.';
  end if;
  if p_id is null then
    insert into public.room_promotions (room_id, name, discount_percent, start_date, end_date, active)
    values (p_room_id, btrim(p_name), p_discount_percent, p_start_date, p_end_date, coalesce(p_active, true))
    returning id into v_id;
  else
    update public.room_promotions
       set room_id = p_room_id, name = btrim(p_name), discount_percent = p_discount_percent,
           start_date = p_start_date, end_date = p_end_date, active = coalesce(p_active, true)
     where id = p_id returning id into v_id;
    if not found then
      raise exception using errcode = 'P0002', message = 'Promotion not found.';
    end if;
  end if;
  return jsonb_build_object('id', v_id);
end;
$function$;
revoke all on function public.admin_save_promotion(bigint, text, text, integer, date, date, boolean) from public, anon, authenticated;
grant execute on function public.admin_save_promotion(bigint, text, text, integer, date, date, boolean) to authenticated;

create or replace function public.admin_delete_promotion(p_id bigint)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode = '42501', message = 'Administrator access required.';
  end if;
  delete from public.room_promotions where id = p_id;
end;
$function$;
revoke all on function public.admin_delete_promotion(bigint) from public, anon, authenticated;
grant execute on function public.admin_delete_promotion(bigint) to authenticated;

create or replace function public.admin_reservation_statistics()
returns jsonb
language plpgsql
stable
security definer
set search_path = pg_catalog, public
as $function$
begin
  if not public.is_mgh_booking_admin() then
    raise exception using errcode = '42501', message = 'Administrator access required.';
  end if;
  return (
    with booking_totals as (
      select count(*) as total,
             count(*) filter (where status = 'confirmed') as confirmed,
             count(*) filter (where status = 'cancelled') as cancelled,
             coalesce(sum(total_xof) filter (where status = 'confirmed'), 0) as confirmed_revenue_xof
        from public.reservations
    ), room_totals as (
      select count(distinct rooms.id) as active_rooms,
             count(distinct r.room_id) filter (where r.check_in <= current_date and r.check_out > current_date) as occupied_rooms_today
        from public.rooms rooms
        left join public.reservations r on r.room_id = rooms.id and r.status in ('pending', 'confirmed')
       where rooms.active
    )
    select jsonb_build_object(
      'total', b.total, 'confirmed', b.confirmed, 'cancelled', b.cancelled,
      'confirmed_revenue_xof', b.confirmed_revenue_xof,
      'active_rooms', r.active_rooms, 'occupied_rooms_today', r.occupied_rooms_today,
      'occupied_room_percent', coalesce(round(100.0 * r.occupied_rooms_today / nullif(r.active_rooms, 0), 1), 0)
    ) from booking_totals b cross join room_totals r
  );
end;
$function$;
revoke all on function public.admin_reservation_statistics() from public, anon, authenticated;
grant execute on function public.admin_reservation_statistics() to authenticated;

-- Anonymous clients can submit only through the validated RPC; all new rows are pending.
create or replace function public.submit_public_testimonial(p_author text, p_rating integer, p_message text)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
begin
  if nullif(btrim(p_author), '') is null or length(btrim(p_author)) > 100
     or p_rating is null or p_rating not between 1 and 5
     or nullif(btrim(p_message), '') is null
     or length(btrim(p_message)) < 15 or length(btrim(p_message)) > 1000 then
    raise exception using errcode = '22023', message = 'The testimonial details are invalid.';
  end if;
  insert into public.testimonials (author, rating, message, status)
  values (btrim(p_author), p_rating, btrim(p_message), 'pending');
end;
$function$;
revoke all on function public.submit_public_testimonial(text, integer, text) from public, anon, authenticated;
grant execute on function public.submit_public_testimonial(text, integer, text) to anon, authenticated;

-- Enable (never disable) RLS and constrain the dashboard-facing tables.
alter table public.rooms enable row level security;
alter table public.reservations enable row level security;
alter table public.testimonials enable row level security;
alter table public.room_promotions enable row level security;

do $$
begin
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='rooms' and policyname='rooms_dashboard_owner_read') then
    create policy rooms_dashboard_owner_read on public.rooms for select to authenticated using (public.is_mgh_booking_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='reservations' and policyname='reservations_dashboard_owner_read') then
    create policy reservations_dashboard_owner_read on public.reservations for select to authenticated using (public.is_mgh_booking_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='reservations' and policyname='reservations_dashboard_owner_guard') then
    create policy reservations_dashboard_owner_guard on public.reservations as restrictive for select to authenticated using (public.is_mgh_booking_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='testimonials' and policyname='testimonials_dashboard_public_approved') then
    create policy testimonials_dashboard_public_approved on public.testimonials for select to anon, authenticated using (status = 'approved');
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='testimonials' and policyname='testimonials_dashboard_owner_manage') then
    create policy testimonials_dashboard_owner_manage on public.testimonials for all to authenticated
      using (public.is_mgh_booking_admin()) with check (public.is_mgh_booking_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='testimonials' and policyname='testimonials_dashboard_anon_guard') then
    create policy testimonials_dashboard_anon_guard on public.testimonials as restrictive for select to anon using (status = 'approved');
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='testimonials' and policyname='testimonials_dashboard_auth_read_guard') then
    create policy testimonials_dashboard_auth_read_guard on public.testimonials as restrictive for select to authenticated
      using (status = 'approved' or public.is_mgh_booking_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='testimonials' and policyname='testimonials_dashboard_auth_insert_guard') then
    create policy testimonials_dashboard_auth_insert_guard on public.testimonials as restrictive for insert to authenticated with check (public.is_mgh_booking_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='testimonials' and policyname='testimonials_dashboard_auth_update_guard') then
    create policy testimonials_dashboard_auth_update_guard on public.testimonials as restrictive for update to authenticated
      using (public.is_mgh_booking_admin()) with check (public.is_mgh_booking_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='testimonials' and policyname='testimonials_dashboard_auth_delete_guard') then
    create policy testimonials_dashboard_auth_delete_guard on public.testimonials as restrictive for delete to authenticated using (public.is_mgh_booking_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='room_promotions' and policyname='room_promotions_dashboard_owner') then
    create policy room_promotions_dashboard_owner on public.room_promotions for all to authenticated
      using (public.is_mgh_booking_admin()) with check (public.is_mgh_booking_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='room_promotions' and policyname='room_promotions_dashboard_owner_guard') then
    create policy room_promotions_dashboard_owner_guard on public.room_promotions as restrictive for all to authenticated
      using (public.is_mgh_booking_admin()) with check (public.is_mgh_booking_admin());
  end if;
end;
$$;

revoke all on public.reservations from public, anon, authenticated;
grant select on public.reservations to authenticated;
grant select on public.rooms to authenticated;
revoke all on public.testimonials from public, anon, authenticated;
grant select on public.testimonials to anon, authenticated;
grant insert, update, delete on public.testimonials to authenticated;
revoke all on public.room_promotions from public, anon, authenticated;
grant select, insert, update, delete on public.room_promotions to authenticated;

notify pgrst, 'reload schema';
commit;
