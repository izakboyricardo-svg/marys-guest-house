-- Mary's Guest House — diagnostic SQL strictly read-only
-- Project: lewdluivyxdjggysdkzz (as configured in js/supabase.js)
-- Execute manually in Supabase SQL Editor while connected as the database owner.
-- This script only selects from PostgreSQL catalog views and aggregates reservation data.
-- It does not expose client names, emails, phones, notes or API secrets.

-- 1. Columns and types: core tables
select
  table_name,
  ordinal_position,
  column_name,
  data_type,
  udt_schema,
  udt_name,
  is_nullable,
  column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in (
    'rooms',
    'reservations',
    'testimonials',
    'settings',
    'mgh_booking_admins'
  )
order by table_name, ordinal_position;

-- 2. Presence and columns of promotion tables, if present
select
  table_name,
  ordinal_position,
  column_name,
  data_type,
  udt_schema,
  udt_name,
  is_nullable,
  column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in ('room_promotions', 'promotions')
order by table_name, ordinal_position;

-- 3. Relations that match the room-promotions naming
select
  n.nspname as table_schema,
  c.relname as relation_name,
  c.relkind,
  pg_size_pretty(pg_total_relation_size(c.oid)) as total_size
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relname in ('room_promotions', 'promotions')
order by c.relname;

-- 4. Active triggers on reservations
select
  t.tgname as trigger_name,
  t.tgenabled as enabled_state,
  case
    when t.tgtype & 2 = 2 then 'BEFORE'
    else 'AFTER/INSTEAD'
  end as timing,
  (t.tgtype & 2 = 2) as is_before,
  (t.tgtype & 64 = 64) as is_instead_of,
  (t.tgtype & 4 = 4) as on_insert,
  (t.tgtype & 8 = 8) as on_delete,
  (t.tgtype & 16 = 16) as on_update,
  (t.tgtype & 32 = 32) as on_truncate,
  pg_get_function_identity_arguments(p.oid) as function_arguments,
  n.nspname || '.' || p.proname as function_name,
  pg_get_triggerdef(t.oid, true) as trigger_definition
from pg_trigger t
join pg_class rel on rel.oid = t.tgrelid
join pg_namespace rel_ns on rel_ns.oid = rel.relnamespace
join pg_proc p on p.oid = t.tgfoid
join pg_namespace n on n.oid = p.pronamespace
where not t.tgisinternal
  and rel_ns.nspname = 'public'
  and rel.relname = 'reservations'
order by t.tgname;

-- 5. Complete definitions of trigger functions on reservations
select
  n.nspname || '.' || p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as signature,
  p.prosecdef as security_definer,
  p.proconfig as search_path_settings,
  pg_get_functiondef(p.oid) as complete_definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where p.oid in (
  select distinct t.tgfoid
  from pg_trigger t
  join pg_class rel on rel.oid = t.tgrelid
  join pg_namespace rel_ns on rel_ns.oid = rel.relnamespace
  where not t.tgisinternal
    and rel_ns.nspname = 'public'
    and rel.relname = 'reservations'
)
order by function_name;

-- 6. Exact anti-overlap constraint: name and SQL definition
select
  c.conname as constraint_name,
  c.convalidated as is_valid,
  c.contype as constraint_type,
  pg_get_constraintdef(c.oid, true) as exact_definition
from pg_constraint c
join pg_class t on t.oid = c.conrelid
join pg_namespace n on t.relnamespace = n.oid
where n.nspname = 'public'
  and t.relname = 'reservations'
  and (
    c.conname = 'reservations_room_id_daterange_excl'
    or (
      c.contype = 'x'
      and pg_get_constraintdef(c.oid, true) ilike '%daterange%'
    )
  )
order by c.conname;

-- 7. All exclusion constraints on reservations
select
  c.conname as constraint_name,
  c.convalidated as is_valid,
  pg_get_constraintdef(c.oid, true) as exact_definition
from pg_constraint c
join pg_class t on t.oid = c.conrelid
join pg_namespace n on t.relnamespace = n.oid
where n.nspname = 'public'
  and t.relname = 'reservations'
  and c.contype = 'x'
order by c.conname;

-- 8. Reservation totals grouped only by status
select
  coalesce(status, '<null>') as status,
  count(*) as reservation_count,
  count(*) filter (
    where check_out >= current_date
  ) as active_or_future_count
