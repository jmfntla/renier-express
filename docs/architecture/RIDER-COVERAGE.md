# Rider coverage areas

Admins choose which areas each rider serves. The system checks that every area
members can book has at least one rider, and refuses changes that would break
that.

## What counts

- **Valid areas** are the bookable list from `GET /settings` (`coverage_areas`
  in `system_config`, falling back to `DEFAULT_COVERAGE_AREAS`).
- **A rider covers an area** when their profile is approved and not suspended.
  Being online does not matter: riders come and go through the day.
- An area whose riders are all offline is reported as `no_rider_online`, a
  warning, and is not a gap.

## The checks

| Action | Result when an area would lose its last active rider |
| --- | --- |
| Change a rider's areas (`PATCH /admin/riders/:id`, `.../coverage-zone`) | Refused with 409. The area has to go to another rider first. |
| Suspend a rider (`POST /admin/riders/:id/suspend`) | Refused with 409 until `acknowledgeCoverageGap: true` is sent. A suspension can be urgent, so the admin can go ahead after seeing the warning. |
| Suspend or reject through `/admin/members/:id/...` | Refused with 400 for any rider, so this route cannot skip the checks. |

Only **new** gaps are refused. A gap that already exists never blocks a save,
otherwise an admin could not fix gaps one rider at a time.

All of these hold the `rider-coverage` advisory lock from before the check until
the write commits. Without it two admins could each remove "the other" rider
from an area and both pass. `rider-admin.pg-spec.ts` covers this, and those tests
fail if the lock is removed.

`GET /admin/coverage` returns the report behind the Coverage check screen and the
card on the Riders tab.

## Stored entries from before the fixed list

`rider_profiles.coverage_zone` used to be free text, so rows hold town names.
`matchCoverageArea` resolves them on read through `AREA_ALIASES`, so no data
migration is needed. It compares whole entries and never substrings: "Metro
Manila South" contains "manila", and crediting that to Central Metro would report
coverage that does not exist.

Entries that match nothing (South Metro, Paranaque, Muntinlupa, Las Pinas, North
Luzon) do not count as coverage and appear under "Riders to review". New writes
store bookable area names only. A town name sent by an older app version is
stored as its area, and anything unrecognised is refused.

## Limits

- Coverage is a preference in batch generation, not a cap. A batch can still go
  to a rider outside the area when no better rider is available.
- Members can still book in an uncovered area. Nothing here blocks a booking.
- Adding a bookable area to `coverage_areas` needs a matching keyword in
  `rider-area-matching.ts`. Otherwise batch matching reads a rider's new area as
  `central_metro`.
