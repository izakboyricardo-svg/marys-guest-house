-- Mary's Guest House — Supabase preflight (strictly read-only).
-- Expected Supabase project ref from the previous preflight: lewdluivyxdjggysdkzz.
-- Run this file in the SQL Editor of the intended Supabase project.
-- Every executable statement below is a SELECT over application data or
-- PostgreSQL catalogs. It does not call application RPCs or change schema,
-- policies, privileges, functions, triggers, constraints, or data.
-- Review each result set before considering either migration.

-- 0. Confirm the database/session where the inspection is running.
select current_database() as database_name,
       current_user as sql_editor_role,
       current_setting('server_version') as postgres_version,
       current_setting('search_path') as session_search_path;

-- 1. Expected public relations: absence is visible as a row with present=false.
with expected(table_name, purpose) as (
  values
    ('rooms', 'room catalogue and prices'),
    ('reservations', 'booking records'),
    ('testimonials', 'public and admin testimonials'),
    ('settings', 'site settings, if used'),
    ('mgh_booking_admins', 'owner authorization membership'),
    ('room_promotions', 'room/global offers'),
    ('promotions', 'legacy-name check; not used by the prepared migrations')
)
select e.table_name, e.purpose, c.relkind,
       coalesce(c.relrowsecurity, false) as rls_enabled,
       coalesce(c.relforcerowsecurity, false) as rls_force_enabled,
       c.oid is not null as present
from expected e
left join pg_namespace n on n.nspname = 'public'
left join pg_class c on c.relnamespace = n.oid and c.relname = e.table_name
order by e.table_name;

-- 2. Actual columns, types, nullability, defaults, and identity metadata.
select table_name, ordinal_position, column_name, data_type, udt_schema,
       udt_name, is_nullable, column_default, is_identity, identity_generation
from information_schema.columns
where table_schema = 'public'
  and table_name in ('rooms','reservations','testimonials','settings',
                     'mgh_booking_admins','room_promotions','promotions')
order by table_name, ordinal_position;

-- 3. Column contract checks used by the two prepared migrations.
-- expected_type or expected_nullable is NULL where the migration checks only
-- for presence; the actual value is still shown in this result.
with expected(table_name, column_name, expected_type, expected_nullable, required_by) as (
  values
    ('rooms','id','text','NO','both migrations'),
    ('rooms','price_xof','integer','NO','promotion booking; admin price RPC'),
    ('rooms','active','boolean','NO','promotion booking; active-room check'),
    ('rooms','capacity','integer',null,'promotion booking'),
    ('rooms','name_fr',null,null,'admin dashboard'),
    ('rooms','name_en',null,null,'admin dashboard'),
    ('reservations','reference','text',null,'admin dashboard'),
    ('reservations','room_id','text',null,'booking/dashboard'),
    ('reservations','check_in','date',null,'booking/dashboard'),
    ('reservations','check_out','date',null,'booking/dashboard'),
    ('reservations','adults','integer',null,'booking/dashboard'),
    ('reservations','children','integer',null,'booking/dashboard'),
    ('reservations','first_name',null,null,'booking/dashboard'),
    ('reservations','last_name',null,null,'booking/dashboard'),
    ('reservations','email',null,null,'booking/dashboard'),
    ('reservations','phone',null,null,'booking/dashboard'),
    ('reservations','country',null,null,'booking/dashboard'),
    ('reservations','arrival_time',null,null,'booking/dashboard'),
    ('reservations','notes',null,null,'booking/dashboard'),
    ('reservations','created_at',null,null,'admin dashboard'),
    ('reservations','status',null,null,'booking/dashboard'),
    ('reservations','total_xof','integer','NO','promotion booking'),
    ('testimonials','id',null,null,'admin dashboard'),
    ('testimonials','author',null,null,'testimonial RPC/dashboard'),
    ('testimonials','rating',null,null,'testimonial RPC/dashboard'),
    ('testimonials','message',null,null,'testimonial RPC/dashboard'),
    ('testimonials','status',null,null,'testimonial RPC/dashboard'),
    ('testimonials','created_at',null,null,'admin dashboard'),
    ('room_promotions','id','bigint','NO','promotion booking'),
    ('room_promotions','room_id','text','YES','promotion booking; NULL means global'),
    ('room_promotions','name','text','NO','promotion booking/admin'),
    ('room_promotions','discount_percent','integer','NO','promotion booking'),
    ('room_promotions','start_date','date','NO','promotion booking'),
    ('room_promotions','end_date','date','NO','promotion booking'),
    ('room_promotions','active','boolean','NO','promotion booking'),
    ('room_promotions','created_at','timestamp with time zone','NO','promotion booking')
), actual as (
  select table_name, column_name, data_type, is_nullable, is_identity
  from information_schema.columns where table_schema = 'public'
)
select e.table_name, e.column_name, e.required_by,
       e.expected_type, a.data_type as actual_type,
       e.expected_nullable, a.is_nullable as actual_nullable,
       a.is_identity,
       case
         when a.column_name is null then 'MISSING'
         when e.expected_type is not null and a.data_type <> e.expected_type then 'TYPE_MISMATCH'
         when e.expected_nullable is not null and a.is_nullable <> e.expected_nullable then 'NULLABILITY_MISMATCH'
         else 'PRESENT / MATCHES CHECKED CONTRACT'
       end as check_result
