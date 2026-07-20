# Stripe → SMS Bridge

Multi-tenant Rails API that accepts a paid Stripe Checkout event and delivers a payment SMS asynchronously.

## Local development

1. Create the environment file and set the values required for your Stripe account:

   ```bash
   cp .env.example .env
   ```

   `RAILS_MASTER_KEY` is required by Docker Compose. For Stripe Connect, also set `STRIPE_OAUTH_CLIENT_ID`; for webhook verification, set `STRIPE_WEBHOOK_SECRET` after creating the endpoint below.

2. Build and start Rails, Sidekiq, PostgreSQL, and Redis:

   ```bash
   docker compose up --build
   ```

3. Open the generated API documentation at `http://localhost:3000/api-docs`.

The `web` entrypoint prepares the development database. The `worker` service processes Sidekiq jobs.

## Cloudflare Tunnel and Stripe webhook

Stripe delivers webhook events with an HTTPS **POST** request. In development expose the local Rails server with Cloudflare Tunnel:

1. Start the application:

   ```bash
   docker compose up
   ```

2. In another terminal run:

   ```bash
   cloudflared tunnel --url http://localhost:3000
   ```

3. Copy the generated `https://…trycloudflare.com` URL. In Stripe Dashboard, create a webhook endpoint at:

   ```text
   https://…trycloudflare.com/api/v1/webhooks/stripe
   ```

4. Subscribe it to `checkout.session.completed` and copy its signing secret to `STRIPE_WEBHOOK_SECRET` in `.env`.

5. If `.env` changed, recreate the app services:

   ```bash
   docker compose up -d --build web worker
   ```

Only `checkout.session.completed` events with `payment_status=paid` are processed. The Checkout session metadata must contain the Business public ID, and the Connect event `account` must match that Business’s connected Stripe account.

## API flow

1. `POST /api/v1/businesses` creates a Business and returns its one-time Doorkeeper `client_id` and `client_secret`.
2. `POST /api/v1/oauth/token` with `grant_type=client_credentials` returns a bearer token.
3. With that token, configure `PUT /api/v1/sms-template`, call `GET /api/v1/stripe/connect`, and then create a payment at `POST /api/v1/checkout-sessions`.
4. Stripe sends `POST /api/v1/webhooks/stripe` after Checkout completes.

The webhook always replies `202 Accepted` for a valid event, including duplicate deliveries. Its response indicates `duplicate: true` when the `stripe_payment_intent_id` already exists; no second Notification or Sidekiq job is created.

## SMS delivery and retries

`SendSmsJob` is a direct Sidekiq job with `retry: 5`. It queues only the Notification ID, not the phone number or message body.

- Temporary provider/timeout errors are re-raised, so Sidekiq uses its normal exponential retry behavior.
- Permanent provider errors immediately mark the Notification as `failed`.
- Once retries are exhausted, the Notification is marked `failed` with a failure reason.
- The initial `MockSmsSender` uses `notification:<id>` as its idempotency key and will not deliver the same notification twice.
- `SMS_PROVIDER_TIMEOUT_SECONDS` defaults to 5 seconds. Timeout, temporary, and provider rate-limit failures enter Sidekiq retry.

## Notifications and rate limits

`GET /api/v1/notifications` returns only the authenticated Business records. Add one optional status filter:

```text
?status=pending
?status=sent
?status=failed
```

Registration is limited to 5 requests/minute per IP, OAuth token exchange to 10/minute per IP, and authenticated API endpoints to 60/minute per Business. A limited request returns `429` with `Retry-After` and RateLimit headers. Stripe webhooks are intentionally excluded so Stripe delivery retries are not discarded.

## Sentry

Set `SENTRY_DSN` to enable `sentry-rails` and `sentry-sidekiq` in development and production. It is off in test and silently off when the DSN is absent. Sidekiq transient/exhausted failures are tagged only with:

- `business_public_id`
- `notification_id`
- `event_type`

Phone numbers and SMS content are not included in these tags.

## Tests

Run all tests in the Docker environment:

```bash
docker compose exec web env RAILS_ENV=test bundle exec rspec
```

Regenerate OpenAPI from request specs:

```bash
docker compose exec web env RAILS_ENV=test bundle exec rake rswag:specs:swaggerize
```
