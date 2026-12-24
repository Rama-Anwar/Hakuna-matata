# Masar — connected hackathon edition
Firebase project: `hakuna-matata-b7a27` (Spark). The Firebase web app and email/password sign-in are configured, and Cloud Firestore (default database, Dammam me-central2) is provisioned. Owner-scoped rules are published. No Firebase Storage, Cloud Functions, paid backups or service-account credential is needed.

## Run from GitHub

After cloning run `python backend/restore_web.py` once to unpack the checksum-verified compiled Flutter website, or just double-click `START_MASAR.bat` (it restores the bundle automatically). Generated `dist/` stays ignored by Git.

## Run locally (Windows)
Install Python 3.11/3.12, Node.js 20+ (for independent schedule validation) and Tesseract OCR with English and Arabic language packs. Tesseract is optional if entering attempts manually. Open PowerShell in this extracted directory.

```powershell
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r backend\requirements.txt
.\.venv\Scripts\python.exe backend\setup.py
.\.venv\Scripts\python.exe -m uvicorn backend.server:app --host 127.0.0.1 --port 8000 --no-access-log
```

Open http://127.0.0.1:8000/masar-start in Chrome. This fresh entry avoids outdated service-worker caches from earlier versions. The `dist` folder contains the already-compiled Flutter web application, so no Flutter install is required for the website. The first screen is the login page. Choose Create account or sign in with your email/password, then use Settings to select your actual dataset. Signing out returns to the login page. The local server must stay running. On macOS/Linux use `python3 -m venv .venv`, `.venv/bin/python` in place of the Windows Python path.

## Connect the existing n8n internal webhooks
The two workflow endpoints are:
- POST https://n8n-team.nuqta-ai.tech/webhook/masar-agent
- POST https://n8n-team.nuqta-ai.tech/webhook/masar-plan-draft

They require Header Auth. In the n8n credential named **Masar Internal Webhook Auth**, verify Header Name is `X-Masar-Internal-Key`. Set Value privately to a new, strong URL-safe random string if you don't know the existing value; keep the credential attached to both Webhook nodes. If you change it, any other client using that same dedicated credential will need the new value. Do not change unrelated workflows or the OpenAI credential. Enter that exact same value at the local setup.py prompt. If you skipped the prompt, rerun setup.py. Never put this key into Flutter code or send it in chat. `backend/.env` must remain private, and keep its random MASAR_STATE_SECRET stable across runs to validate stored Firestore records.

The prior n8n AI Agent and its subworkflow tools stay unchanged. The local gateway forwards structured academic data and natural-language messages as entered, and independently validates the generated schedule with the same deterministic rule engine. The n8n OpenAI model may incur API usage charges separately from Firebase Spark. Do not enable billing in Firebase.

## Demo sequence
1. Sign up or sign in from the initial login page. New account initially has no academic plan.
2. Review primary/alternate data in Settings. Upload a PDF/image; OCR extracts known course codes locally, sends only canonical academic rows to the AI plan-draft webhook, and requires manual review. Enter missing courses manually, all grades, official GPA and completed hours; click confirm.
3. Check eligibility, interpret a natural-language schedule request, confirm the preferences and generate. A schedule only saves after independent rule validation, and alternate credit totals require explicit acceptance.
4. Save and sign out/in to verify persistence. What-if and GPA projections call the agent too. Public registration guide questions use the agent.
5. Advisor review is a private stored draft, not a live message or official approval. Admin CSV screen performs local shape validation only; publication is not enabled.
6. Use Settings → Delete academic data to delete the selected dataset record.

## Security and scope
Firebase public web configuration in service.dart is not an administrator key. The gateway verifies signed ID tokens using Google certificates, and uses the same token for Firestore REST, so rules enforce owner UID. Only signed structured state lives in Firestore. The original upload is processed in memory; no object storage. Natural-language questions are forwarded to n8n as entered (up to 1000 characters), without a vocabulary or personal-information filter. Do not include passwords, student numbers, or other private information in questions. The structured academic snapshot still omits account identifiers and Firebase tokens. Firestore records are HMAC integrity-checked; the local state secret must persist and must never be shared. Limit use to a local hackathon demonstration, not public hosting; mobile builds require a reachable secure gateway URL and appropriate device/network configuration.