from expected e
left join actual a using (table_name, column_name)
order by e.table_name, e.column_name;

-- 4. All constraints on relevant tables, including validation state and exact
-- PostgreSQL-rendered definition. Use this to inspect status/rating constraints
-- and booking protections without changing them.
select n.nspname as schema_name, t.relname as table_name,
       c.conname as constraint_name, c.contype as constraint_type,
       c.convalidated as is_validated, c.condeferrable as is_deferrable,
       c.condeferred as initially_deferred,
       pg_get_constraintdef(c.oid, true) as exact_definition
from pg_constraint c
join pg_class t on t.oid = c.conrelid
join pg_namespace n on n.oid = t.relnamespace
where n.nspname = 'public'
  and t.relname in ('rooms','reservations','testimonials','room_promotions')
order by t.relname, c.contype, c.conname;

-- 5. Explicit promotion-table compatibility checks. All required conditions
-- must be TRUE before promotion-booking-migration.sql is considered compatible.
with promo as (
  select to_regclass('public.room_promotions') as table_oid,
         to_regclass('public.rooms') as rooms_oid
), checks as (
  select 'room_promotions exists as a table' as requirement,
         exists (select 1 from pg_class c
           where c.oid=p.table_oid and c.relkind in ('r','p')) as passes
  from promo p
  union all
  select 'id is bigint identity NOT NULL primary key',
    exists (
      select 1 from information_schema.columns c
      where c.table_schema='public' and c.table_name='room_promotions'
        and c.column_name='id' and c.data_type='bigint'
        and c.is_nullable='NO' and c.is_identity='YES'
    ) and exists (
      select 1 from pg_constraint c
      where c.conrelid=(select table_oid from promo) and c.contype='p'
        and cardinality(c.conkey)=1
        and c.conkey[1]=(select a.attnum from pg_attribute a
          where a.attrelid=c.conrelid and a.attname='id' and not a.attisdropped)
    )
  union all
  select 'room_id is nullable text (NULL denotes global offer)',
    exists (select 1 from information_schema.columns c
      where c.table_schema='public' and c.table_name='room_promotions'
        and c.column_name='room_id' and c.data_type='text' and c.is_nullable='YES')
  union all
  select 'name is NOT NULL text',
    exists (select 1 from information_schema.columns c
      where c.table_schema='public' and c.table_name='room_promotions'
        and c.column_name='name' and c.data_type='text' and c.is_nullable='NO')
  union all
  select 'discount_percent is NOT NULL integer',
    exists (select 1 from information_schema.columns c
      where c.table_schema='public' and c.table_name='room_promotions'
        and c.column_name='discount_percent' and c.data_type='integer' and c.is_nullable='NO')
  union all
  select 'validated CHECK enforces discount_percent between 1 and 100',
    exists (select 1 from pg_constraint c
      where c.conrelid=(select table_oid from promo) and c.contype='c' and c.convalidated
        and (position('discount_percentbetween1and100' in regexp_replace(lower(pg_get_constraintdef(c.oid)), '[[:space:]()]', '', 'g'))>0
          or position('discount_percent>=1anddiscount_percent<=100' in regexp_replace(lower(pg_get_constraintdef(c.oid)), '[[:space:]()]', '', 'g'))>0))
  union all
  select 'start_date is NOT NULL date',
    exists (select 1 from information_schema.columns c
      where c.table_schema='public' and c.table_name='room_promotions'
        and c.column_name='start_date' and c.data_type='date' and c.is_nullable='NO')
  union all
  select 'end_date is NOT NULL date',
    exists (select 1 from information_schema.columns c
      where c.table_schema='public' and c.table_name='room_promotions'
        and c.column_name='end_date' and c.data_type='date' and c.is_nullable='NO')
  union all
  select 'validated CHECK enforces end_date >= start_date',
    exists (select 1 from pg_constraint c
      where c.conrelid=(select table_oid from promo) and c.contype='c' and c.convalidated
        and position('end_date>=start_date' in regexp_replace(lower(pg_get_constraintdef(c.oid)), '[[:space:]()]', '', 'g'))>0)
  union all
  select 'active is NOT NULL boolean',
    exists (select 1 from information_schema.columns c
      where c.table_schema='public' and c.table_name='room_promotions'
        and c.column_name='active' and c.data_type='boolean' and c.is_nullable='NO')
  union all
  select 'created_at is NOT NULL timestamptz',
    exists (select 1 from information_schema.columns c
      where c.table_schema='public' and c.table_name='room_promotions'
        and c.column_name='created_at' and c.data_type='timestamp with time zone' and c.is_nullable='NO')
  union all
  select 'validated FK room_id -> public.rooms(id) ON DELETE CASCADE',
    exists (select 1 from pg_constraint c
      join pg_class rt on rt.oid=c.confrelid join pg_namespace rn on rn.oid=rt.relnamespace
      where c.conrelid=(select table_oid from promo) and c.contype='f' and c.convalidated
        and rn.nspname='public' and rt.relname='rooms' and c.confdeltype='c'
        and cardinality(c.conkey)=1 and cardinality(c.confkey)=1
        and c.conkey[1]=(select a.attnum from pg_attribute a where a.attrelid=c.conrelid and a.attname='room_id' and not a.attisdropped)
        and c.confkey[1]=(select a.attnum from pg_attribute a where a.attrelid=c.confrelid and a.attname='id' and not a.attisdropped))
  union all
  select 'rooms.id text, price_xof integer NOT NULL, active boolean NOT NULL, capacity integer',
    (select count(*)=4 from information_schema.columns c
      where c.table_schema='public' and c.table_name='rooms'
        and ((c.column_name='id' and c.data_type='text')
          or (c.column_name='price_xof' and c.data_type='integer' and c.is_nullable='NO')
          or (c.column_name='active' and c.data_type='boolean' and c.is_nullable='NO')
          or (c.column_name='capacity' and c.data_type='integer')))
  union all
  select 'reservations.total_xof is integer NOT NULL',
    exists (select 1 from information_schema.columns c
      where c.table_schema='public' and c.table_name='reservations'
        and c.column_name='total_xof' and c.data_type='integer' and c.is_nullable='NO')
)
select requirement, coalesce(passes,false) as passes,
       case when coalesce(passes,false) then 'OK' else 'BLOCKER: inspect live schema; do not run promotion migration' end as result
