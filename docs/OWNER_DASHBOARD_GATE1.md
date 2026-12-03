# Owner dashboard Gate 1 — pending approval

Design source: [`reference/owner-dashboard.html`](reference/owner-dashboard.html). Gate 1 covers the authenticated Home screen only. Gates 2–4 have not started.

## Current implementation

Home now has the reference sequence: greeting and date; green payment attention card; received and upcoming game cards; Today; Your field; and one Add a field row. The old trial, revenue chart, receipt review, More, and duplicate Add a field sections were removed. The payment card and nav badge use the pending receipt count; they disappear when it is zero. The two stat numbers animate over 900 ms, and the page enters over 450 ms. Colors, radii, desktop sidebar width, panel margin, and mobile breakpoint follow the reference CSS.

The authenticated account on 28 November had zero pending receipts, zero upcoming games, no games today, one published field, and IQD 10,000 received this month. The reference has seeded preview data: two pending payments, four upcoming games, three Today rows, and an opening-hours line. Data-dependent copy and row count therefore differ. Opening hours did not render for that field; the view may have returned no Saturday row or the read may have failed. Home displays the real price without invented hours.

## Visual evidence status

The nine PNGs from the preceding Home implementation are archived in [`screenshots/gate1/before-home-revision/`](screenshots/gate1/before-home-revision/). **They do not show the current code and must not be used to approve Gate 1.** Safari displayed the revised authenticated Home at 768 × 1024 in English light. Its layout is closer, but fresh PNG files for the nine requested locale, theme, and viewport combinations have not been saved. The computer-use screenshot shortcut did not create a discoverable file; attempts to drag a screenshot selection returned `noWindowsAvailable`. The owner session itself worked in Safari. Gate 1 screenshot review remains blocked by capture, not authentication.

The visible 768 × 1024 revised Home still differs from the reference in these ways: no payment button or badge because the live count is zero; an empty Today message instead of seeded bookings and a free hour; one Add a field row as explicitly requested; the field row omits opening hours. The revised date reads “Saturday, 28 November” and the no-pending hero copy now matches the reference. The top header, card order, colors, and single-column stat layout visually follow the reference. Motion was checked against the source timings, not verified through a saved sequence of frames.

No pixel-by-pixel comparison can be asserted for the nine revised views until new PNGs are captured. The 390, 1440, Arabic, and Turkish views were visually inspected only before this revision. The earlier Arabic desktop view placed navigation on the right, but that has not been recaptured after the revision. A positive pending-payment count badge also remains unverified with this zero-pending account. Exact `scrollWidth` at 360px remains unmeasured. Other legacy pages still exist and will be replaced in later gates; Gate 1 does not establish a clean six-screen release.

## Checks

- `pnpm --filter @saha/owner-web exec tsc --noEmit` passed after the Home changes.
- ESLint on the changed Home modules passed.
- `pnpm --filter @saha/owner-web build` passed after the main Home revision. Its only warning concerns dynamic filesystem tracing in the existing media scanner route.
- The old `coming-soon` route redirects, but a live click-through of every route has not been completed.

## Gate 2 source, for planning only

The deployed development database has `public.browse_venue_slots(p_venue uuid, p_day date)`, returning hourly `slot_start` and `available`. Its source is `supabase/migrations/20261126135224_202611200002_booking_management.sql`. It accounts for opening hours, blocks, booking claims, publication and subscription eligibility, lead time, and booking horizon. Gate 2 implementation has not started.