from public.reservations
group by status
order by status;

-- 9. Pending reservations without exposing personal fields
select
  reference,
  room_id,
  status,
  check_in,
  check_out,
  created_at,
  adults,
  children,
  total_xof
from public.reservations
where status = 'pending'
order by check_in, room_id, reference;

-- 10. Confirmed overlaps and pending/confirmed overlaps
with numbered_reservations as (
  select
    r.*,
    row_number() over (
      order by r.room_id, r.check_in, coalesce(r.reference, ''), r.created_at
    ) as reservation_row
  from public.reservations r
  where r.status in ('pending', 'confirmed')
)
select
  a.room_id,
  a.reference as reservation_a,
  b.reference as reservation_b,
  a.status as status_a,
  b.status as status_b,
  greatest(a.check_in, b.check_in) as overlap_start,
  least(a.check_out, b.check_out) as overlap_end,
  a.check_in as a_check_in,
  a.check_out as a_check_out,
  b.check_in as b_check_in,
  b.check_out as b.check_out
from numbered_reservations a
join numbered_reservations b
  on b.room_id = a.room_id
 and b.reservation_row > a.reservation_row
 and a.check_in < b.check_out
 and a.check_out > b.check_in
order by a.room_id, overlap_start, a.reference, b.reference;

-- 11. RPC definitions and exact signatures
select
  n.nspname as function_schema,
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as identity_arguments,
  pg_get_function_result(p.oid) as result_type,
  p.prokind as kind,
  p.prosecdef as security_definer,
  p.proconfig as search_path_settings,
  pg_get_functiondef(p.oid) as complete_definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'create_confirmed_reservation',
    'create_pending_reservation',
    'get_room_availability',
    'get_occupied_room_periods',
    'is_mgh_booking_admin',
    'admin_set_reservation_status',
    'admin_cancel_reservation',
    'admin_set_room_price',
    'admin_save_promotion',
    'admin_delete_promotion',
    'admin_reservation_statistics',
    'submit_public_testimonial',
    'get_applicable_promotion',
    'set_reservation_defaults'
  )
order by p.proname, identity_arguments;

-- 12. EXECUTE rights for concerned RPCs
select
  n.nspname as function_schema,
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as identity_arguments,
  r.rolname as role_name,
  has_function_privilege(r.oid, p.oid, 'EXECUTE') as has_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
cross join pg_roles r
where n.nspname = 'public'
  and r.rolname in ('anon', 'authenticated', 'service_role')
  and p.proname in (
    'create_confirmed_reservation',
    'create_pending_reservation',
    'get_room_availability',
    'get_occupied_room_periods',
    'is_mgh_booking_admin',
    'admin_set_reservation_status',
    'admin_cancel_reservation',
    'admin_set_room_price',
    'admin_save_promotion',
    'admin_delete_promotion',
    'admin_reservation_statistics',
    'submit_public_testimonial',
    'get_applicable_promotion'
  )
order by p.proname, identity_arguments, r.rolname;

-- 13. Booking and owner RPC definitions; legacy manual-status RPCs must be revoked
select
  p.proname,
  pg_get_function_identity_arguments(p.oid) as identity_arguments,
  pg_get_function_result(p.oid) as result_type,
  p.prosecdef as security_definer,
  p.proconfig as search_path_settings,
  pg_get_functiondef(p.oid) as complete_definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'is_mgh_booking_admin',
    'create_confirmed_reservation',
    'admin_cancel_reservation',
    'create_pending_reservation',
    'admin_set_reservation_status'
  )
order by p.proname, identity_arguments;

-- 14. RLS status for concerned tables
select
  n.nspname as table_schema,
  c.relname as table_name,
  c.relrowsecurity as rls_enabled,
  c.relforcerowsecurity as rls_force_enabled
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relname in (
    'rooms',
    'reservations',
    'testimonials',
    'settings',
    'mgh_booking_admins',
    'room_promotions',
    'promotions'
  )
order by c.relname;

-- 15. Complete RLS policies for concerned tables
select
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual as using_expression,
  with_check as with_check_expression
from pg_policies
where schemaname = 'public'
  and tablename in (
    'rooms',
    'reservations',
    'testimonials',
    'settings',
    'mgh_booking_admins',
    'room_promotions',
    'promotions'
  )
order by tablename, policyname;