from checks
order by requirement;

-- 6. Required nonnegative room-price constraint, used by the booking migration.
select exists (
  select 1 from pg_constraint c
  where c.conrelid=to_regclass('public.rooms') and c.contype='c' and c.convalidated
    and position('price_xof>=0' in regexp_replace(lower(pg_get_constraintdef(c.oid)), '[[:space:]()]', '', 'g'))>0
) as rooms_has_validated_price_xof_nonnegative_check;

-- 7. Reservation triggers and their functions. This lets the reviewer compare
-- the deployed booking path and confirm no trigger alteration is proposed.
select t.tgname as trigger_name, t.tgenabled as enabled_state,
       pg_get_triggerdef(t.oid,true) as trigger_definition,
       n.nspname||'.'||p.proname as trigger_function,
       pg_get_function_identity_arguments(p.oid) as function_arguments,
       p.prosecdef as security_definer, p.proconfig as function_settings,
       pg_get_functiondef(p.oid) as complete_function_definition
from pg_trigger t
join pg_class r on r.oid=t.tgrelid
join pg_namespace rn on rn.oid=r.relnamespace
join pg_proc p on p.oid=t.tgfoid
join pg_namespace n on n.oid=p.pronamespace
where not t.tgisinternal and rn.nspname='public' and r.relname='reservations'
order by t.tgname;

