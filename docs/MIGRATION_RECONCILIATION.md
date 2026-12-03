# Development migration reconciliation — 2026-11-30

## Target and method

- Target: **saha-publishing-dev** (`aqoqjretewnlmigaeqnf`), read through the Supabase connector. The CLI is linked to `SAHA` (`bifarfiannbergjsgkzz`), so `supabase db push --linked` must not be used.
- Compared the connector's Development migration ledger with all `supabase/migrations/*.sql` filenames by version and name. This is a filename/ledger comparison, not proof that hosted SQL equals current local file content.

## Result

| Category | Count | Meaning |
| --- | ---: | --- |
| Development ledger entries | 30 | Hosted migration service entries after the owner backend migration |
| Local SQL files | 43 | Includes historical and proposed migrations |
| Exact version and name matches | 1 | `20261126135224_202611200002_booking_management.sql` |
| Same name, different version | 29 | Hosted migrations were timestamped when applied; the new migration is recorded as `20261130000139` |
| Hosted name without a local SQL file | 0 | No unmatched hosted names |
| Local name absent from Development ledger | 13 | Historical local-only files; do not replay blindly |

The 13 historical local-only names are `phase1_identity_foundation`, `restrict_rls_event_trigger_rpc`, `pause_unverified_mfa_workflows`, `super_admin_approved_factor_authorization`, `expose_session_heartbeat_rpc`, `heartbeat_claim_diagnostic`, `resolve_authenticated_jwt_subject`, `audited_identity_lifecycle`, `customer_discovery_and_expiry`, `super_admin_access_codes`, `revoke_lost_super_admin_access_codes`, `customer_avatar_selection`, and `customer_booking_payment_option`. The `owner_backend_security_operations` migration is applied; Supabase assigned hosted version `20261130000139` to local file `20261129223644_owner_backend_security_operations.sql`.

The booking migration named in the request, `202611200002_booking_management.sql`, does not exist at that path. Its SQL is in `20261126135224_202611200002_booking_management.sql`, and Development ledger version `20261126135224` already records it as applied. The repository migration README explicitly says the booking migration must not be edited in place. Any changes require a new, additive, forward migration that replaces functions or alters tables without replaying history. The existing `customer_payment_choice_pdf_receipts` migration is also applied in Development under version `20261127031717`; its present SQL already lists JPEG, PNG and PDF among the accepted MIME types, subject to live validation.

## Ledger-to-file mapping

| Hosted version and name | Local filename |
| --- | --- |
| `20261125165848_saha_initial_foundation` | `202611210001_saha_initial_foundation.sql` |
| `20261125165852_fix_super_admin_access_code_bootstrap_recent_password_claim` | `20261121011054_fix_super_admin_access_code_bootstrap_recent_password_claim.sql` |
| `20261125165857_20261121150000_venue_owner_management` | `20261121022214_20261121150000_venue_owner_management.sql` |
| `20261125165902_super_admin_short_access_codes` | `20261121130305_super_admin_short_access_codes.sql` |
| `20261125165906_add_major_market_cities` | `20261121205734_add_major_market_cities.sql` |
| `20261125170111_owner_onboarding_profile_name` | `20261122001916_owner_onboarding_profile_name.sql` |
| `20261125170115_owner_onboarding_draft_and_submission` | `20261122001925_owner_onboarding_draft_and_submission.sql` |
| `20261125170118_admin_city_availability` | `20261122060000_admin_city_availability.sql` |
| `20261125170124_admin_venue_editor_media` | `202611240001_admin_venue_editor_media.sql` |
| `20261125170128_venue_archive_and_field_subscriptions` | `202611240002_venue_archive_and_field_subscriptions.sql` |
| `20261125170132_customer_self_profile_provisioning` | `20261124161858_customer_self_profile_provisioning.sql` |
| `20261125170136_seed_all_market_city_centers` | `202611250001_seed_all_market_city_centers.sql` |
| `20261125170140_owner_submit_additional_field_application` | `20261125141900_owner_submit_additional_field_application.sql` |
| `20261125170145_allow_super_admin_member_venue_application` | `20261125145004_allow_super_admin_member_venue_application.sql` |
| `20261125170148_admin_publish_venue_trial` | `20261125163032_admin_publish_venue_trial.sql` |
| `20261125222223_public_venue_media_release` | `20261126120000_public_venue_media_release.sql` |
| `20261125231326_fix_anonymous_public_venue_media_reads` | `20261126130000_fix_anonymous_public_venue_media_reads.sql` |
| `20261126135224_202611200002_booking_management` | `20261126135224_202611200002_booking_management.sql` |
| `20261126144539_booking_phone_otp_runtime_override` | `20261126173000_booking_phone_otp_runtime_override.sql` |
| `20261126165114_venue_payment_destination_verification` | `20261126190900_venue_payment_destination_verification.sql` |
| `20261126174416_owner_payment_details_otp_runtime_override` | `20261126203000_owner_payment_details_otp_runtime_override.sql` |
| `20261126234642_automatic_media_malware_scanning` | `20261127100000_automatic_media_malware_scanning.sql` |
| `20261127001503_iban_validator_market_formats` | `20261127110000_iban_validator_market_formats.sql` |
| `20261127002655_owner_payment_audit_role` | `20261127120000_owner_payment_audit_role.sql` |
| `20261127031717_customer_payment_choice_pdf_receipts` | `20261127120001_customer_payment_choice_pdf_receipts.sql` |
| `20261127114028_remove_customer_expired_hold_block` | `20261127113352_remove_customer_expired_hold_block.sql` |
| `20261127142059_customer_booking_history_dismissal` | `20261127141000_customer_booking_history_dismissal.sql` |
| `20261127142520_customer_booking_dismissals_customer_index` | `20261127143000_customer_booking_dismissals_customer_index.sql` |
| `20261127145106_owner_audit_actor_role_compatibility` | `20261127150000_owner_audit_actor_role_compatibility.sql` |

