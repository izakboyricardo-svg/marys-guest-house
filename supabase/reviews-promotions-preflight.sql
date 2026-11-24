-- Mary's Guest House: read-only preflight for promotions and room reviews.
-- Run in Supabase SQL Editor on the intended project. This script inspects
-- PostgreSQL catalogs only; it does not invoke application RPCs or modify data,
-- schema, functions, privileges, policies, triggers, or constraints.
-- A returned absence is information, not proof that an object should be added.

-- 0. Identify the database and SQL Editor role used for this inspection.
select current_database() as database_name,
       current_user as sql_editor_role,
       current_setting('server_version') as postgres_version,
       current_setting('search_path') as session_search_path;

-- 1. Relevant existing relations, plus candidate review-related relations.
-- Names are discovered rather than assumed; relation kind and RLS state are shown.
select n.nspname as schema_name,
       c.relname as relation_name,
       c.relkind as relation_kind,
       c.relrowsecurity as rls_enabled,
       c.relforcerowsecurity as rls_forced,
       c.relpersistence as persistence
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind in ('r','p','v','m','f')
  and (c.relname in ('rooms','reservations','testimonials','room_promotions')
       or c.relname ilike '%review%'
       or c.relname ilike '%testimonial%'
       or c.relname ilike '%promotion%')
order by c.relname;

-- 2. All actual columns and types on discovered relevant relations.
select c.table_schema,
       c.table_name,
       c.ordinal_position,
       c.column_name,
       c.data_type,
       c.udt_schema,
       c.udt_name,
       c.is_nullable,
       c.column_default,
       c.is_identity,
       c.identity_generation
from information_schema.columns c
where c.table_schema = 'public'
  and (c.table_name in ('rooms','reservations','testimonials','room_promotions')
       or c.table_name ilike '%review%'
       or c.table_name ilike '%testimonial%'
       or c.table_name ilike '%promotion%')
order by c.table_name, c.ordinal_position;

-- 3. Constraints and exact definitions on relevant/candidate relations.
-- Includes PK, FK, CHECK, UNIQUE, and exclusion constraints with validation state.
select n.nspname as schema_name,
       t.relname as relation_name,
       con.conname as constraint_name,
       con.contype as constraint_type,
       con.convalidated as is_validated,
       con.condeferrable as is_deferrable,
       con.condeferred as initially_deferred,
       pg_get_constraintdef(con.oid, true) as exact_definition
from pg_constraint con
join pg_class t on t.oid = con.conrelid
join pg_namespace n on n.oid = t.relnamespace
where n.nspname = 'public'
  and (t.relname in ('rooms','reservations','testimonials','room_promotions')
       or t.relname ilike '%review%'
       or t.relname ilike '%testimonial%'
       or t.relname ilike '%promotion%')
order by t.relname, con.contype, con.conname;

-- 4. Foreign keys touching rooms, reservations, testimonials, room_promotions,
-- or any discovered review/testimonial relation. This reveals actual links
-- without presuming a room_id, reservation_id, or other column exists.
select src_ns.nspname as source_schema,
       src.relname as source_relation,
       con.conname as foreign_key_name,
       dst_ns.nspname as target_schema,
       dst.relname as target_relation,
       con.convalidated as is_validated,
       con.confdeltype as delete_action_code,
       pg_get_constraintdef(con.oid, true) as exact_definition
from pg_constraint con
join pg_class src on src.oid = con.conrelid
join pg_namespace src_ns on src_ns.oid = src.relnamespace
join pg_class dst on dst.oid = con.confrelid
join pg_namespace dst_ns on dst_ns.oid = dst.relnamespace
where con.contype = 'f'
  and src_ns.nspname = 'public'
  and dst_ns.nspname = 'public'
  and (src.relname in ('rooms','reservations','testimonials','room_promotions')
       or dst.relname in ('rooms','reservations','testimonials','room_promotions')
       or src.relname ilike '%review%'
       or src.relname ilike '%testimonial%'
       or dst.relname ilike '%review%'
       or dst.relname ilike '%testimonial%')
order by source_relation, foreign_key_name;

-- 5. Complete trigger inventory on relevant/candidate relations. Definitions
-- are read from catalogs only; trigger functions are not executed.
select n.nspname as schema_name,
       rel.relname as relation_name,
       trg.tgname as trigger_name,
       trg.tgenabled as enabled_state,
       pg_get_triggerdef(trg.oid, true) as trigger_definition,
       fn_ns.nspname as trigger_function_schema,
       fn.proname as trigger_function_name,
       pg_get_function_identity_arguments(fn.oid) as trigger_function_arguments
from pg_trigger trg
join pg_class rel on rel.oid = trg.tgrelid
join pg_namespace n on n.oid = rel.relnamespace
join pg_proc fn on fn.oid = trg.tgfoid
join pg_namespace fn_ns on fn_ns.oid = fn.pronamespace
where not trg.tgisinternal
  and n.nspname = 'public'
  and (rel.relname in ('rooms','reservations','testimonials','room_promotions')
       or rel.relname ilike '%review%'
       or rel.relname ilike '%testimonial%'
       or rel.relname ilike '%promotion%')
