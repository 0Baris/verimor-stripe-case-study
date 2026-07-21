# Stripe → SMS Bridge

Multi-tenant Rails API that accepts paid Stripe Connected Account events and delivers payment SMS notifications asynchronously.

---

# Uygulama ve Kullanım Rehberi

Bu bölüm, repository içindeki mevcut uygulamayı sıfırdan çalıştırmak, Stripe Connect bağlantısını kurmak, test Checkout ödemesi üretmek ve webhook → Notification → SMS akışını doğrulamak için hazırlanmıştır.

## 1. Mimari özet

```text
Business registration
  → Doorkeeper OAuth application
  → OAuth access token
  → Stripe Connect OAuth
  → Checkout Session
  → Stripe checkout.session.completed webhook
  → Notification (idempotent)
  → SendSmsJob (Sidekiq)
  → SmsSenderFactory
  → MockSmsSender
```

Uygulama şu bileşenlerden oluşur:

- Rails API: HTTP endpointleri, OAuth doğrulaması ve webhook kabulü.
- PostgreSQL: Business, Stripe bağlantısı, SMS template ve Notification kayıtları.
- Redis: Sidekiq kuyruğu, rate limit sayaçları ve SMS idempotency anahtarları.
- Sidekiq: SMS gönderimini asenkron olarak yürütür.
- Stripe Connect: Business’ın bağlı Stripe hesabını OAuth ile eşleştirir.
- Cloudflare Tunnel: Local Rails sunucusunu Stripe’ın erişebileceği HTTPS endpoint’e açar.

SMS sağlayıcısı bu aşamada gerçek bir HTTP servisi değildir. `MockSmsSender`, gerçek sender sözleşmesini uygulayan deterministik bir adapter olarak kullanılır. Gelecekte aynı sözleşmeyi uygulayan `VerimorSmsSender` ile değiştirilebilir. Detaylar için [SMS sağlayıcı entegrasyon dokümanına](docs/sms-provider-integration.md) bakın.

## 2. Gereksinimler

- Docker Desktop veya OrbStack
- Docker Compose
- Stripe test hesabı
- Stripe Connect platform ayarlarına erişim
- Cloudflare Tunnel (`cloudflared`) veya Docker üzerinden `cloudflared`
- İsteğe bağlı: `curl`, `jq`, Stripe CLI

Docker servisleri çalışırken host makinede PostgreSQL veya Redis kurmak gerekmez.

## 3. Ortam değişkenlerini hazırlama

Önce örnek dosyayı kopyalayın:

```bash
cp .env.example .env
```

`.env` içinde en az şu değerler gerçek değerlerle değiştirilmelidir:

```env
RAILS_MASTER_KEY=...
STRIPE_SECRET_KEY=sk_test_...
STRIPE_OAUTH_CLIENT_ID=ca_...
STRIPE_WEBHOOK_SECRET=whsec_...
```

Active Record encryption anahtarları Stripe access token ve refresh token değerlerini şifrelemek için kullanılır. Geliştirme ortamında boş bırakılmamalıdır. Rails’in önerdiği key setini üretin:

```bash
docker compose run --rm web bin/rails db:encryption:init
```

Komutun ürettiği üç değeri `.env` içine yazın:

```env
ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY=...
ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY=...
ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT=...
```

Gerçek secret, API key veya master key repository’ye commit edilmemelidir. `.env` dosyası `.gitignore` kapsamındadır.

Checkout başarı ve iptal adresleri varsayılan olarak local endpointlerdir:

```env
CHECKOUT_SUCCESS_URL=http://localhost:3000/checkout/success
CHECKOUT_CANCEL_URL=http://localhost:3000/checkout/cancel
```

`.env` değiştiğinde çalışan container’ları yeniden oluşturun:

```bash
docker compose up -d --build web worker
```

## 4. Uygulamayı başlatma

İlk çalıştırmada image’ları build edip tüm servisleri başlatın:

```bash
docker compose up --build
```

Arka planda çalıştırmak için:

```bash
docker compose up -d --build
```

Logları izlemek için:

```bash
docker compose logs -f web worker
```

Container durumunu kontrol edin:

```bash
docker compose ps
curl -i http://localhost:3000/up
```

Beklenen health response `200 OK` olmalıdır. API dokümantasyonu şu adrestedir:

```text
http://localhost:3000/api-docs
```

Migration durumunu kontrol etmek için:

```bash
docker compose exec web bin/rails db:migrate:status
```

Veritabanını ve Redis volume’larını silen komut aşağıdadır; yalnızca tüm local veriyi sıfırlamak istediğinizde kullanın:

```bash
docker compose down -v
```

## 5. Business kaydı oluşturma

Public registration endpoint’i Business ve ona bağlı Doorkeeper OAuth application oluşturur:

```bash
curl -sS -X POST http://localhost:3000/api/v1/businesses \
  -H "Content-Type: application/json" \
  -d '{
    "business": {
      "name": "Kırtasiye AŞ",
      "sms_sender_name": "KIRTASIYE"
    }
  }'
```

Response içinde şu değerler bir kez gösterilir:

- `business.public_id`: demo Checkout akışında metadata’ya yazılabilen uygulama ID’si; webhook tenant çözümlemesi bununla yapılmaz.
- `client_id`: OAuth client ID.
- `client_secret`: OAuth client secret.
- `stripe_setup_url`: Stripe Connect başlangıç endpoint’i.

`client_secret` yalnızca kayıt response’unda gösterildiği için güvenli bir yerde saklayın.

## 6. OAuth access token alma

Client credentials akışıyla token alın:

```bash
curl -sS -X POST http://localhost:3000/api/v1/oauth/token \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "grant_type=client_credentials" \
  -d "client_id=$CLIENT_ID" \
  -d "client_secret=$CLIENT_SECRET" \
  -d "scope=api"
```

Response’taki `access_token` değerini sonraki korumalı endpointlerde kullanın:

```bash
export ACCESS_TOKEN="..."
```

Token olmadan korumalı endpointler ortak error envelope ile `401` döner. OAuth token endpoint’i IP başına rate limitlidir; limit aşılırsa `429`, `Retry-After` ve RateLimit header’ları döner.

## Swagger UI kullanımı

API dokümantasyonunu açın:

```text
http://localhost:3000/api-docs
```

1. Önce Business oluşturup OAuth access token alın.
2. Swagger UI’nin üst kısmındaki `Authorize` butonuna basın.
3. Bearer token alanına access token’ı girin.
4. `Authorize` ile kaydedin.
5. Korumalı endpointlerde `Try it out` → `Execute` kullanın.

OpenAPI server değeri relative `/` olduğu için Swagger, açıldığı origin’i kullanır. Swagger’ı Cloudflare Tunnel üzerinden açarsanız istekler de tunnel HTTPS origin’ine gider; local HTTPS ile tunnel HTTPS arasında mixed-content/CORS problemi oluşmaz.

Swagger’dan Stripe Connect OAuth başlatırken `GET /api/v1/stripe/connect?redirect=false` seçeneğini kullanmak daha uygundur. Bu çağrı `200` ile `authorize_url` döndürür. Normal `GET /api/v1/stripe/connect` ise Stripe’a `302` redirect yapar.

## 7. SMS template ayarlama

Her Business oluşturulurken varsayılan template oluşturulur. Template’i değiştirmek için `{tutar}` placeholder’ı zorunludur:

```bash
curl -sS -X PUT http://localhost:3000/api/v1/sms-template \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "sms_template": {
      "sender": "KIRTASIYE",
      "message": "Ödemeniz alındı: {tutar}"
    }
  }'
```

Template’i okumak için:

```bash
curl -sS http://localhost:3000/api/v1/sms-template \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

`{tutar}` kaldırılırsa endpoint `422` döner. Ödeme sırasında bu placeholder gerçek tutar ve para birimiyle render edilir; örneğin `25.00 TRY`.

## 8. Stripe Connect OAuth bağlantısı

Stripe Dashboard’da platform ayarlarında OAuth redirect URI olarak kullanılacak callback adresi tanımlanmalıdır:

```text
https://YOUR_TUNNEL.trycloudflare.com/api/v1/stripe/connect/callback
```

Önce tunnel kurmak önerilir; çünkü callback URL mevcut request origin’inden oluşturulur. OAuth başlangıcını JSON olarak almak için:

```bash
curl -sS "http://localhost:3000/api/v1/stripe/connect?redirect=false" \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

Response’taki `authorize_url` değerini tarayıcıda açın. Alternatif olarak endpoint’i doğrudan tarayıcıda açarsanız Rails `302` ile Stripe’a yönlendirir:

```text
http://localhost:3000/api/v1/stripe/connect
```

OAuth callback başarılı olduğunda servis Stripe’ın döndürdüğü `stripe_user_id` değerini Business’a bağlı `StripeConnection.stripe_account_id` alanında saklar. Bu değer ileride webhook event’indeki `account` alanıyla karşılaştırılır.

## 9. Cloudflare Tunnel ile webhook erişimi

### Host üzerinde cloudflared

Rails localde `3000` portunda çalışıyorsa:

```bash
cloudflared tunnel --url http://localhost:3000
```

Çıktıdaki HTTPS quick tunnel adresini not edin:

```text
https://random-name.trycloudflare.com
```

### Docker üzerinden cloudflared

Docker Desktop veya OrbStack kullanıyorsanız:

```bash
docker run --rm cloudflare/cloudflared:latest \
  tunnel --url http://host.docker.internal:3000
```

Stripe Dashboard → Event Destinations bölümünde ilgili destination için endpoint’i şu şekilde tanımlayın:

```text
https://random-name.trycloudflare.com/api/v1/webhooks/stripe
```

Destination scope olarak Connected accounts seçin ve en az şu event’i işaretleyin:

```text
checkout.session.completed
```

Uygulama `payment_intent.succeeded` event’ini bu akışta işlemez. Event destination’ın signing secret değerini `.env` içine yazın:

```env
STRIPE_WEBHOOK_SECRET=whsec_...
```

Sonra servisleri yeniden başlatın:

```bash
docker compose up -d --build web worker
```

Webhook geldiğinde web loglarında aşağıdaki POST route’u görülmelidir:

```text
POST /api/v1/webhooks/stripe
```

## 10. Checkout Session oluşturma ve ödeme

Authenticated Checkout endpoint’i telefon toplamak üzere Stripe Checkout Session oluşturur:

```bash
curl -sS -X POST http://localhost:3000/api/v1/checkout-sessions \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "checkout_session": {
      "amount_cents": 2500
    }
  }'
```

`amount_cents`, kuruş cinsindendir. Uygulamadaki minimum değer `2500` olduğundan test için en az `25.00 TRY` gönderilmelidir. Daha düşük değerlerde servis `422` döndürür; Stripe’ın TRY tutarını USD’ye çevirirken uyguladığı minimum limit nedeniyle küçük tutarlar Stripe tarafından da reddedilebilir.

Response’taki Checkout URL’sini tarayıcıda açın:

```json
{
  "checkout_session": {
    "id": "cs_test_...",
    "url": "https://checkout.stripe.com/..."
  }
}
```

Stripe test mode’da başarılı ödeme için şu test kartını kullanabilirsiniz:

```text
Kart numarası: 4242 4242 4242 4242
Son kullanma: gelecekteki herhangi bir tarih
CVC: herhangi üç hane
ZIP: herhangi bir değer
```

Demo Checkout Session oluşturulurken Session ve PaymentIntent metadata’sına yardımcı correlation alanı olarak şu değer yazılır:

