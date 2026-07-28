# Stripe → SMS Bridge

Multi-tenant Rails API that accepts paid Stripe account events and delivers payment SMS notifications asynchronously.

---

# Uygulama ve Kullanım Rehberi

Bu bölüm, repository içindeki mevcut uygulamayı sıfırdan çalıştırmak, Restricted API Key tabanlı Stripe App bağlantısını kurmak, test Checkout ödemesi üretmek ve webhook → Notification → SMS akışını doğrulamak için hazırlanmıştır.

## 1. Mimari özet

```text
Business registration
  → Portal session veya API JWT
  → Stripe App link code installation
  → Checkout Session
  → Stripe checkout.session.completed webhook
  → Notification (idempotent)
  → SendSmsJob (Sidekiq)
  → SmsSenderFactory
  → VerimorSmsSender
  → MockSmsSender
```

Uygulama şu bileşenlerden oluşur:

- Rails API: JWT Bearer doğrulaması ve webhook kabulü.
- PostgreSQL: Business, Stripe bağlantısı, SMS template ve Notification kayıtları.
- Redis: Sidekiq kuyruğu, rate limit sayaçları ve SMS idempotency anahtarları.
- Sidekiq: SMS gönderimini asenkron olarak yürütür.
- Stripe App Restricted API Key: Business’ın bağlı Stripe hesabında Checkout çağrısı yapar.
- Cloudflare Tunnel: Local Rails sunucusunu Stripe’ın erişebileceği HTTPS endpoint’e açar.

SMS sağlayıcısı bu aşamada gerçek bir HTTP servisi değildir. Akış `VerimorSmsSender → MockSmsSender` şeklinde çalışır. Böylece dışarıdan Verimor servisi simüle edilirken gönderim deterministik kalır. Detaylar için [SMS sağlayıcı entegrasyon dokümanına](docs/sms-provider-integration.md) bakın.

## 2. Gereksinimler

- Docker Desktop veya OrbStack
- Docker Compose
- Stripe test hesabı
- Stripe Apps external test erişimi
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
JWT_SECRET=uzun_ve_rastgele_bir_jwt_imzalama_degeri
STRIPE_APP_SIGNING_SECRET=whsec_app_...
PUBLIC_BASE_URL=https://random-name.trycloudflare.com
```

Active Record encryption anahtarları Rails içindeki şifreli alanlar için kullanılır. Geliştirme ortamında boş bırakılmamalıdır. Rails’in önerdiği key setini üretin:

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

## 5. Verimor portalı: kayıt, giriş ve dashboard

Uygulama kökü Verimor simülasyon panelidir:

```text
http://localhost:3000/register  → yeni Business hesabı
http://localhost:3000/login     → giriş
http://localhost:3000/          → dashboard
```

Kayıt sırasında Business adı, email, en az 8 karakterli şifre ve SMS gönderen adı alınır. Kayıt transaction içinde varsayılan SMS şablonlarını oluşturur. Portal cookie session kullanır; Swagger ve harici API JWT Bearer token kullanır.

Dashboard yalnızca oturumdaki Business’ın kayıtlarını gösterir. Stripe bağlı değilse **Stripe’ı entegre et**, bağlıysa maskelenmiş account ID ve **Entegrasyonu yönet** aksiyonu görünür. API JWT’leri HTML’e yazılmaz; telefon numaraları dashboard’da gösterilmez.

Logout için paneldeki çıkış düğmesi kullanılır; session tamamen temizlenir.

## 6. Stripe App kurulumu (portal akışı)

Stripe App manifest’i `stripe-app/verimor-sms/stripe-app.json` içindedir. Mevcut `Home`, `Customers` ve `CustomerDetails` extension view’ları korunur; Home görünümü Verimor bağlantı panelini gösterir. App’i Stripe’a yüklemek için:

```bash
cd stripe-app/verimor-sms
pnpm install
stripe apps upload
```

Portalda giriş yaptıktan sonra **Stripe’ı entegre et** düğmesi tek kullanımlık bağlantı kodu üretir:

```text
/stripe/install
  → 6 haneli, 10 dakikalık link code
  → Stripe Dashboard’daki Verimor extension
  → fetchStripeSignature(account_id, link_code)
  → POST /api/v1/stripe/ui/link
  → StripeConnection (stripe_account_id)