order by rel.relname, trg.tgname;

-- 6. Candidate RPC/function inventory based on actual names. Exact deployed
-- definitions, signatures, security mode, and function settings are displayed.
-- The SELECT does not call any listed function.
select n.nspname as function_schema,
       p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as identity_arguments,
       pg_get_function_result(p.oid) as result_type,
       l.lanname as language,
       p.prokind as function_kind,
       p.prosecdef as security_definer,
       p.provolatile as volatility,
       p.proconfig as function_settings,
       pg_get_functiondef(p.oid) as exact_definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
join pg_language l on l.oid = p.prolang
where n.nspname = 'public'
  and (p.proname ilike '%promotion%'
       or p.proname ilike '%review%'
       or p.proname ilike '%testimonial%'
       or p.proname in ('create_confirmed_reservation',
                        'get_room_availability',
                        'get_occupied_room_periods'))
order by p.proname, identity_arguments;

-- 7. Check for expected frontend RPC names without invoking them. Missing
-- signatures appear as rows with present=false. This list reflects local code;
-- verify it against the definitions and actual frontend calls above.
with expected(signature, function_oid) as (
  values
    ('public.get_applicable_promotion(text,date,date)',
     to_regprocedure('public.get_applicable_promotion(text,date,date)')),
    ('public.submit_public_testimonial(text,integer,text)',
     to_regprocedure('public.submit_public_testimonial(text,integer,text)')),
    ('public.create_confirmed_reservation(text,date,date,integer,integer,text,text,text,text,text,text,text)',
     to_regprocedure('public.create_confirmed_reservation(text,date,date,integer,integer,text,text,text,text,text,text,text)'))
)
select e.signature,
       p.oid is not null as present,
       pg_get_function_result(p.oid) as result_type,
       p.prosecdef as security_definer,
       p.proconfig as function_settings,
       case when p.oid is null then null else pg_get_functiondef(p.oid) end as exact_definition
from expected e
left join pg_proc p on p.oid = e.function_oid
order by e.signature;

-- 8. RLS state for the relevant and candidate relations, including relations
-- with RLS disabled or no policies.
select n.nspname as schema_name,
       c.relname as relation_name,
       c.relkind as relation_kind,
       c.relrowsecurity as rls_enabled,
       c.relforcerowsecurity as rls_forced
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind in ('r','p','v','m')
  and (c.relname in ('rooms','reservations','testimonials','room_promotions')
       or c.relname ilike '%review%'
       or c.relname ilike '%testimonial%'
       or c.relname ilike '%promotion%')
order by c.relname;

-- 9. RLS policies and their exact USING/WITH CHECK expressions for those
-- relations. No policy is changed or evaluated against application rows.
select schemaname,
       tablename,
       policyname,
       permissive,
       roles,
       cmd,
       qual as using_expression,
       with_check as check_expression
from pg_policies
where schemaname = 'public'
  and (tablename in ('rooms','reservations','testimonials','room_promotions')
       or tablename ilike '%review%'
       or tablename ilike '%testimonial%'
       or tablename ilike '%promotion%')
order by tablename, policyname;

-- 10. Direct table grants from ACL/catalog views and effective privileges for
-- Supabase API roles. Direct grants and effective access are separate outputs.
select n.nspname as schema_name,
       c.relname as relation_name,
       case when acl.grantee = 0 then 'PUBLIC' else grantee.rolname end as direct_grantee,
       acl.privilege_type,
       acl.is_grantable as is_grantable
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
cross join lateral aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) acl
left join pg_roles grantee on grantee.oid = acl.grantee
where n.nspname = 'public'
  and c.relkind in ('r','p','v','m')
  and (c.relname in ('rooms','reservations','testimonials','room_promotions')
       or c.relname ilike '%review%'
       or c.relname ilike '%testimonial%'
       or c.relname ilike '%promotion%')
order by c.relname, direct_grantee, acl.privilege_type;

select grantee,
       table_name,
       privilege_type,
       is_grantable
from information_schema.role_table_grants
where table_schema = 'public'
  and grantee in ('PUBLIC','anon','authenticated','service_role')
  and (table_name in ('rooms','reservations','testimonials','room_promotions')
       or table_name ilike '%review%'
       or table_name ilike '%testimonial%'
       or table_name ilike '%promotion%')
order by table_name, grantee, privilege_type;

select r.rolname as role_name,
       c.relname as relation_name,
       has_table_privilege(r.oid, c.oid, 'SELECT') as effective_select,
       has_table_privilege(r.oid, c.oid, 'INSERT') as effective_insert,
       has_table_privilege(r.oid, c.oid, 'UPDATE') as effective_update,
       has_table_privilege(r.oid, c.oid, 'DELETE') as effective_delete