Catalog and section records are bundled read-only on the gateway rather than copied into Firestore to save reads. Primary catalog has 42 courses and 131 matched sections; alternate has 61 courses and 10 matched sections. Unmatched source codes are excluded rather than silently aliased. This means certain real study plans will need manual reconciliation. OCR can miss or misread codes and grades; verify everything with the official document. The app supports unambiguous graded attempts; repeat-course or administrative grades require official reconciliation. Do not claim official enrollment, guaranteed seats, advisor approval or full graduation auditing.

## Development
For Flutter source changes, run `flutter pub get`, then `flutter build web --release --output dist`. For native platforms, create the native platform scaffolds with Flutter if needed and pass `--dart-define=MASAR_API_URL=https://your-secure-gateway/api`; Flutter web uses same-origin /api. Keep the original Masar purple theme.
Local tests: `python -m unittest discover -s backend/tests -v`. The local gateway tests use mocked auth/Firestore/n8n where indicated; they are not a live end-to-end authentication test. Firebase's Rules Playground separately confirmed anonymous denied, owner allowed and another UID denied. The restricted build environment could not reach Firebase's API or authenticate to the n8n production webhook, so complete live signup, Firestore persistence and AI smoke test on your computer after adding the shared webhook key.

## Live validation (added after the initial integration)
On 24 December 2026, real Firebase signup/sign-in, confirmed Firestore write and reload, owner isolation, anonymous denial, record deletion and QA-account cleanup were successful. The **Masar QA | Private webhook smoke test** workflow independently called both protected live n8n webhooks using their stored Header Auth credential. All seven returned the expected success kind (guide_answer, interpretation, eligibility, schedule_results, what_if, gpa_simulation, study_plan_draft). The QA workflow is manual-only and unpublished; the nine original workflows remain published.

To finish the local credential handoff:
- If you know the existing secret, run `python backend/setup.py` and enter it privately.
- If you don't know it and no other client depends on the current Masar-only credential value, run `python backend/setup.py --generate-webhook-key`. This stores a new random secret in your local .env, displaying it only in your private terminal. Paste that exact string into the **Value** of n8n's Masar Internal Webhook Auth credential and save. Do not change the Name (`X-Masar-Internal-Key`) or the OpenAI credential. If other clients use the dedicated credential, update their local config as well or preserve its current value.
- From the project root, run the full live test: `python -m backend.live_smoke`. On Windows with the project virtual environment, use `.\.venv\Scripts\python.exe -m backend.live_smoke`. The script creates temporary synthetic users, confirms an example plan, calls all seven operations, validates and saves a schedule, reloads state, and removes its own QA accounts/records. It prints pass/fail outcomes but not secrets. No original student documents are uploaded.
- The script supports `--firebase-only` and `--mock-ai` for troubleshooting. Mock results are labeled. Complete the full live run after adding your local n8n secret.

The local Flutter UI itself is not verified end-to-end in the cloud browser: browser/localhost environments are separate. The compiled build, static assets, authenticated API calls and Firestore operations were checked directly.

## Admin accounts and academic data (Firebase Spark)
1. In Firebase Console → Authentication → Users, add the admin email and a strong password. Copy that user's Firebase **UID**. Never commit the password.
2. In Firestore → Data, create a collection named `masar_admins`, with the **document ID equal to the UID**, and one field `active` of type **boolean**, value `true`. Set it to false to revoke access. The app cannot create or modify administrator records.
3. Publish `backend/firestore.rules` if not already published. It keeps student academic records owner-only and restricts writes to shared academic datasets to active admin UIDs.
4. Sign in with the admin account. The Admin dashboard opens instead of the student workspace. Select primary or alternate, upload the matching catalog and timetable CSVs, and click **Save changes**. The server validates and writes the normalized dataset to `masar_catalogs/{dataset}`; the original CSVs are not stored. When only one file is uploaded, the other half comes from the current dataset. Unmatched timetable rows are excluded and counted in the save summary. Students see the published dataset when their profile or academic operation reloads.
5. An admin whose account was granted/revoked while signed in should sign out and sign back in to refresh the navigation; the server checks the role again on every admin request.