```text
business_id = Business.public_id
```

## 11. Webhook doğrulama ve tenant eşleştirme

Webhook controller önce raw body ve `Stripe-Signature` header’ı ile imza doğrulaması yapar. OAuth token aranmaz; Stripe webhook’ları OAuth bearer token göndermez.

Processor sonraki kontrolleri sırayla yapar:

1. Event tipi `checkout.session.completed` olmalı.
2. `payment_status` değeri `paid` olmalı.
3. Event’in üst seviyesindeki `account` ile Business’a bağlı `StripeConnection.stripe_account_id` eşleşmeli.
4. Aktif ödeme template’i ve müşteri telefonu bulunmalı.
5. Idempotent Notification oluşturulmalı ve yalnızca bir SMS job’ı kuyruğa alınmalı.

`metadata.business_id` webhook tenant kaynağı olarak okunmaz. Demo Checkout tarafından eklenmişse yalnızca Stripe tarafında yardımcı correlation verisidir; metadata yokken de Connected Account event’i işlenebilir.

Geçersiz imza, bilinmeyen Business veya account mismatch `400` ile reddedilir. Geçerli event’ler, duplicate olsa bile `202 Accepted` döner:

```json
{
  "accepted": true,
  "duplicate": false,
  "ignored": false
}
```

Aynı ödeme tekrar gönderildiğinde:

```json
{
  "accepted": true,
  "duplicate": true,
  "ignored": false
}
```

## 12. Notification sorgulama

Kendi Business’ınıza ait tüm bildirimleri listeleyin:

```bash
curl -sS http://localhost:3000/api/v1/notifications \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

Tek status filtreleyin:

```bash
curl -sS "http://localhost:3000/api/v1/notifications?status=pending" \
  -H "Authorization: Bearer $ACCESS_TOKEN"

curl -sS "http://localhost:3000/api/v1/notifications?status=sent" \
  -H "Authorization: Bearer $ACCESS_TOKEN"

curl -sS "http://localhost:3000/api/v1/notifications?status=failed" \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

Notification detail endpoint’i telefon, mesaj, provider message ID, ödeme bilgisi ve failure reason alanlarını döndürür:

```bash
curl -sS http://localhost:3000/api/v1/notifications/1 \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

Başka Business’a ait Notification ID’si çağrılırsa kendi Business scope’unda bulunamayacağı için `404` döner.

## 13. Idempotency ve SMS retry davranışı

Webhook idempotency kaynağı veritabanındaki unique constraint’tir:

```text
notifications.stripe_payment_intent_id UNIQUE
```

Duplicate webhook yeni Notification oluşturmaz. `sms_enqueued_at` alanı row lock ile kontrol edildiği için aynı Notification için paralel webhook’lar ikinci Sidekiq job’ı oluşturamaz.

SMS job’ı yalnızca Notification ID’sini alır:

```text
SendSmsJob(notification_id)
```

Mock sender idempotency anahtarı:

```text
notification:<notification_id>
```

Timeout, rate-limit ve geçici provider hataları Sidekiq’nin `retry: 5` ayarına girer. Kalıcı provider hataları doğrudan `failed` olur. Retry’ler tükendiğinde Notification `failed` işaretlenir ve Sentry’ye raporlanır.

## 14. Testleri çalıştırma

Önce test veritabanını hazırla:

```bash
docker compose exec -T -e RAILS_ENV=test -e RACK_ENV=test \
  web bin/rails db:test:prepare
```

Tüm RSpec paketini çalıştır:

```bash
docker compose exec -T -e RAILS_ENV=test -e RACK_ENV=test \
  web bundle exec rspec
```

Belirli güvenilirlik testlerini çalıştır:

```bash
docker compose exec -T -e RAILS_ENV=test -e RACK_ENV=test web \
  bundle exec rspec \
  spec/requests/stripe_webhooks_spec.rb \
  spec/requests/notifications_spec.rb \
  spec/jobs/send_sms_job_spec.rb \
  spec/requests/rate_limits_spec.rb
