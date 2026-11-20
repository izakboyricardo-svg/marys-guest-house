# Supabase booking setup

The booking flow uses the existing `rooms`, `reservations`, `settings`, and
`testimonials` tables. The initial database setup is documented in
[`../supabase/automatic-booking.sql`](../supabase/automatic-booking.sql); do not
re-run it to enable the administrative dashboard. Review and apply the separate
[`../supabase/admin-dashboard-and-testimonials.sql`](../supabase/admin-dashboard-and-testimonials.sql)
only after checking its preconditions against the live schema. Neither flow
requires a service-role key in the website.

## What the migration changes

- Sets the maximum capacity of the existing rooms to two guests and makes the
  capacity required for future room records.
- The initial setup's `set_reservation_defaults()` validates and prices new
  reservations from `rooms.price_xof`; the admin dashboard migration changes
  new reservations to `pending` while preserving those checks.
- Adds `get_room_availability()` for a public, date-based availability result
  without exposing guest information.
- Adds `get_occupied_room_periods()` in the separate
  [`../supabase/occupied-room-periods.sql`](../supabase/occupied-room-periods.sql)
  script. It returns only room IDs and future/ongoing check-in and check-out
  dates for pending and confirmed reservations; it does not grant table access.
- Adds `create_confirmed_reservation()` as the atomic booking operation. It
  locks the room, checks its active state, capacity and dates, calculates the
  server-side total, and inserts a confirmed reservation with a unique
  reference.
- Keeps the existing GiST exclusion constraint on pending and confirmed
  reservations. The room lock also serializes simultaneous booking attempts.
- Removes existing policies on the four application tables and installs
  least-privilege policies. Anonymous clients can only read active rooms,
  check availability, create reservations through the RPC, submit pending
  testimonials, and read approved testimonials. Only the configured owner can
  manage rooms, reservations, settings, and testimonials.
- Registers owner UUID
  `5a2a8c93-4305-48d6-a91f-1fac189bfbef` in the protected
  `mgh_booking_admins` table. The user must already exist in Supabase Auth.

## Administrative dashboard migration

- Creates pending reservations through `create_pending_reservation()` and
  revokes public execution of `create_confirmed_reservation()`.
- Adds an administrator-only status transition RPC. It rechecks the room and
  dates before confirming, and allows rejection or cancellation to release
  dates. The existing GiST exclusion constraint is not recreated.
- Keeps administrative reservation reads behind the existing RLS owner policy.
- Adds a public testimonial submission RPC that always stores `pending`, and
  grants anonymous reads only for approved testimonials and their public fields.
- Uses the existing `is_mgh_booking_admin()` authorization table. The migration
  does not add an administrator. Verify the owner's Auth UUID first; older
  project notes contain inconsistent UUIDs.
- Before execution, inspect any existing reservation status CHECK constraint.
  If it conflicts with `rejected`, resolve that exact constraint deliberately;
  do not drop policies or constraints generically.

## Booking and cancellation rules

- Check-out is exclusive: another stay can begin on the same date.
- Only pending and confirmed reservations block dates. Cancelled reservations
  no longer block a stay; the existing exclusion constraint remains intact.
- Dates before the database's current date, inactive rooms and groups over
  two guests are rejected by the database.
- The database room price is authoritative. The browser only displays an
  estimate; the total is recalculated from `price_xof` and the number of nights
  in PostgreSQL. With the dashboard migration, the public request is pending
  until an administrator confirms it.
- Payment is collected at the property. No payment credentials or service-role
  keys are used in the browser.
- With the dashboard migration, the owner cancels a pending or confirmed
  reservation through the authenticated dashboard. The public website has no
  cancellation operation.

## Verification after applying the migration

1. Confirm all 12 existing rooms have `capacity = 2`.
2. Confirm `reservations_room_id_daterange_excl` still exists.
3. Confirm an anonymous client cannot insert directly into `reservations` or
   read reservation rows, and an ordinary authenticated user cannot manage
   application tables.
4. Call `get_room_availability()` for free, overlapping, inactive and
   check-out-boundary date ranges.
5. Call `get_occupied_room_periods()` anonymously and confirm the response
  contains only room IDs and dates, with no cancelled or past reservations.
6. Submit overlapping public requests and verify both accepted database states
  remain protected. Confirm one pending request while testing a concurrent
  overlapping request; only a non-overlapping request may become confirmed.
  Retry after rejecting or cancelling the blocking reservation.
7. Confirm the returned price and total equal the room's XOF rate multiplied
   by the number of nights.
8. Test both language pages and mobile/desktop layouts.

The migration updates database permissions and functions only when it is
executed in Supabase. Until then, the website changes alone cannot make
automatic booking live.
