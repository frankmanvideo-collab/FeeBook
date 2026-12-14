# FeeBook release candidate — NOT ready to deploy

This is an unfinished local integration built on the public GitHub main commit 6668076eae63b81142099b9f94e1acf662e6aeea, the currently promoted Vercel production commit. app.html is replaced with the locally modified recovered app and references three local stylesheets. Icons came from the GitHub repository. No GitHub commit or Vercel deployment has been made from these files.

The Supabase production FeeBook project has a live migration enforcing student/teacher ownership for payment and attendance records by composite foreign keys. Existing mismatch counts were zero and constraints are validated. An earlier migration removed TRUNCATE grants for public client roles. No records were deleted.

All 18 Node mock tests under /home/user/feebook-implementation/tests passed, along with a local CSS-file reference check. These tests exercise the underlying modified legacy app, not real Supabase or end-to-end production. Login, actual writes, pending queue, RLS, subscription issuance, browser behavior and complete feature set remain unverified. The app is not ready for production. Current static homepage copy also contains unverified claims. The legacy API folder contains historical SQL and PWA files, not an approved migration; do not run its SQL.

Known unresolved problems: clients can create their own pending activation code and the function can grant a subscription; fee totals do not implement a full historical ledger, arrears, advances or bank settlement; CSV export and school-tier features are missing; real scale and rollback are unverified. The plan is to implement and verify these before launch rather than label this a completed release.

Fourteen mocked Chromium browser suites passed against the underlying legacy work copy. This is not a test of the integrated candidate with a live database. A proposed subscription activation-approval migration is saved as a draft only; it has not been applied or tested on a database. It requires a verified manual approval workflow and explicit launch policy before use.

Local candidate: restored the missing root manifest using recovered icons; removed unverified unlimited/export claims from the app's settings; disabled new service-worker registration because the recovered worker could retain stale content and delete unrelated origin caches. Existing installed workers have not been migrated, which remains a release blocker. This does not establish offline support.

Activation draft and candidate UI now distinguish pending approval. An isolated PGlite database test passed: unapproved code does not activate; authenticated user cannot approve; another user cannot activate; approved code activates once; replay is refused. This is not an actual Supabase/RLS end-to-end or concurrent transaction test. The migration has NOT been applied. A trusted payment verification and approval process is still required.

The assembled candidate itself passed a 360px Playwright mock login-screen smoke test and a pending-activation UI check without uncaught errors. This did not contact Supabase. A draft operator procedure is in proposed-migrations/PAYMENT-APPROVAL-DRAFT.md; payment receipt verification is manual and no operator UI exists. Nothing in that draft has been applied to Supabase.
