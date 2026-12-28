# Rova — personal assistant (iOS / Android)

Rova is a Flutter app (`app/`) with a small AWS backend (`backend/`).
It is separate from the Anacan product: its own bundle ID `com.atlasoon.rova`,
its own AWS stack, its own Codemagic workflows.

```
rova/
  app/            Flutter app (iOS, Android, web preview)
  backend/        AWS CDK stack + Lambda API (TypeScript)
  codemagic.yaml  CI/CD (iOS → TestFlight, Android AAB)
```

## What works

- Sign up / sign in with email (Amazon Cognito), password reset, in-app account deletion.
- Today screen, calendar, tasks, people (birthdays, last contact), family/child log,
  sport, inbox + approvals, weekly review, evening recap.
- Personal finance with month-end forecast (subscriptions, bills, daily spend range)
  and business cash-flow forecast with three scenarios, runway and risks.
- Rova chat (Claude Opus 5.5 on the backend) with tools: it reads the calendar and
  finances, adds events/tasks/expenses, logs child notes and prepares message drafts.
  Drafts are never sent automatically: they wait in "Gələnlər → Təsdiq" and open in
  WhatsApp / Mail / SMS only when you press send there.
- Connected accounts (Settings → Bağlı hesablar):
  - **Gmail**: new mail is checked every 5 minutes, sorted by Claude (important /
    which business / reply due) and put in "Gələnlər". Newsletters and promotions
    are skipped. Approved replies go out from the user's own mailbox, in the same thread.
  - **WhatsApp Business** (Cloud API): messages to the business number arrive by
    webhook; replies are sent from that number after approval, within Meta's
    24-hour window (outside it the app opens WhatsApp on the phone instead).
  - **Instagram** (business accounts): built and tested, switched off until an
    account is added to the Meta secret.
- Voice: dictation (speech-to-text) and spoken replies/briefs (text-to-speech).
- On-device reminders: morning brief, evening recap, events, bills/subscriptions,
  birthdays — respecting protected family/sleep hours.
- Works offline: changes are saved locally and synced when the network returns.
- Without backend settings the app runs in local-only mode (no account, no AI chat).

## 1. Backend on AWS

Requirements: Node 22, AWS credentials for the target account (`aws sso login`
or `aws configure`).

```bash
cd rova/backend
npm ci
npm test                    # unit tests (no AWS needed)
npx cdk bootstrap           # once per account/region
npm run deploy              # region: eu-central-1 (override with ROVA_REGION)
```

The deploy prints:

| Output | Used as |
|---|---|
| `ApiUrl` | `ROVA_API_URL` |
| `Region` | `ROVA_COGNITO_REGION` |
| `UserPoolClientId` | `ROVA_COGNITO_CLIENT_ID` |
| `AnthropicSecretName` | secret to fill with the Claude API key |
| `GoogleRedirectUri` | redirect URI of the Google OAuth client (step 1b) |
| `MetaWebhookUrl` | Meta webhook callback URL (step 1c) |

Then store the Anthropic API key (it never goes into Git or the app):

```bash
aws secretsmanager put-secret-value \
  --secret-id rova/anthropic-api-key \
  --secret-string "$ANTHROPIC_API_KEY"
```

Until the key is set, chat answers `503 ai_not_configured`; everything else works.
To use Claude through Amazon Bedrock instead: `npx cdk deploy -c aiProvider=bedrock`.

Resources: DynamoDB table (PITR, retained), Cognito user pool (retained),
API Lambda (Node 22, arm64) with a Function URL, worker Lambda run every
5 minutes for Gmail, KMS key for account tokens, Secrets Manager secrets
`rova/anthropic-api-key`, `rova/google-oauth`, `rova/meta`.
Each user can make 300 chat requests a day (`CHAT_DAILY_LIMIT`).

## 1b. Connect Gmail (Google Workspace, anacan.az)

Use a **new** Google Cloud project for Rova (not the Anacan production project).
Sign in to console.cloud.google.com with an anacan.az admin account:

1. Create project `rova` → APIs & Services → enable **Gmail API**.
2. Google Auth Platform → Branding: app name "Rova", support e-mail.
   Audience: **Internal** (only anacan.az accounts; no Google verification needed).
3. Data access → add scopes `.../auth/gmail.readonly` and `.../auth/gmail.send`.
4. Clients → Create client → **Web application** → Authorized redirect URI =
   the `GoogleRedirectUri` output of the deploy.
5. Store the client in AWS (never in Git):

   ```bash
   aws secretsmanager put-secret-value --secret-id rova/google-oauth \
     --secret-string '{"client_id":"<id>.apps.googleusercontent.com","client_secret":"<secret>"}'
   ```
6. In the app: Ayarlar → Bağlı hesablar → **Gmail-i qoş** → choose the
   anacan.az account → allow both permissions. The last two days of mail are
   imported, then new mail every 5 minutes.

Refresh tokens are encrypted with a KMS key before they are stored; "Ayır"
revokes the token at Google and deletes it.

## 1c. Connect WhatsApp Business (Meta Cloud API)