The built-in catalog is still used when no published replacement exists. No Firebase Storage, paid plan, service-account key, or Cloud Function is needed.

### Arabic study-plan reports
The upload now detects either matching catalog automatically, supports Arabic-Indic digits and visually reversed Arabic PDF course-code columns, and extracts Arabic letter grades and in-progress statuses. Blank future rows are excluded. A+ or other symbols not defined in the supplied grading scale require manual review; no grade is invented. If the n8n cross-check is unavailable, locally extracted candidates remain available for manual review. The source report and identifiers never leave the gateway. Students still need to reconcile official GPA and completed credits before confirming a plan.

Sample QA: the provided alternate catalog contains 61 courses; the timetable contains 11 sections, 10 match the catalog, one is excluded. The two-page provided report matched the alternate dataset, recognized 61 catalog entries, excluded 15 unattempted rows, extracted 46 attempted courses, and flagged 3 unresolved grades without AI. These were tested via backend APIs with simulated Firestore and n8n unavailable. The live Firebase Rules Playground separately allowed the designated admin UID's catalog write and denied an ordinary student's write. Actual production publication via the running gateway must be verified on the local computer because the build environment cannot access Firebase REST.

To independently test the real upload endpoints on Windows with your own Firebase accounts, keep the website server running and open a second PowerShell in the project folder:
```powershell
.venv\Scripts\python.exe backend\upload_smoke.py --catalog "C:\path\catalog (2).csv" --timetable "C:\path\timetable(1).csv" --plan "C:\path\plan-report (1).pdf" --dataset alternate --publish
```
You will be prompted for the admin and student credentials privately. `--publish` deliberately publishes the selected catalog and timetable; omit it for validation-only plus PDF draft testing. No user passwords or original files are stored.

### Firebase session verification error
If a password is accepted by Firebase but login reports a verification error, check the exact new error message. Masar verifies the signed ID token using Google's official signing certificates and does not bypass validation. Windows uses its trusted certificate store for the HTTPS Firebase requests. A missing certificate-cache duration does not invalidate a login, and brief clock skew is tolerated (60 seconds). For diagnostics, run from a second PowerShell in the repository:

```powershell
.venv\Scripts\python.exe -m backend.check_firebase
```

This checks the public certificate endpoint, Firebase project ID and approximate clock difference from Google, without asking for credentials or printing tokens. If the clock is incorrect, use Windows Settings → Time & language → Date & time → Set time automatically → Sync now. If HTTPS is unavailable, check your internet, proxy and trusted certificates; do not disable certificate verification. The configured Firebase project must remain `hakuna-matata-b7a27`.

### Advisor feedback unavailable after sign-in

The advisor request collection uses document IDs `<Firebase UID>_primary` and `<Firebase UID>_alternate`. An authenticated student with no request must be allowed to read their own missing document so Firestore returns 404 rather than 403. Other students' requests must remain private.

In Firebase Console for `hakuna-matata-b7a27`, open Firestore Database → Rules, replace the rules with the current contents of `backend/firestore.rules`, and click **Publish**. Pulling this repository does not deploy rules automatically. Do not use public read/write rules. Then restart with `START_MASAR.bat` and open `/masar-start`. Sign in and use Advisor review → Refresh feedback (or the admin dashboard's Refresh button) to retry if needed. Sign-in no longer fails solely because the advisor collection is unavailable; genuine profile/authentication errors still prevent entry.

Verify with Rules Playground: a student can get their own missing request ID and their existing request, cannot get another student's request ID (whether or not it exists), and cannot create a request under another student's ID. An active admin can read/list requests; anonymous users cannot. Verify create/update and an admin review on test accounts before relying on the live feature.