-- 8. Reservation constraints, specifically exclusion/overlap protections.
select c.conname, c.contype, c.convalidated, c.condeferrable,
       pg_get_constraintdef(c.oid,true) as exact_definition
from pg_constraint c
join pg_class t on t.oid=c.conrelid
join pg_namespace n on n.oid=t.relnamespace
where n.nspname='public' and t.relname='reservations'
  and (c.contype='x' or c.conname='reservations_room_id_daterange_excl'
       or pg_get_constraintdef(c.oid,true) ilike '%daterange%')
order by c.conname;

-- Explicit migration guard: an enabled UPDATE trigger on reservations blocks
-- admin-dashboard-only.sql because of the risk of rewriting saved totals.
select exists (
  select 1 from pg_trigger t
  join pg_class r on r.oid=t.tgrelid
  join pg_namespace n on n.oid=r.relnamespace
  where n.nspname='public' and r.relname='reservations'
    and not t.tgisinternal and t.tgenabled<>'D' and (t.tgtype & 16)=16
) as enabled_reservations_update_trigger_blocks_admin_migration;

-- 9. Exact deployed booking function contract. The hash uses the same body
-- normalization and expected digest as the guard in promotion-booking-migration.sql.
with expected as (
  select to_regprocedure('public.create_confirmed_reservation(text,date,date,integer,integer,text,text,text,text,text,text,text)') as function_oid
)
select p.oid is not null as function_found,
       pg_get_function_identity_arguments(p.oid) as identity_arguments,
       p.proargnames as argument_names, p.proargmodes as argument_modes,
       p.pronargdefaults as default_argument_count,
       pg_get_function_result(p.oid) as result_type,
       l.lanname as language, p.prokind as kind, p.proretset as returns_set,
       p.proisstrict as strict, p.provolatile as volatility,
       p.proparallel as parallel_safety, p.proleakproof as leakproof,
       p.prosecdef as security_definer, p.proconfig as function_settings,
       md5(replace(btrim(p.prosrc, E' \t\n\r'), E'\r\n', E'\n')) as normalized_body_md5,
       coalesce((md5(replace(btrim(p.prosrc, E' \t\n\r'), E'\r\n', E'\n')) = 'aaec8e7dec3a174bca26d2fd503855ff'
        and p.proargnames is not distinct from array[
          'p_room_id','p_check_in','p_check_out','p_adults','p_children',
          'p_first_name','p_last_name','p_email','p_phone','p_country','p_arrival_time','p_notes'
        ]::text[]
        and p.proargmodes is null and p.pronargdefaults=0
        and p.prorettype='jsonb'::regtype and l.lanname='plpgsql'
        and p.prokind='f' and not p.proretset and not p.proisstrict
        and p.provolatile='v' and p.proparallel='u' and not p.proleakproof
        and p.prosecdef
        and coalesce(p.proconfig @> array['search_path=pg_catalog, public']::text[],false)
       ), false) as matches_promotion_migration_guard,
       pg_get_functiondef(p.oid) as deployed_definition
