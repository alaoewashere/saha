# SAHA publishing development schema review

Status: 37 schema migrations have been applied to the development project. One one-time access-code recovery operation was excluded after its safety guard correctly rejected the fresh project. The ordered migration list below is an early setup snapshot; the migration ledger and `supabase/migrations/README.md` describe later booking, payment, and media-security changes.

## Target

- Supabase project: saha-publishing-dev
- Project reference: aqoqjretewnlmigaeqnf
- Current state: healthy; initial SAHA schema and market/city seed are installed
- Production project: not a target

The project began empty, so the publish migration cannot run by itself. The selected migrations install the SAHA foundation, admin/owner flows, venue media and subscriptions, then the publish RPC. They seed market/city configuration only; they do not copy venues, users, or other production data. Supabase MCP assigned hosted migration version IDs distinct from the source filename timestamps; use the hosted migration ledger as the record for this project.

## Ordered migration set

| Order | Migration file | SHA-256 | Purpose |
| ---: | --- | --- | --- |
| 1 | 202611210001_saha_initial_foundation.sql | 7b8ee1c75a1fad1137ce7405c1bbd44c9b88062ef9542553490b8182b84a6aab | Core schemas, roles, venues, applications, audit and RLS |
| 2 | 20261121011054_fix_super_admin_access_code_bootstrap_recent_password_claim.sql | cdd3ef9efd061a1d2e223d3061184e73402f6fa590aec9d2bd4a63ea875aabee | Fix first-admin access-code bootstrap checks |
| 3 | 20261121022214_20261121150000_venue_owner_management.sql | d6c467f5b597c45d4097d13874166f737e66e29383e895346d243d91f0137089 | Venue photos, facilities, hours, owner assignment and admin creation |
| 4 | 20261121130305_super_admin_short_access_codes.sql | 0abab561bb7c62a5ca5ecc50b835d3d00ce08e21981aaba267ac151f01020251 | Current Super Admin access-code authorization |
| 5 | 20261121205734_add_major_market_cities.sql | a0271a9746145a67cb05ca4aa5a5d2efb7c64ed379c6150d64b3fa9b7e0f4df7 | Initial supported city configuration |
| 7 | 20261122001916_owner_onboarding_profile_name.sql | e5d8ffebd654d461c11394ded1c4064a25ed8f6c62e19a414b73c86f02aa634a | Owner identity name and application contract |
| 8 | 20261122001925_owner_onboarding_draft_and_submission.sql | 72e865166c98bf50f1cc698287722e2a067960788384987dc50bbed4de445f8e | Owner drafts, application details and private onboarding media |
| 9 | 20261122060000_admin_city_availability.sql | da6777b7a76c692531cbe5b62823975f3d8f53fa0bb320cc148c73374c624c9d | Audited Super Admin city-availability controls |
| 10 | 202611240001_admin_venue_editor_media.sql | 09e8add9de324d4c5a1b2b3c2205ad7afb680be1a7bd13d97f7a01e905dda175 | Admin venue editor and private-media references |
| 11 | 202611240002_venue_archive_and_field_subscriptions.sql | cb70eb148f14858e0b364b3b3214651a64f027f16ccbd5081583a90ea6c12172 | Archive safeguards and one subscription per field |
| 12 | 20261124161858_customer_self_profile_provisioning.sql | 0c01b5c3e1ccb1a2f259e106d659a394d156d4ff263a26d3d1b5b570bc983a72 | Customer-owned profile fields |
| 13 | 202611250001_seed_all_market_city_centers.sql | cc4a950f2db046e6b3234d1c9837c7ef0d0b0dd42a53c5a31c6312e11c1eac9e | Supported market/city map centers |
| 14 | 20261125141900_owner_submit_additional_field_application.sql | 43742f29139b166f6c11e0802cb55f9d2c87e8c6d70d82b884f36d8db1792ab8 | Owner submission of additional fields |
| 15 | 20261125145004_allow_super_admin_member_venue_application.sql | 178b73df24ab69865193ef30a2bf45f90ed8ccf959de1fc45146468ef9d76e7d | Additional-field submission for an admin who also has an owner membership |
| 16 | 20261125163032_admin_publish_venue_trial.sql | aa4949ca5a2c82cd2915dec90f5752a0f70bd9e55433fb1bd3030620aee6a780 | Super Admin publication, audit and first-trial activation |
| 17 | 20261126120000_public_venue_media_release.sql | a6f6a86a5a231b6c0ad4b0c2911f43046e58868fe54e46677efe375cd20a4603 | Reviewed public photo copies and public venue details |

The set intentionally excludes obsolete pre-foundation history and local customer demo-data seed scripts. Do not replace this sequence with a blind supabase db push --include-all.

`20261121211609_revoke_lost_super_admin_access_codes.sql` was deliberately omitted. It is a one-time recovery operation that revokes the active Super Admin's access codes and sessions after a lost-code report; it is not a schema prerequisite. The dev project has no active Super Admin. Its attempted transaction raised `expected exactly one active Super Admin` and rolled back without recording a migration. Do not retry it on this fresh project.

## Operational limits

The original manual photo scan report and generated payment-check ID fields have been removed from the publish form. Venue photos and customer booking receipts are scanned automatically by ClamAV when the scanner hosts and customer endpoint are configured; the Development database now blocks publication, public photo release, and receipt acceptance without fresh clean evidence. The database migration does not retroactively scan existing files, and SAHA still does not connect to a bank: a Super Admin must verify the owner's current payment destination and record a short audit note. Production is unchanged.