## Safety disposition

`owner_backend_security_operations` was applied through the Development-specific Supabase connector only, after the migration ledger, isolated replay, backup, and pre-apply security checks were reviewed. Supabase recorded it as `20261130000139_owner_backend_security_operations`. Production was not queried or modified for this operation. The Production-linked CLI was not used.

## Pre-migration Development backup

On 2026-11-29, a custom-format PostgreSQL dump of **Development only** was saved at `/Users/iconicali/.saha-backups/saha-publishing-dev-pre-migration-20261129T105720Z.dump` with file mode `0600` and directory mode `0700` (outside the repository). Size: 854,951 bytes. SHA-256: `f28ff60489565cebc5ad2ca14684ea6f1f55172410fe4674f31bd9b628878da4`. `pg_restore --list` succeeded with 909 entries, including table data for `auth.users`, `public.bookings`, `public.booking_receipts`, `storage.objects`, and `supabase_migrations.schema_migrations`.

The database archive includes Storage metadata, **not object bytes**. The additive migration did not delete or replace Storage objects; object-byte recovery would require a separate Storage backup. The database archive has not yet been test-restored. A fresh dump attempt through the Dev session pooler stalled before producing an archive; it was interrupted and the partial file removed. The verified pre-migration dump above was retained and used as the backup evidence.

The applied forward-only migration is `supabase/migrations/20261129223644_owner_backend_security_operations.sql`. A schema-only replay against the Development schema completed successfully before apply; hosted post-apply read-back confirmed the ledger entry, settings, receipt bucket, fixed search paths, and `PUBLIC`/`anon` execute revocations. The detailed checklist and exact SQL are in `docs/BACKEND_SECURITY_EVIDENCE.md`.

## Super Admin operations migration — 2026-11-30

Before the operations migration, Development was backed up to `/Users/iconicali/.saha-backups/saha-publishing-dev-super-admin-pre-migration-20261130T133619Z.dump` (955,104 bytes; SHA-256 `13cc35426d575d36dfa61087ba2ddbcf18b8bba2253f2e2ff1de21adae67c810`; `pg_restore --list` returned 939 entries). This backup is outside the repository and is Development only.

The requested booking migration is applied in Development as `20261126135224_202611200002_booking_management`; the local reconciled SQL is `supabase/migrations/20261126135224_202611200002_booking_management.sql`, SHA-256 `02d59c6c5e797949066973be58e27f4912bd38d7c81f4bd45879575ccbe1312c`. It was not replayed or edited. The new, single additive migration is `supabase/migrations/20261130160000_super_admin_operations.sql`, local SHA-256 `1bdb6f58079c376fa5a403454555c0ac571a05d48cfff6e8a9ce96550fc6642d`. Supabase recorded it in Development as `20261130141309_super_admin_operations`.

The full migration was replayed against Development inside an explicit transaction and rolled back successfully before apply. Its guard verified the target migration ledger entry, PostgreSQL 15+, required relations, and trusted migration role. The migration's final assertions passed, then Supabase's Development-only migration action applied it. Post-apply checks are recorded in `docs/SUPER_ADMIN_BACKEND_EVIDENCE.md`. No request was sent to Production.

## Latest preflight — 2026-11-30

The rotated `SAHA_DEV_DATABASE_PASSWORD` in the root `.env.local` was previously verified against `aws-1-ap-northeast-1.pooler.supabase.com` as the project-scoped Dev database user. The target was rechecked as `saha-publishing-dev` (`aqoqjretewnlmigaeqnf`), `ACTIVE_HEALTHY`. Its ledger is now 30 entries, including hosted version `20261130000139_owner_backend_security_operations`. Hosted read-back confirmed hold=15 minutes, retry=30 minutes, grace=3 days, private receipt storage with a 10 MiB limit and JPEG/PNG/PDF MIME types, and no anonymous or `PUBLIC` execute on definer routines. The Supabase Vault query found no configured Saha subscription destinations for IQ or TR.

Update on 2026-11-30: the user confirmed rotating the server-side Supabase secret and replacing it in both app `.env.local` files. The two files each contain one matching key and point to Development; an Auth Admin read request succeeded using only the Development owner app config. The root `.env.local` has a Production Supabase URL, so it was excluded from all authenticated work in this continuation. No Supabase request was sent to Production. Live receipt/subscription payment-proof tests still require the real Saha receiving details to be stored in the Development Vault.

### Vault update — 2026-11-30

The user chose to configure IQD later. In Development only (`aqoqjretewnlmigaeqnf`), the IQ destination secret was removed after its configured IBAN failed the application validator. A metadata-only readback confirms `saha_subscription_destination_TR` remains and the IQ destination is absent. The TRY secret passed server-side shape, currency, and IBAN validation; its value was not returned or recorded. No Vault secret values are included in this document. This supersedes the earlier statements above that both markets were absent and that both real destinations were still required before proceeding.