from expected e
left join pg_proc p on p.oid=e.function_oid
left join pg_language l on l.oid=p.prolang;

-- 10. RPC inventory: expected admin, booking, availability, testimonial, and
-- promotion functions. This displays exact deployed definitions; absent
-- functions are listed explicitly. Definitions are inspected, never invoked.
with expected(signature, function_oid) as (
  values
    ('public.is_mgh_booking_admin()', to_regprocedure('public.is_mgh_booking_admin()')),
    ('public.create_confirmed_reservation(text,date,date,integer,integer,text,text,text,text,text,text,text)', to_regprocedure('public.create_confirmed_reservation(text,date,date,integer,integer,text,text,text,text,text,text,text)')),
    ('public.get_room_availability(text,date,date)', to_regprocedure('public.get_room_availability(text,date,date)')),
    ('public.get_occupied_room_periods()', to_regprocedure('public.get_occupied_room_periods()')),
    ('public.admin_cancel_reservation(text)', to_regprocedure('public.admin_cancel_reservation(text)')),
    ('public.admin_set_room_price(text,integer)', to_regprocedure('public.admin_set_room_price(text,integer)')),
    ('public.admin_save_promotion(bigint,text,text,integer,date,date,boolean)', to_regprocedure('public.admin_save_promotion(bigint,text,text,integer,date,date,boolean)')),
    ('public.admin_delete_promotion(bigint)', to_regprocedure('public.admin_delete_promotion(bigint)')),
    ('public.admin_reservation_statistics()', to_regprocedure('public.admin_reservation_statistics()')),
    ('public.submit_public_testimonial(text,integer,text)', to_regprocedure('public.submit_public_testimonial(text,integer,text)')),
    ('public.get_applicable_promotion(text,date,date)', to_regprocedure('public.get_applicable_promotion(text,date,date)'))
)
select e.signature, p.oid is not null as present,
       pg_get_function_result(p.oid) as result_type,
       p.prosecdef as security_definer, p.proconfig as function_settings,
       pg_get_functiondef(p.oid) as exact_definition
from expected e left join pg_proc p on p.oid=e.function_oid
order by e.signature;

-- 11. Separate direct PUBLIC ACL grants from each API role's effective rights.
-- direct_public_execute reads the function ACL (including PostgreSQL's default
-- ACL when proacl is NULL); effective_execute includes inherited privileges.
select n.nspname||'.'||p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as identity_arguments,
       coalesce(p.proacl,acldefault('f',p.proowner)) as function_acl,
       exists (
         select 1
         from aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) acl
         where acl.grantee=0 and acl.privilege_type='EXECUTE'
       ) as direct_public_execute,
       r.rolname as api_role,
       has_function_privilege(r.oid,p.oid,'EXECUTE') as effective_execute
from pg_proc p
join pg_namespace n on n.oid=p.pronamespace
cross join pg_roles r
where n.nspname='public'
  and r.rolname in ('anon','authenticated','service_role')
  and p.proname in ('create_confirmed_reservation','get_room_availability',
    'get_occupied_room_periods','is_mgh_booking_admin','admin_cancel_reservation',
    'admin_set_room_price','admin_save_promotion','admin_delete_promotion',
    'admin_reservation_statistics','submit_public_testimonial','get_applicable_promotion')
order by function_name, identity_arguments, api_role;

-- 12. RLS enabled/forced status, including relations with no policies yet.
select n.nspname as schema_name, c.relname as table_name,
       c.relrowsecurity as rls_enabled, c.relforcerowsecurity as rls_forced
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind in ('r','p','v','m')
  and c.relname in ('rooms','reservations','testimonials','settings',
    'mgh_booking_admins','room_promotions','promotions')
