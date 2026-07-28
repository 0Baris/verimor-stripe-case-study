# SMS Sağlayıcı Entegrasyonu

## Neden bu aşamada gerçek bir SMS API’si kullanılmadı?

Aktif olarak geliştirdiğim projede NetGSM hesabının açılmasını yaklaşık 2,5–3 aydır bekliyorum. Hesap ve gerçek API bilgileri hazır olmadan dış sağlayıcıya güvenilir bir entegrasyon testi yapmak mümkün değildi.

Bu nedenle SMS gönderimini ertelemek yerine `MockSmsSender` katmanını kullandım. Mock servis yalnızca test kolaylığı için yazılmış bir stub değildir; gerçek bir SMS sender gibi aynı servis sözleşmesini uygular. Böylece webhook, Sidekiq job, retry, idempotency ve Notification durum akışı gerçek sağlayıcıdan bağımsız olarak test edilebilir.

## Mevcut akış

```text
Stripe webhook
  → Notification
  → SendSmsJob
  → SmsSenderFactory
  → VerimorSmsSender
  → MockSmsSender
```

Uygulama dışarıdan Verimor servisi gibi davranır. `VerimorSmsSender` şu anda aynı sender sözleşmesini koruyarak gerçek HTTP çağrısı yerine `MockSmsSender` delegasyonu yapar.

`SendSmsJob` kuyruğa yalnızca Notification ID’sini koyar. Telefon numarası ve mesaj gövdesi job payload’ına yazılmaz.

`MockSmsSender`, `notification:<notification_id>` idempotency anahtarını Redis’te saklar. Aynı Notification yeniden işlense bile ikinci bir provider message ID üretilmez ve ikinci SMS gönderilmiş sayılmaz.

Gönderim davranışı gerçek provider akışına göre modellenmiştir:

- Başarılı gönderim Notification’ı `sent` yapar ve `provider_message_id` ile `sent_at` alanlarını doldurur.
- Timeout, geçici provider hatası ve rate-limit hatası exception olarak yeniden fırlatılır. Sidekiq bunları 5 denemeye kadar exponential backoff ile tekrarlar.
- Kalıcı provider hatası Notification’ı hemen `failed` yapar.
- Retry denemeleri tükenirse Notification `failed` yapılır ve failure reason kaydedilir.

## Gerçek Verimor API’si geldiğinde nasıl eklenir?

Gerçek credential geldiğinde webhook veya Notification akışını değiştirmeye gerek yoktur. Mevcut `VerimorSmsSender` adapter’ı, `MockSmsSender` delegasyonu yerine HTTP çağrısını aynı sözleşmeyle uygulamalıdır:

```ruby
VerimorSmsSender.call(
  notification: notification,
  idempotency_key: "notification:#{notification.id}",
)
```

Adapter aşağıdaki kurallara uymalıdır:

1. Provider credential’larını güvenli bir secret/env kaynağından okur; API key’i loglamaz.
2. Provider’ın beklediği HTTP isteğini oluşturur ve mümkünse `idempotency_key` değerini provider idempotency alanına gönderir.
3. Başarılı 2xx cevaptan provider message ID’sini çıkarıp `SmsProvider::Result` döndürür.
4. Timeout, bağlantı problemi, HTTP 429 ve HTTP 5xx hatalarında `SmsProvider::TemporaryError` veya `SmsProvider::RateLimitedError` raise eder.
5. Kalıcı HTTP 4xx hatalarında `SmsProvider::PermanentError` raise eder.
6. Telefon numarası ve SMS metnini loglara veya Sentry tag’lerine yazmaz.

Entegrasyon tamamlandığında yalnızca `VerimorSmsSender` içindeki delegasyon değiştirilir:

```ruby
VerimorSmsSender.call(notification:, idempotency_key:)
```

`SendSmsJob`, Stripe webhook’u, Notification modeli, retry ayarları ve API contract’ı aynı kalır. Bu yüzden ekstra bir HTTP config endpoint’i veya Business başına provider mapping ayarı gerekmeyecektir.

## Test yaklaşımı

Gerçek HTTP adapter’ı devreye alındığında credential olmadan adapter contract testleri yazılmalıdır:

- 2xx response → provider message ID.
- Timeout, 429 ve 5xx → retryable provider exception.
- Kalıcı 4xx → `PermanentError`.
- Aynı idempotency key → tek provider çağrısı/tek SMS.
- API key, telefon ve mesaj içeriği log/Sentry çıktısında bulunmamalı.

## Mülakat cevabı

**S: SMS gönderiminde neden gerçek bir API kullanmadın?**

**C:** Aktif olarak geliştirdiğim projede NetGSM hesabının açılmasını yaklaşık 2,5–3 aydır bekliyorum. Bu nedenle doğrudan SMS API’siyle test edemedim; dışarıdan Verimor servisi gibi davranan `VerimorSmsSender → MockSmsSender` akışını güvenilir ve deterministik şekilde kurdum. Gerçek credential geldiğinde yalnızca sender adapter’ı HTTP çağrısıyla değişecek; webhook, job veya API tarafında ekstra ayar gerekmeyecek.
