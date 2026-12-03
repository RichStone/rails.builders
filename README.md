# Rails.Builders

The Rails.Builders home, enrollment queue, and small membership tool. It runs on Rails 8.1 with SQLite, Hotwire, Active Storage, and the Solid adapters—no Node runtime or front-end framework required.

## Local setup

Install Ruby 3.4.1 (as specified in [`.ruby-version`](.ruby-version)) and Bundler 2.6.5 (as specified in [`Gemfile.lock`](Gemfile.lock)) before setting up the application.

```sh
gem install bundler -v 2.6.5
bin/setup
bin/rails db:seed
bin/dev
```

Open [http://localhost:3000](http://localhost:3000). In development, transactional emails open in the browser through Letter Opener. The check-email screen also exposes the just-created verification link so every login and enrollment state can be exercised without an email service.

The seed is idempotent and creates the Continuous cohort, twenty private OG cards, and Rich’s public administrator/facilitator profile.

## ChatGPT worktrees

The ChatGPT desktop app discovers the committed [`.codex/environments/environment.toml`](.codex/environments/environment.toml), so there is no setup script to paste into the app. If this project was previously set to **No local environment**, select the committed default without opening settings:

```sh
bin/worktree configure-chatgpt
```

The selected app configuration stays pointed at the tracked file, so future Git changes synchronize automatically. When ChatGPT creates a worktree, it runs:

```sh
bin/worktree setup
```

Each worktree receives its own stable, available localhost port in `.worktree.env`. Its SQLite development/test databases, uploads, logs, temp files, and PID file are already isolated because they live inside that worktree. The setup checks dependencies, prepares the database, clears logs/temp files, and finishes with the URL, resource paths, and quick commands.

Use the **Start Rails**, **Stop Rails**, **Test**, and **Worktree info** actions in the ChatGPT toolbar, or run:

```sh
bin/worktree start
bin/worktree stop
bin/worktree info
bin/rails test
```

Ignored machine-local files named in [`.worktreeinclude`](.worktreeinclude)—currently only `.env.development`—are copied from the source checkout before setup when they exist. Secrets such as `config/master.key` stay in the source checkout unless an operator deliberately provides them. Never put the generated `.worktree.env` in `.worktreeinclude`; every worktree must retain its own port.

## Verification

```sh
bin/rails test
bin/rubocop
bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error
bin/bundler-audit
bin/importmap audit
RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails assets:precompile
```

`bin/ci` runs the full local pipeline, including a seed replant after the test suite.

Run browser coverage with `bin/rails test:system`. To repeat a CI failure's exact
test order, use `bin/rails test test/system --seed <seed-from-CI-log>`. Run these
serially with other Rails test commands: they share the local test database.
Browser tests use Chrome's reduced-motion preference so decorative animations
and smooth scrolling do not move click targets. JavaScript, Turbo, and timers
still run normally; the confetti test explicitly enables motion. Repeated saves
must wait for the new page, not a success message left over from the previous
save (`click_button_and_wait_for_navigation`).
Failed CI browser tests retain both screenshots and page HTML in the `screenshots`
artifact; use `RAILS_SYSTEM_TESTING_SCREENSHOT_HTML=1` locally for the same capture.

## Sign-in security

The encrypted, HTTPS-only session cookie identifies a revocable `LoginSession` in the database. Logins expire 400 days after email verification even if the browser cookie is refreshed by visits. Signing out deletes that login record; **Sign out all devices** in Profile deletes every login for the account. Email or role changes revoke existing logins, and account deletion removes them. Expired login records are removed daily. Login records store the account and creation time, without IP addresses or browser details.

Administration changes, Calendar authorization callbacks, Builder promotions, upcoming-session cancellation, transcript deletion, account deletion, and signing out all devices require email verification within the last 15 minutes. The confirmation link lasts 15 minutes, is bound to the requesting login, and only changes access after an explicit confirmation POST/PATCH. Confirmation rotates the login record, so old cookies and reused links cannot inherit the new access. Blocked changes are never replayed automatically; retry them after confirming. Confirmation emails are limited to three requests per account per 15 minutes.

The first deployment of database-backed logins requires everyone to sign in once; old cookie-only logins are not accepted or automatically upgraded.

## Notification preferences

Builders manage email preferences at `/notifications`, linked from the signed-in navigation and every email footer. Existing and new accounts have notifications enabled by default. The master switch pauses enrollment notifications, session reminders, cancellation emails, and Facilitator product digests while preserving each category choice. Requested sign-in links and newsletter confirmations still send; the separate Loop Labs newsletter and Google Calendar reminders retain their own settings.

`SessionReminderJob` runs every minute in production. Verified Active Builders and Facilitators receive a reminder 36 hours before a ready session by default, configurable from 1 to 168 hours. Each delivery checks current preferences, eligibility, session timing, and the attendee's latest Google Calendar response; an explicit decline suppresses the reminder while accepted, tentative, and unanswered invitations still receive it. Missed runs catch up only before the session starts. A delivery record prevents repeat sends or Calendar checks for the same Builder, session, and scheduled start; a changed start time permits a fresh reminder. Failed Calendar checks and sends are reported and retried on the next run. As with other mail delivery, a process failure after the provider accepts an email but before its delivery record commits can cause a retry.

## Production deployment

Production runs as one Kamal web role. Puma also runs Solid Queue, and the four
SQLite databases plus Active Storage share the persistent host directory
`/srv/rails-builders/storage`.

Once the server architecture and IP address are known, copy `.env.example` to
the ignored `.env`, replace every production value, and export it before using
Kamal:

```sh
set -a
. ./.env
set +a

ssh root@"$KAMAL_HOST" "install -d -o 1000 -g 1000 /srv/rails-builders/storage"
bin/kamal config
bin/kamal setup
```

`KAMAL_BUILD_ARCH` must match the purchased server (`arm64` or `amd64`). The
default image repository is `docker.io/richwhale/rails-builders`; the registry
password must be a Docker Hub access token with Read & Write permission. Keep
`KAMAL_PROXY_SSL=false` for the first pre-DNS deployment and smoke-test the new
host directly:

```sh
curl --fail --header 'Host: rails.builders' "http://$KAMAL_HOST/up"
```

After both apex and `www` DNS records resolve to the server, set
`KAMAL_PROXY_SSL=true` and deploy again so Kamal Proxy can obtain certificates.
Hetzner's rolling daily server backups are the MVP recovery layer. The supplied
[backup and restore bundle](ops/backup/RUNBOOK.md) is the path to off-provider
backups and a rehearsed restore when stronger recovery guarantees are needed.

Every push to `main` runs the full CI workflow. After all five CI jobs pass, the
`deploy` job uses the GitHub `production` environment to deploy that exact commit
with Kamal and verify the public health endpoint. Deployments are serialized and
an older workflow run refuses to replace a newer commit from `main`.

## Email and integrations

- `RESEND_API_KEY` is required for production delivery of transactional email through Resend. The `rails.builders` sending domain must be verified in Resend.
- Production ClickFunnels configuration lives under `clickfunnels` in encrypted Rails credentials: `api_token`, `base_url`, `workspace_id`, `newsletter_tag_id`, and optional `newsletter_tag_public_id`. The newsletter job runs only after a person separately opts in, confirms the newsletter email, and verifies their Rails.Builders email. Missing production configuration is visible to Administrators without breaking registration.
- Development and test make no ClickFunnels requests by default and record `skipped_local`. A deliberate local smoke run may set `CLICKFUNNELS_SMOKE_TEST_PROFILE=test-only`; that mode is bound to the isolated Test Only workspace and rejects every other profile. Pass its token through the inherited descriptor named by `CLICKFUNNELS_API_TOKEN_FD` so it never enters a project file, command argument, or exported environment variable.
- `HONEYBADGER_API_KEY` enables production error reporting. The optional
  [host metrics bundle](ops/monitoring/RUNBOOK.md) uses the same project to
  report CPU, load, RAM, and filesystem usage without exposing a diagnostics
  endpoint.
- `POSTHOG_PROJECT_TOKEN` enables EU-hosted product analytics: anonymous normalized page views, allowlisted join clicks, and aggregate registration and enrollment conversions. Session replay, account identification, autocapture, logs, feature flags, and error tracking remain disabled. Honeybadger is the error-monitoring and operational-monitoring system.
- `APP_HOST` controls links in production email and defaults to `rails.builders`.

### Signup protection

Production sign-in requests require a Cloudflare Turnstile Managed widget. Configure
the widget for `rails.builders` (and `www.rails.builders`), with pre-clearance off.
Store `TURNSTILE_SITE_KEY` and `TURNSTILE_SECRET_KEY` in the GitHub `production`
environment secrets. Kamal passes them to the app; missing production keys fail
startup. Local development skips external checks unless both keys are configured;
automated tests use simulated checks. Never put Cloudflare's test keys in production.

The app validates Turnstile on the server before issuing a magic link, binding
each result to the request hostname and the `sign_in` action. A failed or
unavailable check offers a retry and sends no email. A hidden honeypot and a
session-bound form timestamp reject simple automation. Per-IP and per-email
limits use the shared Solid Cache store; a resend cooldown avoids duplicate mail
and preserves a previously issued link. Newsletter confirmation remains separate
and repeated requests cannot resend it continuously.

Create a Resend webhook for `https://rails.builders/webhooks/resend`, subscribing
to `email.bounced`, `email.complained`, `email.suppressed`, and `email.failed`.
Store its signing secret as `RESEND_WEBHOOK_SECRET` in the same GitHub production
environment. The endpoint authenticates the signature and timestamp before
processing, ignores duplicate deliveries, and records only aggregate outcomes.
Resend retains control of recipient suppression after hard bounces and complaints.

The Administrator dashboard shows recent registration, verification, rejection,
and delivery-failure counts. Abnormal volumes and verification-service failures
raise deduplicated Honeybadger alerts without recipient addresses, IP addresses,
form contents, or challenge tokens. Use these counts with Turnstile's dashboard
to investigate a spike before tightening limits further.

References: [Turnstile server validation](https://developers.cloudflare.com/turnstile/get-started/server-side-validation/),
[Resend webhook verification](https://resend.com/docs/webhooks/verify-webhooks-requests),
and [Resend suppressions](https://resend.com/docs/dashboard/emails/email-suppressions).

### Cancelling an upcoming session

Facilitators and Administrators can open **☢ Cancel session** on a future ready session, enter the reason that will appear in the email, and confirm the dated occurrence. Recent email verification is required. Confirmation immediately stops app reminders and saves the cancellation request plus its eligible recipient list in one transaction. Calendar sync cannot restore a manually cancelled session. The session must have been synced from the currently selected Calendar; after first deploying this feature, sync the Calendar once before cancelling existing sessions. Event version checks refuse a recurring-series parent or an event changed during deletion.

`SessionCancellationJob` removes only that occurrence from the original Program calendar, asks Google to notify guests, then sends each verified Active Builder and Facilitator a personalized email with their latest retained promise, the approved Loop Monster illustration, and the next ready session. The master notification switch applies; the separate reminder timing switch does not suppress cancellation emails. Eligibility is checked again before sending. Deleting an event directly in Google Calendar continues to cancel the app session on sync, but does not trigger these app emails.

A recurring minute-by-minute sweep recovers pending work even if initial job enqueue fails. Calendar removal must succeed before any app email sends; an already missing occurrence counts as removed only while calendar ownership is still verified. A ten-minute claim prevents overlapping workers; completed recipient deliveries are not repeated. Resend receives a stable per-session/per-recipient idempotency key. Its deduplication window is 24 hours, so unconfirmed deliveries stop automatic retries after 23 hours and show that an Administrator must inspect provider delivery before retrying. Errors are reported with record IDs. Cancellation reasons and original calendar identifiers are encrypted; email bodies are not copied into delivery records.

### Google Calendar and Meet

Sessions use a dedicated secondary Google Calendar owned by the Program’s main facilitator. Every timed event within the Program dates becomes a session, recurring events are expanded into their occurrences, all-day events are ignored, and Google Calendar remains the schedule source of truth. Create the recurring session event—including its Google Meet conference—on that calendar before connecting it in Administration.

Create a Google Cloud OAuth web client, enable the Google Calendar API, Google Meet REST API, and Google Docs API, and register this exact production redirect URI:

```text
https://rails.builders/admin/calendar_connection/callback
```

Set `GOOGLE_OAUTH_CLIENT_ID` and `GOOGLE_OAUTH_CLIENT_SECRET`, or add `google_workspace.client_id` and `google_workspace.client_secret` to encrypted Rails credentials. If `APP_HOST` is not `rails.builders`, register the matching HTTPS callback. Configure the OAuth consent screen and complete Google’s verification requirements before production use. The integration requests read-only Calendar-list access, event-editing access on calendars the account owns, and read-only access to Meet spaces the account can access; application queries are narrowed to the selected Program calendar and its synced Meet links. The connected Google email must exactly match the main facilitator’s Rails.Builders email, and only secondary calendars owned by that account can be selected. Existing Calendar connections must be reauthorized once after attendee access is deployed.

For a live local smoke test, create a separate OAuth web client and run `bin/worktree info` to find this worktree's port. Register the exact redirect URI `http://localhost:<PORT>/admin/calendar_connection/callback`—an authorized JavaScript origin is not needed—and put that client's ID and secret in the ignored `.env.development`. Start and finish the OAuth flow in the same browser profile so the Administrator session and OAuth state remain available to the callback. Development does not run the hourly recurring schedule; use **Sync now** in Administration when testing subsequent Calendar changes.

Turn on Meet transcription or automatic transcription for the recurring meeting in Google Workspace. Rails.Builders imports the resulting artifact through read-only Meet access and does not change the meeting’s transcription settings.

Calendar notes have their own import, independent of the spoken transcript. Finishing a session schedules its first notes sync for one hour after its actual end; the production minute-by-minute `GoogleCalendarNotesSyncJob` sweep picks up due work. Missing notes and temporary failures retry every 15 minutes for up to 24 hours after the session ends. Facilitators and Administrators can use **Sync notes from calendar invite** on any completed, retained session, including older sessions. The same job reads the exact Calendar occurrence's Google Docs attachments named as notes, including every tab, and saves an encrypted calendar-notes copy without changing manually edited summaries, chat, analysis or transcripts. Images link back to the original document; the app does not OCR screenshot chat. Deleting the session record erases its calendar notes and cancels pending sync.

Existing connections need a one-time **Allow calendar notes access** grant in Administration, using the main facilitator's Google account. This adds the sensitive `documents.readonly` scope and preserves the selected Calendar and existing access while Google asks for consent. The app only reads notes documents attached to the matched session invite. Enable `docs.googleapis.com` in the OAuth client's Google Cloud project; Google Docs access/enablement errors appear on the session so an Administrator can resolve them. Once authorized, sync existing sessions with their notes button; new sessions are scheduled automatically. The agent's private notes workflow does not run this schedule.

Calendar sync runs hourly and can also be queued by a facilitator or Administrator. Builders confirm readiness once and toggle **Join Builders** to request a place. Administrators and Facilitators receive a private Builder management link and confirm the place; pending requests do not send another Builder email or expire automatically. The dashboard highlights the optional public profile step while waiting and unlocks the next-session meeting link after activation. Staff approval queues the verified email for addition to each unique upcoming event or recurring series on the selected Calendar. Both approval forms default to sending a Calendar update; staff can turn this off, and Google may notify all event guests rather than only the new Builder. Active-session maintenance runs every minute. Google Meet transcript import uses adaptive retries from the five-minute recurring job and stops after a final attempt at 24 hours. OAuth tokens, Meet links, Google transcript resource identifiers, and transcript content are encrypted in the application database.

Slack membership is deliberately manual in v1. Administrators can track its status for each builder. Sessions include Calendar-backed scheduling, shared live timers, attendance, speaker order, and read-only transcripts.

Facilitators can draft awards from a Session and link up to two earlier Sessions as private evidence. During core, the speaker’s awards appear above their card, including drafts for facilitators and administrators. **Reveal awards** shares them with Active Builders and adds the citations to the recipients’ signed-in profiles. The supporting links stay with facilitators and administrators.

On a completed Session, use **Builder progress** to record what changed for a Builder, any before-and-after measure, and a source or timestamp. The Weekly Builders Cherry import accepts the same entries. **Builders → View cohort progress** shows the current program’s entries in date order, with a timeline on each Builder’s management page. Deleting a transcript also deletes that session’s progress entries and clears award evidence links to it.

The attendance tally shows each person's consecutive absences against the Program's configurable limit (three by default), alongside lifetime totals. Present or missing attendance records break a streak; only completed sessions whose scheduled start has passed count. Becoming active again starts a fresh streak without erasing attendance history.

`StrikeLimitJob` runs every minute, including catch-up for existing qualifying streaks. It marks verified Active Builders inactive at the limit, releases their Seat through the existing waitlist promotion flow, and updates their desired Slack state for manual Slack removal. Facilitators are exempt. These Builders remain eligible to request another Seat through the readiness check and waitlist; they are not placed in the Administrator-only Removed state.

The job sends a friendly email with the Loop Monster illustration and rejoining instructions, then removes the Builder from upcoming invitations on the Program's connected Google Calendar, including recurring series and edited future exceptions. Other guests are preserved, Calendar update notifications are disabled, and the app retains its session attendance history. Missing/disconnected Calendar access leaves removal pending until reconnected. Email and Calendar failures retry independently on the next run; the tally records actual provider acceptance and completed Calendar removal. The email respects master/enrollment notification preferences and displays Email Paused while opted out. Resend receives a stable idempotency key and inline-image content ID for retries; provider deduplication has a limited retention window, so a process failure after provider acceptance and a sufficiently delayed retry can still duplicate delivery. Becoming active again cancels old pending followups; joining the waitlist alone does not cancel Calendar cleanup. A ten-minute durable claim prevents overlapping followups and permits recovery after a worker stops. Provider calls run outside database transactions. The same configured limit drives Weekly Cherry absence warnings; separately authored format and readiness text can be updated in Administration.
