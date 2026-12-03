# SAHA visual design implementation

This refactor changes presentation only. Routes, business rules, data models, permissions, and Supabase code remain outside its scope.

## Token source

`packages/theme/tokens.json` generates the web CSS variables and Tailwind v4 aliases in `packages/theme/theme.css`, and Flutter palette and metric constants in `apps/customer/lib/theme/palette.dart`.

| Token group           | Light                                 | Dark                                      |
| --------------------- | ------------------------------------- | ----------------------------------------- |
| Canvas / cards        | Gallery White `#fff` / white          | `#000` / `#1d1d1f`                        |
| Muted surface         | Studio Mist `#f5f5f7`                 | `#1d1d1f`                                 |
| Main / secondary text | Ink `#1d1d1f` / Slate `#707070`       | `#f5f5f7` / `#a1a1a6`                     |
| Hairline              | `#d6d6d6`                             | `#3a3a3c`                                 |
| Link / primary action | `#0a7a35` / `#0c8a3f` with white text | `#2fd16a` / `#2fd16a` with `#04210f` text |
| Pending / error       | Launch Orange `#b64400` / `#b42318`   | Launch Orange `#b64400` / `#ff6961`       |

Shared metrics include 28px cards, pill controls, 44px minimum touch targets, spacing, and the approved type scale. Web uses Inter with Noto Sans Arabic fallback; Arabic tracking is zero. Flutter uses shared light/dark `ThemeData` and `SahaDesignTokens`. System appearance and user override remain supported.

## Shared components and screen work

- Web component layer in `packages/ui/src/apple-saha.css` covers links, buttons, fields, cards, navigation, tabs, status text, feedback, empty states, dialogs, and dense tables. Both dashboard apps import this layer.
- Owner overview and application/booking forms use the shared neutral surfaces and dimensions. Hover motion was removed from dashboard cards. Responsive form and overview layouts remain in their screen stylesheets.
- Admin navigation, application records, filters, and tables use the same tokens while retaining dense data layouts.
- Flutter cards, controls, navigation, field details, and available time slots use the shared theme. The bottom navigation has no shadow. Available slots are outlined rather than filled.
- Status labels are plain text: confirmed uses Ink, pending uses Launch Orange, errors use red, and informational text uses Slate. Green is reserved for primary actions, focus, and active navigation.
- Calendar booking visualization is not present in the current owner app, so no new calendar screen or route was added in this visual-only change.

## Decisions and limits

- `/docs/design.md` is absent in this checkout. The supplied `Project Initialization & Development Instructions/DESIGN.md` and the [Refero Apple style](https://styles.refero.design/style/a73148b9-449b-42cd-9f38-86ef694f500e) were used.
- The requested `saha-owner-home.html` reference is absent; the existing owner overview is the basis for that screen.
- The specified light primary `#0c8a3f` with white text has approximately 4.45:1 contrast, just below the stated 4.5:1 target. The specified pending orange `#b64400` also falls below 4.5:1 on dark surfaces. The exact requested colors are retained; those combinations need a design decision to satisfy WCAG AA for normal text.
- Customer Bookings light/dark captures were refreshed on the iPhone 17 Pro simulator. They show the real phone-sign-in-unavailable state. No authenticated owner or admin session was available, and no synthetic data was added; Owner Home, Bookings, and protected Admin dashboard captures remain outstanding.
- Inter and Noto Sans Arabic are declared as platform font fallbacks; bundled font assets are not included.
