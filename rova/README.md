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

Then store the Anthropic API key (it never goes into Git or the app):

```bash
aws secretsmanager put-secret-value \
  --secret-id rova/anthropic-api-key \
  --secret-string "$ANTHROPIC_API_KEY"
```

Until the key is set, chat answers `503 ai_not_configured`; everything else works.
To use Claude through Amazon Bedrock instead: `npx cdk deploy -c aiProvider=bedrock`.

Resources: DynamoDB table (PITR, retained), Cognito user pool (retained),
Lambda (Node 22, arm64) with a Function URL, Secrets Manager secret.
Each user can make 300 chat requests a day (`CHAT_DAILY_LIMIT`).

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
- Message sending goes through the user's own apps (WhatsApp/Mail/SMS links);
  there is no direct Gmail/WhatsApp/Instagram API integration yet.
