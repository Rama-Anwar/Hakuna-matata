# Masar QA results — 24 December 2026

## Live Firebase project hakuna-matata-b7a27
- Email/password account creation, sign-in and signed ID token verification: PASS.
- Authenticated profile retrieval, confirmed academic plan save, reload after sign-in: PASS.
- Anonymous requests and authenticated cross-account Firestore reads: denied as expected.
- QA academic data deletion and QA account cleanup: PASS.
- Free Spark plan; no Firebase Storage used.

## Live n8n production webhook smoke test
The manual-only, unpublished **Masar QA | Private webhook smoke test** workflow uses the stored Masar-specific Header Auth credential. Its seven actual authenticated production requests returned the expected structured success results:
- Registration guide lookup: PASS (guide_answer).
- Natural-language schedule request interpretation: PASS (interpretation).
- Course eligibility: PASS (eligibility).
- Schedule generation: PASS (schedule_results).
- What-if prerequisite impact: PASS (what_if).
- GPA projection: PASS (gpa_simulation).
- Study-plan draft: PASS (study_plan_draft).

n8n unauthenticated POST was rejected (HTTP 403). All nine existing Masar workflows stayed published, their existing credential settings were preserved, and unrelated workflows were not modified. The tests used synthetic academic data and no real student records.

## Developer tests
- Flutter static HTML and compiled JavaScript served HTTP 200 by the integrated gateway.
- Flutter analysis: no issues.
- Local gateway unit tests: 14/14 passed, including AI OCR disagreement requiring manual correction.
- Demo engine unit tests: 5/5 passed.
- Live Firebase with mocked n8n: plan confirmation, eligibility, GPA, PDF extraction, valid schedule save and reload passed. This test is not a full live bridge test.

## Remaining manual step
The private webhook key remains stored in n8n. It must be configured in the user's local backend .env (never in client code or the ZIP). Use the private setup prompt or generate and set a new shared secret if appropriate, then run TEST_MASAR.bat. The script uses the real Firebase project and both real n8n webhooks. The full interactive Flutter browser UI and the live bridge from the local gateway to n8n have not yet been tested together; no claim that they have. The local admin CSV publication and actual advisor communication are not implemented.