```

Stripe App klasörü ve manifesti bu backend akışından bağımsızdır. Stripe API çağrıları Business’a ait Restricted API Key ile yapılır. Key ve webhook secret, `/stripe/installation` ekranındaki birleşik credential formundan veya `PUT /api/v1/stripe/credentials` endpoint’inden kaydedilir; Rails Active Record Encryption ile encrypted saklanır ve plaintext olarak response/log/Sentry’ye yazılmaz. Key, bağlı `stripe_account_id` üzerinden Stripe API’de doğrulanır. `STRIPE_APP_SIGNING_SECRET`, yalnızca extension’dan gelen signed request’leri doğrular. Cloudflare quick tunnel adresi değiştiğinde manifestteki `connect-src` adresini güncelleyin. Stripe Event Destination endpoint’i Business’a özel `/api/v1/stripe/webhooks/<webhook_public_id>` olur.

Bu adımların görevleri birbirinden farklıdır:

| Bilgi | Nereden gelir? | Ne için kullanılır? |
| --- | --- | --- |
| App kurulumu | Stripe Dashboard → Apps | App’in hangi Stripe izinleriyle çalışacağını belirler. |
| 6 haneli bağlantı kodu | Verimor portalı | Stripe hesabını doğru Business kaydıyla eşleştirir; 10 dakika ve tek kullanım geçerlidir. |
| `rk_test_...` / `rk_live_...` | App kurulumu sonrası Stripe’ın verdiği Restricted API Key | Rails backend’inin Stripe API’sine ödeme hesabı adına erişmesini sağlar. Key, portalda doğrulanıp encrypted saklanır. |
| Business webhook URL’si | Verimor portalı | Event’in hangi Business’a ait olduğunu endpoint kimliğiyle belirler. |
| `whsec_...` signing secret | Stripe Event Destination | Stripe’dan gelen raw payload’ın imzasını doğrular; API key yerine geçmez. |

Bu nedenle yalnızca App’i kurmak ödeme akışını başlatmaz. Önce hesabı bağlantı koduyla eşleştirmek, sonra App’in ürettiği Restricted API Key’i kaydetmek ve son olarak Business’a özel webhook destination ile signing secret’ı tamamlamak gerekir. Test key’i girildiğinde portal modu **Test/Sandbox**, live key girildiğinde **Live** olarak gösterir. Restricted API key veya signing secret hiçbir zaman HTML response’ta plaintext gösterilmez.

API client ile key kaydetme örneği:

```bash
curl -X PUT http://localhost:3000/api/v1/stripe/credentials \
  -H "Authorization: Bearer ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"stripe_api_key":"rk_test_...","webhook_signing_secret":"whsec_..."}'
```

Key yalnızca bağlı Business’ın `stripe_account_id` hesabında doğrulanır. Başka hesaba ait veya yetkisi yetersiz key kaydedilmez; mevcut key rotasyon başarısız olursa korunur.

Portal ile API JWT farkı:

- Portal: BCrypt password + HttpOnly/SameSite cookie session.
- API: kısa ömürlü JWT Bearer token.
- Stripe App: Restricted API Key + signed account link request.

## 7. JWT API kaydı ve girişi

Swagger ve harici istemciler Business bilgileriyle kısa ömürlü JWT alır:

```bash
curl -sS -X POST http://localhost:3000/api/v1/auth/register \
  -H "Content-Type: application/json" \
  -d '{
    "business": {
      "name": "Kırtasiye AŞ",
      "email": "owner@example.com",
      "sms_sender_name": "KIRTASIYE",
      "password": "Password123!"
    }
  }'
```

Yeni kayıt şifresi tek bir `password` alanıyla gönderilir; en az 8 karakter olmalı ve en az bir büyük harf, bir rakam ve bir özel karakter içermelidir. Response, iki saat geçerli `access_token` döndürür. Mevcut hesabınızla token almak için:

```bash
curl -sS -X POST http://localhost:3000/api/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"owner@example.com","password":"Password123!"}'
```

`access_token` değerini sadece API çağrılarında kullanın:

```bash
export ACCESS_TOKEN="..."
curl -sS http://localhost:3000/api/v1/auth/me -H "Authorization: Bearer $ACCESS_TOKEN"
```

Token olmadan veya süresi dolmuş token ile korumalı endpointler ortak error envelope ile `401` döner. Portal logout işlemi API JWT’sini etkilemez; JWT expiry sonrası istemci yeniden login olur.

## 9. Swagger UI kullanımı

API dokümantasyonunu açın:

```text
http://localhost:3000/api-docs
```

1. Auth altındaki `register` veya `login` endpoint’ini çalıştırın.
2. Swagger UI JWT’yi yalnız aktif browser session’ında tutar.
3. Korumalı endpointlerde `Try it out` → `Execute` kullanın.

OpenAPI server değeri relative `/` olduğu için Swagger, açıldığı origin’i kullanır. Swagger’ı Cloudflare Tunnel üzerinden açarsanız istekler de tunnel HTTPS origin’ine gider; local HTTPS ile tunnel HTTPS arasında mixed-content/CORS problemi oluşmaz.

## 10. SMS template ayarlama

Her Business oluşturulurken her desteklenen event için varsayılan template oluşturulur. Template’i değiştirmek için `{tutar}` placeholder’ı zorunludur:

```bash
curl -sS -X PUT http://localhost:3000/api/v1/sms-templates \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "sender": "KIRTASIYE",
    "templates": {
      "payment_succeeded": {
        "message": "Ödemeniz alındı: {tutar}",
        "active": true
      }
    }
  }'
