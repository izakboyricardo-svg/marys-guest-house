# Supabase deployment review

The website is configured for project `lewdluivyxdjggysdkzz`. No SQL was
executed and no database rows or schema were modified during this work. Local
browser smoke tests loaded pages whose normal scripts may issue anonymous,
read-only public requests for approved testimonials and occupied room periods;
no booking, testimonial, or administrative write was attempted. Do not run SQL
until an owner reviews `supabase/preflight-readonly.sql` against the live project.

## Proposed SQL

`supabase/final-implementation.sql` is the single proposed migration. It is
prepared for review, not verified against the live schema. It assumes the
existing `public.rooms`, `public.reservations`, and `public.testimonials`
tables and their columns used by the frontend. The preflight must confirm these
tables, types, triggers, policies, status checks, and any daterange exclusions
before execution.

The older `supabase/automatic-booking.sql`,
`supabase/admin-dashboard-and-testimonials.sql`, and
`supabase/occupied-room-periods.sql` are retained as audit history and marked
as legacy. Do not run them alongside the proposed migration: the first two
contain a pending/manual-booking workflow that conflicts with the required
automatically confirmed booking flow.

## Owner access

The proposed migration creates `mgh_booking_admins` and
`is_mgh_booking_admin()` but intentionally does not insert an administrator.
An authorized Supabase operator must first identify and verify the actual
owner's Auth UUID, then register that existing user in the protected
`mgh_booking_admins` table. No UUID is provided or inferred by this repository.
Until that server-side membership is configured, the dashboard must deny access.

## Frontend RPC contract

| RPC | Purpose | Authorization |
| --- | --- | --- |
| `get_room_availability(p_room_id text, p_check_in date, p_check_out date)` | Return availability, rate, capacity | `anon`, `authenticated` |
| `get_occupied_room_periods()` | Return room IDs and occupied dates only | `anon`, `authenticated` |
| `create_confirmed_reservation(p_room_id text, p_check_in date, p_check_out date, p_adults integer, p_children integer, p_first_name text, p_last_name text, p_email text, p_phone text, p_country text, p_arrival_time text, p_notes text)` | Atomically check and create a confirmed reservation, price it server-side | `anon`, `authenticated` |
| `submit_public_testimonial(p_author text, p_rating integer, p_message text)` | Save validated testimonial as `pending` | `anon`, `authenticated` |
| `is_mgh_booking_admin()` | Check current authenticated user's owner membership | `authenticated` |
| `admin_cancel_reservation(p_reference text)` | Cancel a confirmed reservation | `authenticated`, owner checked in function |
| `admin_set_room_price(p_room_id text, p_price_xof integer)` | Change a room's price without recalculating historical totals | `authenticated`, owner checked in function |
| `admin_save_promotion(p_id bigint, p_room_id text, p_name text, p_discount_percent integer, p_start_date date, p_end_date date, p_active boolean)` | Create or update a promotion | `authenticated`, owner checked in function |
| `admin_delete_promotion(p_id bigint)` | Delete a promotion | `authenticated`, owner checked in function |
| `admin_reservation_statistics()` | Return reservation, revenue, and occupancy statistics | `authenticated`, owner checked in function |

The browser also reads `rooms`, `reservations`, `testimonials`, and
`room_promotions`. The proposed migration grants only active room reads
publicly, owner-scoped reservation reads, approved-only public testimonial
reads, and owner-scoped testimonial and promotion management.

## Expected data and rules

- `rooms`: `id`, `name_fr`, `name_en`, `price_xof`, `capacity`, `active`.
- `reservations`: `reference`, `room_id`, `check_in`, `check_out`, `adults`,
  `children`, `first_name`, `last_name`, `email`, `phone`, `country`,
  `arrival_time`, `notes`, `total_xof`, `status`, `created_at`.
- `testimonials`: `id`, `author`, `rating`, `message`, `status`, `created_at`.
- Proposed `room_promotions`: `id`, nullable `room_id`, `name`,
  `discount_percent`, `start_date`, `end_date`, `active`, `created_at`.
- Reservation dates use `[check_in, check_out)`: check-out is exclusive.
  `pending` and `confirmed` reservations block overlaps.
- New reservations are confirmed immediately. Room locking and the overlap
  check run in one PostgreSQL RPC transaction; the database calculates and
  snapshots the total. Later room-price edits do not rewrite old totals.
- Promotions apply to new reservations using the stay's check-in date. A
  room-specific promotion wins over a global one, then the greatest discount
  wins within the same scope.

## Required live verification before release

1. Run only the read-only preflight and verify exact schema, status constraints,
   triggers, RLS policies, grants, existing overlaps, and exclusion constraints.
2. Verify the owner already exists in Supabase Auth and register only that
   verified UUID in the server-protected admin membership table.
3. Review the proposed migration against those results before applying it.
4. Verify anon cannot read reservation/customer data, create reservations except
   through the RPC, access inactive rooms, or read non-approved testimonials.
5. Verify non-owner authenticated users cannot access dashboard data or mutate
   rooms, reservations, testimonials, promotions, or admin membership.
6. Exercise overlapping concurrent reservation attempts, pending legacy stays,
   exclusive check-out dates, promotion calculations, cancellation, and
   historical total immutability in a controlled Supabase environment.

No Supabase RPC insertion, owner login, authorization, RLS policy, or concurrent
booking behavior was tested as part of local validation. Production readiness
remains blocked on live-schema review, owner membership, migration review, and
the above Supabase checks.