from pg_roles r
cross join pg_class c
join pg_namespace n on n.oid = c.relnamespace
where r.rolname in ('anon','authenticated','service_role')
  and n.nspname = 'public'
  and c.relkind in ('r','p','v','m')
  and (c.relname in ('rooms','reservations','testimonials','room_promotions')
       or c.relname ilike '%review%'
       or c.relname ilike '%testimonial%'
       or c.relname ilike '%promotion%')
order by c.relname, r.rolname;

-- 11. Direct PUBLIC EXECUTE ACL and effective EXECUTE rights for the Supabase
-- API roles on discovered promotion/review/testimonial/booking functions.
select n.nspname || '.' || p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as identity_arguments,
       coalesce(p.proacl, acldefault('f', p.proowner)) as function_acl,
       exists (
         select 1
         from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) acl
         where acl.grantee = 0 and acl.privilege_type = 'EXECUTE'
       ) as direct_public_execute,
       r.rolname as api_role,
       has_function_privilege(r.oid, p.oid, 'EXECUTE') as effective_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
cross join pg_roles r
where n.nspname = 'public'
  and r.rolname in ('anon','authenticated','service_role')
  and (p.proname ilike '%promotion%'
       or p.proname ilike '%review%'
       or p.proname ilike '%testimonial%'
       or p.proname in ('create_confirmed_reservation',
                        'get_room_availability',
                        'get_occupied_room_periods'))
order by function_name, identity_arguments, api_role;

-- 12. Status/rating/date/discount CHECK constraints. Every relevant existing
-- table gets a row, including an explicit NO MATCH when no such CHECK exists.
with targets as (
  select n.nspname as schema_name, rel.relname as relation_name, rel.oid as relation_oid
  from pg_class rel
  join pg_namespace n on n.oid = rel.relnamespace
  where n.nspname = 'public'
    and (rel.relname in ('reservations','testimonials','room_promotions')
         or rel.relname ilike '%review%'
         or rel.relname ilike '%testimonial%'
         or rel.relname ilike '%promotion%')
), relevant_checks as (
  select t.schema_name,
         t.relation_name,
         con.conname as constraint_name,
         con.convalidated as is_validated,
         pg_get_constraintdef(con.oid, true) as exact_definition
  from targets t
  join pg_constraint con on con.conrelid = t.relation_oid and con.contype = 'c'
  where pg_get_constraintdef(con.oid, true) ilike '%status%'
     or pg_get_constraintdef(con.oid, true) ilike '%rating%'
     or pg_get_constraintdef(con.oid, true) ilike '%start_date%'
     or pg_get_constraintdef(con.oid, true) ilike '%end_date%'
     or pg_get_constraintdef(con.oid, true) ilike '%discount_percent%'
)
select t.schema_name,
       t.relation_name,
       rc.constraint_name,
       rc.is_validated,
       rc.exact_definition,
       case when rc.constraint_name is null then 'NO MATCHING CHECK CONSTRAINT FOUND'
            else 'CHECK CONSTRAINT FOUND; REVIEW DEFINITION' end as check_result
from targets t
left join relevant_checks rc
  on rc.schema_name = t.schema_name and rc.relation_name = t.relation_name
order by t.relation_name, rc.constraint_name;

-- 13. Structural relation map: actual FK endpoints and whether their columns
-- are nullable. This makes room/reservation/review associations easy to inspect.
select src.relname as source_relation,
       src_att.attname as source_column,
       src_att.attnotnull as source_not_null,
       dst.relname as target_relation,
       dst_att.attname as target_column,
       con.conname as foreign_key_name,
       con.convalidated as is_validated,
       pg_get_constraintdef(con.oid, true) as exact_definition
from pg_constraint con
join pg_class src on src.oid = con.conrelid
join pg_namespace src_ns on src_ns.oid = src.relnamespace
join pg_class dst on dst.oid = con.confrelid
join pg_namespace dst_ns on dst_ns.oid = dst.relnamespace
join unnest(con.conkey) with ordinality src_key(attnum, ord) on true
join unnest(con.confkey) with ordinality dst_key(attnum, ord) on dst_key.ord = src_key.ord
join pg_attribute src_att on src_att.attrelid = src.oid and src_att.attnum = src_key.attnum
join pg_attribute dst_att on dst_att.attrelid = dst.oid and dst_att.attnum = dst_key.attnum
where con.contype = 'f'
  and src_ns.nspname = 'public'
  and dst_ns.nspname = 'public'
  and (src.relname in ('rooms','reservations','testimonials','room_promotions')
       or dst.relname in ('rooms','reservations','testimonials','room_promotions')
       or src.relname ilike '%review%'
       or src.relname ilike '%testimonial%'
       or dst.relname ilike '%review%'
       or dst.relname ilike '%testimonial%')
order by source_relation, foreign_key_name, src_key.ord;
