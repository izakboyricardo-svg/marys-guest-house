-- Mary's Guest House post-migration verification.
-- READ ONLY: run after both reviewed migrations have been applied.
-- No rows or schema objects are created, updated, or deleted by this file.

-- 1. Required promotion table columns and types.
select table_name, column_name, data_type, is_nullable, column_default
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'room_promotions'
 order by ordinal_position;

-- 2. Promotion checks and room foreign key.
select c.conname, c.contype, c.convalidated, pg_get_constraintdef(c.oid, true) as definition
  from pg_constraint c
 where c.conrelid = to_regclass('public.room_promotions')
 order by c.conname;

-- 3. Booking and public promotion RPC definitions and security attributes.
select p.proname,
       pg_get_function_identity_arguments(p.oid) as identity_arguments,
       pg_get_function_result(p.oid) as result_type,
       p.prosecdef as security_definer,
       p.proconfig as search_path_settings,
       p.provolatile,
       p.prosrc
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('create_confirmed_reservation', 'get_applicable_promotion')
 order by p.proname;

-- 4. Execution rights: public users may check one applicable offer, while only
-- authenticated owner sessions may call the administrative RPCs.
select p.proname,
       pg_get_function_identity_arguments(p.oid) as identity_arguments,
       r.rolname,
       has_function_privilege(r.oid, p.oid, 'EXECUTE') as can_execute
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  cross join pg_roles r
 where n.nspname = 'public'
   and p.proname in (
     'get_applicable_promotion', 'admin_cancel_reservation',
     'admin_set_room_price', 'admin_save_promotion',
     'admin_delete_promotion', 'submit_public_testimonial'
   )
   and r.rolname in ('anon', 'authenticated')
 order by p.proname, identity_arguments, r.rolname;

-- 5. RLS flags, effective table grants and visible policies.
select c.relname as table_name,
       c.relrowsecurity as rls_enabled,
       c.relforcerowsecurity as rls_forced
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and c.relname in ('rooms', 'reservations', 'testimonials', 'room_promotions')
 order by c.relname;

select r.rolname,
       t.table_name,
       has_table_privilege(r.oid, 'public.' || t.table_name, 'SELECT') as can_select,
       has_table_privilege(r.oid, 'public.' || t.table_name, 'INSERT') as can_insert,
       has_table_privilege(r.oid, 'public.' || t.table_name, 'UPDATE') as can_update,
       has_table_privilege(r.oid, 'public.' || t.table_name, 'DELETE') as can_delete
  from pg_roles r
  cross join (values ('reservations'), ('testimonials'), ('room_promotions')) as t(table_name)
 where r.rolname in ('anon', 'authenticated')
 order by t.table_name, r.rolname;

select schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
  from pg_policies
 where schemaname = 'public'
   and tablename in ('rooms', 'reservations', 'testimonials', 'room_promotions')
 order by tablename, policyname;

-- 6. Existing reservation totals are intentionally not altered by these
-- migrations. Compare this aggregate with a previously captured baseline if a
-- before/after data audit is required; this query alone cannot reconstruct it.
select count(*) as reservation_count,
       coalesce(sum(total_xof::numeric), 0::numeric) as total_xof_sum
  from public.reservations;
