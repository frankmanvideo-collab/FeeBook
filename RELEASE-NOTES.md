# FeeBook integrated website and app

This archive combines the illustrated landing page, separate help centre, recovered legacy app with local dark design changes, icons, manifest and Vercel API config. The previous ZIP accidentally omitted the new landing and help pages. This package corrects that omission.

The landing buttons lead to /app.html. Automated browser checks at 360px and 1280px covered the landing, embedded images, link to help, 70-question help page and app login screen with a mocked Supabase client. Prior work-copy test suites covered selected flows with fictional data. They are not real-payment or live Supabase tests.

Limitations: the landing and help currently use noindex; the help and privacy-review pages are marked draft. The preview on Vercel lacks preview-environment Supabase variables, so login will fail there unless separately configured. Production variables exist but their values were not examined. Pro activation remains vulnerable to self-generated codes; the approval SQL is a draft, not applied. Historical fee/arrears/advance handling is incomplete, and CSV export, school plans and full functionality are not finished. Current RLS/payment flows, Google login, recovery, and large-scale real usage have not been end-to-end verified. This is an integrated candidate, not a complete or independently verified production release.

The existing app can interact with real records when connected. Verify totals and payment history independently, and use fictional data during evaluation. See RELEASE-CANDIDATE-STATUS.md for additional detail. No GitHub, Vercel, or database changes were made to create this archive.