```

Tüm event şablonlarını okumak için:

```bash
curl -sS http://localhost:3000/api/v1/sms-templates \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

`{tutar}` kaldırılırsa endpoint `422` döner. Ödeme sırasında bu placeholder gerçek tutar ve para birimiyle render edilir; örneğin `25.00 TRY`.

Portaldaki **Webhook SMS şablonları** ekranında şu event’ler ayrı ayrı açılıp kapatılabilir:

```text
checkout.session.completed
checkout.session.expired
payment_intent.payment_failed
charge.refunded
```

Şablon pasif olsa bile webhook teslimatı kaybolmaz; webhook geçmişinde `ignored` durumuyla tutulur.

## 11. Cloudflare Tunnel ile webhook erişimi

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

Portalda `/stripe/installation` ekranında Business’a özel webhook URL’sini kopyalayın. Stripe Dashboard → Workbench → Webhooks bölümünde **Events on your account** seçerek endpoint’i şu şekilde tanımlayın:

```text
https://random-name.trycloudflare.com/api/v1/stripe/webhooks/<webhook_public_id>
```

İlk sürümde şu event’leri işaretleyin:

```text
checkout.session.completed
checkout.session.expired
payment_intent.payment_failed
charge.refunded
account.application.deauthorized
```

`account.application.deauthorized` SMS göndermez; bağlantıyı pasif duruma alır. `payment_intent.succeeded` event’i duplicate başarı SMS’i üretmemesi için ignored olarak loglanır. Event destination’ın signing secret değerini portalda Business webhook ayarlarına kaydedin:

Secret Business bağlantısında encrypted saklanır; global `.env` değişkeni kullanılmaz.

```bash
docker compose up -d --build web worker
```

Webhook geldiğinde web loglarında aşağıdaki POST route’u görülmelidir:

```text
POST /api/v1/stripe/webhooks/<webhook_public_id>
```

## 13. Checkout Session oluşturma ve ödeme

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

## 14. Webhook doğrulama ve tenant eşleştirme

Webhook controller önce raw body ve `Stripe-Signature` header’ı ile imza doğrulaması yapar. JWT aranmaz; Stripe webhook’ları API Bearer token göndermez.

Processor sonraki kontrolleri sırayla yapar:

1. URL’deki `webhook_public_id` ile aktif `StripeConnection` bulunmalı.
2. Bu bağlantının encrypted signing secret’ı ile raw body imzası doğrulanmalı.
3. Event tipi desteklenen ödeme event’lerinden biri olmalı.
4. `checkout.session.completed` için `payment_status=paid` olmalı.
5. `event.account` varsa Business’a bağlı `stripe_account_id` ile eşleşmeli; yoksa event reddedilmemeli.
6. İlgili event template’i aktif ve müşteri telefonu mevcut olmalı.
7. Event tipi + kaynak ID unique kuralıyla idempotent Notification oluşturulmalı.

`metadata.business_id` webhook tenant kaynağı olarak okunmaz. Demo Checkout tarafından eklenmişse yalnızca Stripe tarafında yardımcı correlation verisidir; metadata yokken de event işlenebilir.

Geçersiz imza, bilinmeyen webhook public ID veya mevcutsa account mismatch `400` ile reddedilir. Geçerli event’ler, duplicate olsa bile `202 Accepted` döner:

```json
{
  "accepted": true,
  "duplicate": false,
  "ignored": false
}
```

Aynı event tekrar gönderildiğinde:

```json
{
  "accepted": true,
  "duplicate": true,
  "ignored": false
}
```

## 15. Notification sorgulama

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

curl -sS "http://localhost:3000/api/v1/notifications?status=waiting_for_credit" \
  -H "Authorization: Bearer $ACCESS_TOKEN"

Telefon veya ödeme kimliği ile arama yapabilirsiniz:

```bash
curl -sS "http://localhost:3000/api/v1/notifications?phone=530555&payment_id=pi_123" \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```
```

Notification detail endpoint’i telefon, mesaj, provider message ID, ödeme bilgisi ve failure reason alanlarını döndürür:

```bash
curl -sS http://localhost:3000/api/v1/notifications/1 \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

Başka Business’a ait Notification ID’si çağrılırsa kendi Business scope’unda bulunamayacağı için `404` döner.

Portalda kredi nedeniyle bekleyen SMS’ler ayrı ekrandan yönetilir:

```text
GET  /notifications/waiting-for-credit
POST /notifications/waiting-for-credit/retry
POST /notifications/:id/retry-credit
```

