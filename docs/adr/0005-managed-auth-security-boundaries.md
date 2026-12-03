# ADR 0005: Managed Auth limits for OTP and factor enrollment

**Status:** Proposed resolution required before migration/launch
**Date:** 2026-11-18

## Context

SAHA requires five failed OTP attempts per challenge and requires a single-use recovery authorization before replacing an existing Super Admin TOTP factor. The existing integrations use Supabase Auth directly from Flutter and browser clients, which means callers can reach the hosted Auth API with a publishable key and their own user session.

Supabase's configured verification throttles are IP-scoped. Its send-SMS hook can mediate message delivery but does not intercept failed phone OTP verifications. The MFA enrollment control is project-wide; it cannot be made conditional on a SAHA database grant. Application routes and UI do not close these Auth API paths.

## Decision status

No implementation choice is approved yet. The local remediation adds server-side grant checks and an SMS sending hook, but keeps hosted TOTP enrollment disabled by default and records both Auth boundary gaps as blockers. It does not claim that the full requirements are enforced.

## Options to evaluate

1. Select an Auth provider/implementation that supports per-challenge failed-attempt limits and per-user MFA enrollment authorization.
2. Use a self-hosted/customized GoTrue/Auth deployment with the required checks and a reviewed patch/upgrade process.
3. Redesign Super Admin MFA and session issuance so all factor enrollment and privileged requests pass through a dedicated trusted server boundary; review impacts to RLS, refresh/revocation, portability, and operational recovery before implementation.

Do not enable Supabase Auth project-wide TOTP enrollment as a temporary workaround: it restores the direct enrollment bypass. Do not rely on the UI or hidden controls as the enforcement boundary.

## Consequences

- The Phase 1 migration remains **NOT READY** until one option has an approved design and a tested implementation.
- OTP/SMS provider selection, configuration, and Iraq/Türkiye deliverability remain external launch dependencies.
- PostgreSQL 17 execution and negative authorization tests must run in an isolated database before Cloud migration.
