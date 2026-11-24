-- Mary's Guest House: exact promotion quote for public room cards/details.
-- ADDITIVE MIGRATION, PREPARED ONLY. It creates one read-only quote RPC and
-- refuses to proceed unless the deployed booking and promotion lookup bodies
-- exactly match the prepared promotion-booking-migration.sql implementation.
-- It does not replace booking functions or edit reservations or promotion rows.

begin;

do $preflight$
declare
  v_booking pg_catalog.pg_proc%rowtype;
  v_lookup pg_catalog.pg_proc%rowtype;
begin
  if to_regclass('public.rooms') is null
     or to_regclass('public.room_promotions') is null then
    raise exception 'Promotion quote migration stopped: public.rooms and public.room_promotions must exist.';
  end if;

  if to_regprocedure('public.get_room_promotion_quote(text,date,date)') is not null then
    raise exception 'Promotion quote migration stopped: public.get_room_promotion_quote(text,date,date) already exists; inspect it instead of replacing it.';
  end if;

  select p.* into v_booking
    from pg_proc p
   where p.oid=to_regprocedure('public.create_confirmed_reservation(text,date,date,integer,integer,text,text,text,text,text,text,text)');
  if not found
     or md5(replace(btrim(v_booking.prosrc, E' \t\n\r'), E'\r\n', E'\n')) <> 'b7e70da26ca2526d88a4ea04e61cf1a7'
     or not v_booking.prosecdef
     or v_booking.prorettype <> 'jsonb'::regtype then
    raise exception 'Promotion quote migration stopped: deployed create_confirmed_reservation does not exactly match the prepared promotion-aware booking function. No quote RPC was created.';
  end if;

  select p.* into v_lookup
    from pg_proc p
   where p.oid=to_regprocedure('public.get_applicable_promotion(text,date,date)');
  if not found
     or md5(replace(btrim(v_lookup.prosrc, E' \t\n\r'), E'\r\n', E'\n')) <> 'e8d712b37118b7311e2b4302210e1c75'
     or not v_lookup.prosecdef
     or v_lookup.prorettype <> 'jsonb'::regtype then
    raise exception 'Promotion quote migration stopped: deployed get_applicable_promotion does not exactly match the prepared promotion lookup. No quote RPC was created.';
  end if;

  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='rooms'
      and column_name='price_xof' and data_type='integer' and is_nullable='NO'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='rooms'
      and column_name='active' and data_type='boolean' and is_nullable='NO'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='room_promotions'
      and column_name='discount_percent' and data_type='integer' and is_nullable='NO'
  ) then
    raise exception 'Promotion quote migration stopped: required room price, active flag, or promotion percentage columns are absent or incompatible.';
  end if;
end;
$preflight$;

create function public.get_room_promotion_quote(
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
  v_price integer;
  v_nights integer;
  v_normal_total bigint;
  v_discount_percent integer := 0;
  v_discount bigint := 0;
  v_total bigint;
  v_offer jsonb;
begin
  if p_room_id is null or p_check_in is null or p_check_out is null
     or p_check_in < current_date or p_check_out <= p_check_in then
    return null;
  end if;

  select r.price_xof into v_price
    from public.rooms r
   where r.id=p_room_id and r.active;
  if not found then
    return null;
  end if;

  v_nights := p_check_out - p_check_in;
  v_normal_total := v_price::bigint * v_nights::bigint;
  -- Booking rejects an out-of-range normal subtotal before applying any
  -- promotion. Never advertise a discounted total for a stay the booking RPC
  -- will reject, even when a large discount would bring the final total down.
  if v_normal_total < 0 or v_normal_total > 2147483647 then
    return null;
  end if;
  v_total := v_normal_total;
  v_offer := public.get_applicable_promotion(p_room_id, p_check_in, p_check_out);

  if v_offer is not null then
    if v_offer->>'room_id' is distinct from p_room_id then
      raise exception using errcode='22000', message='The promotion lookup returned a different room.';
    end if;
    v_discount_percent := (v_offer->>'discount_percent')::integer;
    if v_discount_percent < 1 or v_discount_percent > 100 then
      raise exception using errcode='22000', message='The promotion lookup returned an invalid percentage.';
    end if;
    v_discount := floor(
      (v_normal_total::numeric * v_discount_percent::numeric + 50::numeric) / 100::numeric
    )::bigint;
    v_total := v_normal_total - v_discount;
  end if;

  if v_total < 0 or v_total > 2147483647 then
    return null;
  end if;

  return jsonb_build_object(
    'room_id', p_room_id,
    'nights', v_nights,
    'normal_total_xof', v_normal_total,
    'promotion_percent', v_discount_percent,
    'discount_xof', v_discount,
    'total_xof', v_total,
    'promotion', v_offer
  );
end;
$function$;

revoke all on function public.get_room_promotion_quote(text,date,date) from public;
grant execute on function public.get_room_promotion_quote(text,date,date) to anon, authenticated;

commit;