Toplu işlem yalnızca mevcut kredi kapasitesi kadar en eski SMS’i kuyruğa alır. API tarafında bu aşamada retry endpoint’i bulunmaz.

## 16. Idempotency ve SMS retry davranışı

Webhook idempotency kaynağı event tipi ve kaynak ID’si üzerindeki veritabanı unique constraint’leridir:

```text
business_id + stripe_event_type + stripe_resource_id UNIQUE
stripe_payment_intent_id + stripe_event_type UNIQUE
```

Duplicate webhook yeni Notification oluşturmaz. `sms_enqueued_at` alanı row lock ile kontrol edildiği için aynı Notification için paralel webhook’lar ikinci Sidekiq job’ı oluşturamaz. Farklı event türleri için ayrı aktif şablonlar varsa aynı ödeme için ayrı event SMS’leri oluşturulabilir.

SMS job’ı yalnızca Notification ID’sini alır:

```text
SendSmsJob(business_id, notification_id)
```

Mock sender idempotency anahtarı:

```text
notification:<notification_id>
```

Demo kredi bakiyesi her Business için ayrıdır. Dashboard’daki `+2 demo kredi ekle` butonu bakiyeyi artırır; her SMS Notification’ı için bir kredi ayrılır. Kredi yoksa provider çağrılmaz ve Notification `waiting_for_credit` durumuna alınır. Kredi eklendiğinde kullanıcı bekleyen SMS’leri şimdi kuyruğa almayı veya daha sonra göndermeyi seçebilir.

Timeout, rate-limit ve geçici provider hataları Sidekiq’nin `retry: 5` ayarına girer. Kalıcı provider hataları doğrudan `failed` olur. Retry’ler tükendiğinde Notification `failed` işaretlenir ve Sentry’ye raporlanır.

## 17. Testleri çalıştırma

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

## 18. Beklenen hata kodları

| Durum | HTTP | Açıklama |
| --- | ---: | --- |
| Eksik/geçersiz bearer token | 401 | JWT doğrulaması başarısız |
| Geçersiz status filtresi | 400 | `pending`, `sent`, `failed`, `waiting_for_credit` dışında değer |
| Geçersiz Stripe imzası | 400 | `Stripe-Signature` doğrulanamadı |
| Bilinmeyen Business/account mismatch | 400 | Webhook tenant eşleşmesi başarısız |
| Minimum tutarın altında Checkout | 422 | En az 2500 kuruş gönderilmeli |
| Geçersiz SMS template | 422 | `{tutar}` placeholder’ı eksik veya alanlar boş |
| Rate limit | 429 | `Retry-After` ve RateLimit header’ları bulunur |
| Geçerli webhook | 202 | Duplicate olsa bile Stripe retry yapmaz |

## 19. Sorun giderme

### Webhook logu gelmiyor

- Tunnel process’inin çalıştığını kontrol edin.
- Stripe endpoint URL’sinin `/api/v1/stripe/webhooks/<webhook_public_id>` ile bittiğini kontrol edin.
- Destination’ın **Events on your account** scope’unda olduğunu kontrol edin.
- `checkout.session.completed` event’inin seçili olduğunu kontrol edin.
- Portalda kaydedilen signing secret’ın ilgili destination’a ait olduğunu kontrol edin.

### `HostAuthorization` blocked hosts

Tunnel hostname’i Rails logunda blocked görünüyorsa uygulamanın çalıştığı container’ı yeniden başlatın ve tunnel URL’sini doğru kullandığınızı kontrol edin. Tunnel quick URL’si değiştiğinde Stripe App manifestindeki `connect-src` ve webhook endpoint URL’si yeni hostname’e göre güncellenmelidir.

### Checkout oluşturma `STRIPE_CHECKOUT_FAILED` dönüyor

- `StripeConnection` kaydının mevcut olduğunu kontrol edin.
- Stripe hesabının test mode’da olduğunu kontrol edin.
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
- `waiting_for_credit` ise önce demo kredi ekleyin, ardından bildirimler ekranından bekleyenleri tek tek veya toplu şekilde kuyruğa alın.
- `failed` ise response’taki `failure_reason` ve Sentry event’ini inceleyin.

### Stripe CLI ile hızlı smoke test

Stripe CLI kurulmuşsa webhook forwarding yapılabilir:

```bash
stripe listen --forward-to localhost:3000/api/v1/stripe/webhooks/<webhook_public_id>
```

CLI çıktısındaki `whsec_...` değerini geçici olarak portalda ilgili Business’ın signing secret alanına kaydedin. `stripe trigger checkout.session.completed` imza doğrulamasını test etmek için kullanılabilir; gerçek uçtan uca test Business hesabında oluşturulan Checkout ödemesiyle yapılmalıdır.