```

OpenAPI/Swagger çıktısını request spec’lerinden yeniden üret:

```bash
docker compose exec -T -e RAILS_ENV=test -e RACK_ENV=test \
  web bundle exec rake rswag:specs:swaggerize
```

Rswag çıktısı şu dosyaya yazılır:

```text
swagger/v1/swagger.yaml
```

## 15. Beklenen hata kodları

| Durum | HTTP | Açıklama |
| --- | ---: | --- |
| Eksik/geçersiz bearer token | 401 | OAuth doğrulaması başarısız |
| Geçersiz status filtresi | 400 | `pending`, `sent`, `failed` dışında değer |
| Geçersiz Stripe imzası | 400 | `Stripe-Signature` doğrulanamadı |
| Bilinmeyen Business/account mismatch | 400 | Webhook tenant eşleşmesi başarısız |
| Minimum tutarın altında Checkout | 422 | En az 2500 kuruş gönderilmeli |
| Geçersiz SMS template | 422 | `{tutar}` placeholder’ı eksik veya alanlar boş |
| Rate limit | 429 | `Retry-After` ve RateLimit header’ları bulunur |
| Geçerli webhook | 202 | Duplicate olsa bile Stripe retry yapmaz |

## 16. Sorun giderme

### Webhook logu gelmiyor

- Tunnel process’inin çalıştığını kontrol edin.
- Stripe endpoint URL’sinin `/api/v1/webhooks/stripe` ile bittiğini kontrol edin.
- Destination’ın Connected accounts scope’unda olduğunu kontrol edin.
- `checkout.session.completed` event’inin seçili olduğunu kontrol edin.
- `.env` içindeki `STRIPE_WEBHOOK_SECRET` değerinin ilgili destination’a ait olduğunu kontrol edin.
- `.env` değiştiyse `docker compose up -d --build web worker` çalıştırın.

### `HostAuthorization` blocked hosts

Tunnel hostname’i Rails logunda blocked görünüyorsa uygulamanın çalıştığı container’ı yeniden başlatın ve tunnel URL’sini doğru kullandığınızı kontrol edin. Tunnel quick URL’si değiştiğinde Stripe Connect OAuth redirect URI ve webhook endpoint URL’si de yeni hostname’e göre güncellenmelidir.

### Checkout oluşturma `STRIPE_CHECKOUT_FAILED` dönüyor

- `StripeConnection` kaydının mevcut olduğunu kontrol edin.
- Connected Account’ın test mode’da olduğunu kontrol edin.
- `amount_cents` değerinin en az `2500` olduğunu kontrol edin.
- Rails logundaki Stripe error code ve request ID’yi inceleyin.

### Notification oluşuyor ama SMS görünmüyor

- Worker container’ını kontrol edin:

  ```bash
  docker compose logs -f worker
  ```

- Notification status’unu kontrol edin:

  ```bash
  curl -sS http://localhost:3000/api/v1/notifications \
    -H "Authorization: Bearer $ACCESS_TOKEN"
  ```

- `pending` ise Sidekiq worker veya Redis bağlantısını kontrol edin.
- `failed` ise response’taki `failure_reason` ve Sentry event’ini inceleyin.

### Stripe CLI ile hızlı smoke test

Stripe CLI kurulmuşsa webhook forwarding yapılabilir:

```bash
stripe listen --forward-to localhost:3000/api/v1/webhooks/stripe
```

CLI çıktısındaki `whsec_...` değerini geçici olarak `STRIPE_WEBHOOK_SECRET` yapın. `stripe trigger checkout.session.completed` imza doğrulamasını test etmek için kullanılabilir; ancak tenant çözümlemesi Connected Account `event.account` alanına dayandığı için gerçek uçtan uca test Connected Account’a bağlı bir Checkout ödemesiyle yapılmalıdır.
