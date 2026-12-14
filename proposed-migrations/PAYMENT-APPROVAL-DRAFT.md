# Draft manual ₹99 activation approval workflow — NOT LIVE

Do not apply this workflow or its SQL to production yet. The SQL draft and the updated app must be released together after real-Supabase and concurrency verification. This workflow is manual: it does not process money, verify UPI, or confirm bank settlement.

1. The teacher sends their displayed pending code to the operator using the existing email contact. The operator independently checks their payment records, amount, and the account before proceeding. Do not treat the code itself or a screenshot as proof of payment.
2. In the Supabase SQL Editor using an owner account, the operator can inspect the single matching code using an exact code provided by the teacher. The operator must confirm it belongs to the intended user. Never enter Supabase secret or service-role keys in chat. Do not share other users' personal details.
3. After confirming receipt, a trusted operator inserts the corresponding payment_codes.id into payment_code_approvals. Authenticated app users cannot write to this table in the draft. Do not pre-approve, approve unverified claims, or bulk-approve codes.
4. The teacher presses Activate. The draft function checks ownership, approval and unused state, then extends ₹99 Pro by 30 days and marks the code used in one database transaction. An unapproved code returns pending. A used code cannot be replayed.

Important gaps: no audited operator UI, payment receipt reference, refund/reversal policy, approved other pricing tiers, real Supabase integration testing or cross-session concurrency test. The referral function and client-side free student limit are separate unresolved risks. A decision is needed on how to handle failed payments and mistaken approvals before production.