order by c.relname;

-- 13. Complete RLS policy inventory and expressions.
select schemaname, tablename, policyname, permissive, roles, cmd,
       qual as using_expression, with_check as check_expression
from pg_policies
where schemaname='public'
  and tablename in ('rooms','reservations','testimonials','settings',
    'mgh_booking_admins','room_promotions','promotions')
order by tablename, policyname;

-- 14. Table grants and effective privileges for API roles.
select grantee, table_name, privilege_type, is_grantable
from information_schema.role_table_grants
where table_schema='public' and grantee in ('anon','authenticated','service_role')
  and table_name in ('rooms','reservations','testimonials','settings',
    'mgh_booking_admins','room_promotions','promotions')
order by table_name, grantee, privilege_type;

select r.rolname as role_name, x.table_name, c.oid is not null as table_present,
       case when c.oid is null then null else has_table_privilege(r.oid,c.oid,'SELECT') end as can_select,
       case when c.oid is null then null else has_table_privilege(r.oid,c.oid,'INSERT') end as can_insert,
       case when c.oid is null then null else has_table_privilege(r.oid,c.oid,'UPDATE') end as can_update,
       case when c.oid is null then null else has_table_privilege(r.oid,c.oid,'DELETE') end as can_delete
from pg_roles r
cross join (values ('rooms'),('reservations'),('testimonials'),('settings'),
  ('mgh_booking_admins'),('room_promotions'),('promotions')) x(table_name)
left join pg_class c on c.oid=to_regclass(format('public.%I',x.table_name))
where r.rolname in ('anon','authenticated','service_role')
order by x.table_name,r.rolname;

-- 15. Column grants on sensitive/application tables.
select grantee, table_name, column_name, privilege_type, is_grantable
from information_schema.column_privileges
where table_schema='public' and grantee in ('anon','authenticated','service_role')
  and table_name in ('rooms','reservations','testimonials','settings',
    'mgh_booking_admins','room_promotions','promotions')
order by table_name, grantee, column_name, privilege_type;

-- 16. Status constraints, including an explicit row when none exists.
with targets(table_name) as (
  values ('reservations'),('testimonials')
)
select targets.table_name,
       c.conname as constraint_name,
       c.convalidated as is_validated,
       pg_get_constraintdef(c.oid,true) as exact_definition,
       c.oid is not null as status_check_exists,
       case
         when c.oid is null then 'NO STATUS CHECK CONSTRAINT FOUND'
         when targets.table_name='reservations'
           and pg_get_constraintdef(c.oid,true) ilike '%cancelled%'
           then 'COMPATIBLE: cancelled is allowed by this check'
         when targets.table_name='reservations'
           then 'REVIEW: this check does not visibly allow cancelled'
         when pg_get_constraintdef(c.oid,true) ilike '%pending%'
          and pg_get_constraintdef(c.oid,true) ilike '%approved%'
          and pg_get_constraintdef(c.oid,true) ilike '%rejected%'
           then 'COMPATIBLE: pending, approved, rejected are present'
         else 'REVIEW: one or more testimonial statuses are absent'
       end as dashboard_status_compatibility
from targets
left join pg_namespace n on n.nspname='public'
left join pg_class t on t.relnamespace=n.oid and t.relname=targets.table_name
left join pg_constraint c on c.conrelid=t.oid and c.contype='c'
  and pg_get_constraintdef(c.oid,true) ilike '%status%'
order by targets.table_name,c.conname;

-- 17. Safe structural view of the owner allowlist table. This does not reveal
-- user IDs or execute the authorization function.
select c.oid is not null as allowlist_table_present,
       c.relrowsecurity as rls_enabled,
       c.relforcerowsecurity as rls_forced
from (values (1)) seed(dummy)
left join pg_class c on c.oid=to_regclass('public.mgh_booking_admins');