-- 16. Table privileges for anon, authenticated and service_role
select
  grantee,
  table_name,
  privilege_type,
  is_grantable
from information_schema.role_table_grants
where table_schema = 'public'
  and grantee in ('anon', 'authenticated', 'service_role')
  and table_name in (
    'rooms',
    'reservations',
    'testimonials',
    'settings',
    'mgh_booking_admins',
    'room_promotions',
    'promotions'
  )
order by table_name, grantee, privilege_type;

-- 17. Has-table-privilege matrix
select
  r.rolname as role_name,
  t.table_name,
  has_table_privilege(r.oid, 'public.' || t.table_name, 'SELECT') as can_select,
  has_table_privilege(r.oid, 'public.' || t.table_name, 'INSERT') as can_insert,
  has_table_privilege(r.oid, 'public.' || t.table_name, 'UPDATE') as can_update,
  has_table_privilege(r.oid, 'public.' || t.table_name, 'DELETE') as can_delete
from pg_roles r
cross join (
  select table_name
  from information_schema.tables
  where table_schema = 'public'
    and table_name in (
      'rooms',
      'reservations',
      'testimonials',
      'settings',
      'mgh_booking_admins',
      'room_promotions',
      'promotions'
    )
) t
where r.rolname in ('anon', 'authenticated', 'service_role')
order by t.table_name, r.rolname;

-- 18. Column privileges for protected tables
select
  grantee,
  table_name,
  column_name,
  privilege_type,
  is_grantable
from information_schema.column_privileges
where table_schema = 'public'
  and grantee in ('anon', 'authenticated', 'service_role')
  and table_name in (
    'rooms',
    'reservations',
    'testimonials',
    'settings',
    'mgh_booking_admins',
    'room_promotions',
    'promotions'
  )
order by table_name, grantee, column_name, privilege_type;

-- 19. Masked administrator identities and Auth links
-- Uses dynamic SQL so the script remains safe if mgh_booking_admins is absent.
do $$
declare
  v_admin record;
begin
  if to_regclass('public.mgh_booking_admins') is null then
    raise notice 'mgh_booking_admins: ABSENT';
    return;
  end if;

  for v_admin in execute $sql$
    select
      row_number() over (order by created_at, user_id) as admin_row,
      left(user_id::text, 8) || '…' || right(user_id::text, 4) as masked_user_id,
      created_at,
      exists (
        select 1
        from auth.users u
        where u.id = m.user_id
      ) as exists_in_auth_users
    from public.mgh_booking_admins m
    order by created_at, user_id
  $sql$
  loop
    raise notice 'admin_row=% masked_user_id=% created_at=% exists_in_auth_users=%',
      v_admin.admin_row,
      v_admin.masked_user_id,
      v_admin.created_at,
      v_admin.exists_in_auth_users;
  end loop;
end;
$$;

-- 20. Owner authorization result for the current SQL session, if authenticated
-- The function is called dynamically only when it exists.
do $$
declare
  v_is_admin boolean;
  v_uid text;
begin
  v_uid := nullif(auth.uid()::text, '');

  if v_uid is null then
    raise notice 'masked_current_auth_context=<none> is_mgh_booking_admin=<not-applicable-in-this-session>';
  elsif to_regprocedure('public.is_mgh_booking_admin()') is null then
    raise notice 'masked_current_auth_context=% is_mgh_booking_admin=FUNCTION_ABSENT',
      left(v_uid, 8) || '…' || right(v_uid, 4);
  else
    execute 'select public.is_mgh_booking_admin()' into v_is_admin;
    raise notice 'masked_current_auth_context=% is_mgh_booking_admin=%',
      left(v_uid, 8) || '…' || right(v_uid, 4),
      v_is_admin;
  end if;
end;
$$;

-- 21. Confirm presence of key public/admin RPCs
select
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as identity_arguments,
  pg_get_function_result(p.oid) as result_type,
  p.prosecdef as security_definer,
  p.proconfig as search_path_settings
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'is_mgh_booking_admin',
    'admin_set_reservation_status',
    'create_confirmed_reservation',
    'create_pending_reservation',
    'get_room_availability',
    'get_occupied_room_periods',
    'admin_cancel_reservation',
    'admin_set_room_price',
    'admin_save_promotion',
    'admin_delete_promotion',
    'admin_reservation_statistics',
    'submit_public_testimonial'
  )
order by p.proname, identity_arguments;