1. business.facebook.com: a Meta Business portfolio for the company
   (business verification raises sending limits).
2. developers.facebook.com → Create app → type **Business** → add **WhatsApp**.
3. Add the business phone number to the WhatsApp Business Account:
   - If the number is used in the **WhatsApp Business app**, Meta's
     "coexistence" onboarding can keep the app working alongside the API
     (offered in Embedded Signup; check availability for the number).
   - Otherwise the number must not be registered in any WhatsApp app; after
     moving to the API it is used only through the API (and Rova).
4. Business settings → System users → create a system user (admin), assign the
   app and the WhatsApp account, generate a **permanent token** with
   `whatsapp_business_messaging` and `whatsapp_business_management`.
5. App dashboard → App settings → Basic: copy the **App secret**.
   WhatsApp → API setup: copy the **Phone number ID**.
6. Fill the `rova/meta` secret (keep the generated `verify_token`):

   ```bash
   aws secretsmanager get-secret-value --secret-id rova/meta --query SecretString --output text > /tmp/meta.json
   # edit /tmp/meta.json: app_secret, whatsapp.phone_number_id, whatsapp.access_token,
   # whatsapp.owner_email = the e-mail of your Rova login
   aws secretsmanager put-secret-value --secret-id rova/meta --secret-string file:///tmp/meta.json
   rm /tmp/meta.json
   ```
7. App dashboard → WhatsApp → Configuration → Webhook: callback URL = the
   `MetaWebhookUrl` output, verify token = `verify_token` from the secret;
   subscribe to the **messages** field. Make sure the WhatsApp Business Account
   is subscribed to the app:
   `curl -X POST "https://graph.facebook.com/v23.0/<WABA_ID>/subscribed_apps" -H "Authorization: Bearer <token>"`.
8. In the app: Ayarlar → Bağlı hesablar → WhatsApp Business → **Nömrəni qoş**.
   Only the Rova account whose e-mail is `owner_email` can connect the number.

Meta rule: a free-form reply is allowed within 24 hours of the person's last
message. Older conversations need an approved template; Rova then offers to
open WhatsApp on the phone instead.

## 1d. Instagram (ready, not connected)

The same Meta app and webhook handle Instagram business DMs. When wanted: add the
Instagram product to the Meta app, connect the business account, subscribe the
webhook to `messages`, and add an entry to `instagram` in `rova/meta`:
`{"ig_user_id":"…","access_token":"…","username":"parla","owner_email":"…"}`.
The account then appears in Bağlı hesablar with a "qoş" button.

## 2. Run the app locally

```bash
cd rova/app
flutter pub get
flutter test
flutter run \
  --dart-define=ROVA_API_URL=https://xxxx.lambda-url.eu-central-1.on.aws \
  --dart-define=ROVA_COGNITO_REGION=eu-central-1 \
  --dart-define=ROVA_COGNITO_CLIENT_ID=xxxxxxxx
```

Flutter 3.50.3 (stable) is required.

## 3. Apple / App Store Connect

1. Apple Developer → Identifiers → register App ID `com.atlasoon.rova`.
2. App Store Connect → My Apps → new app "Rova", bundle ID `com.atlasoon.rova`.
   Copy its numeric Apple ID into `APP_STORE_APPLE_ID` in `codemagic.yaml`.
3. Users and Access → Integrations → App Store Connect API → create a key
   (role App Manager). Download the `.p8` once — it goes to Codemagic only.
4. App privacy: account email, user content (calendar, finance notes) stored
   for app functionality; no tracking. Privacy policy URL is required.

## 4. Codemagic

1. Codemagic reads `codemagic.yaml` from the repository root. Either put Rova in
   its own repository (recommended; then set `APP_DIR: app` and the artifact
   paths to `app/...`), or copy `rova/codemagic.yaml` to the root of this repo.
2. Team settings → Integrations → Developer Portal: add the App Store Connect
   API key with the name **Rova ASC**.
3. Code signing identities → iOS: let Codemagic generate/fetch the
   distribution certificate and App Store profile for `com.atlasoon.rova`.
4. Code signing identities → Android: upload the upload keystore with the
   reference name **rova_upload_key**.
5. Environment variables → group **rova_backend**: `ROVA_API_URL`,
   `ROVA_COGNITO_REGION`, `ROVA_COGNITO_CLIENT_ID` (from step 1).
6. Push a tag `rova-v1.0.0` (or start the workflow manually):
   - `rova-ios-testflight` builds, signs and uploads to TestFlight.
   - `rova-android` builds a signed `.aab` (upload the first one to Play
     Console by hand, then enable the `google_play` publishing block).

## Notes

- Push notifications are scheduled on the device. Server-side push (APNs/FCM)
  is not set up yet; reminders follow the data on the phone.
- Without connected accounts, approved drafts open in the phone's own apps
  (WhatsApp/Mail/SMS links). SMS always goes that way.
- "Important message" alerts appear when the app syncs (on open and every 3
  minutes while open). Alerts while the app is closed need server push (APNs/FCM).
