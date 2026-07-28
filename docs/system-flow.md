# Verimor Portal Akışı

```mermaid
flowchart TD
  A["Verimor Portal'a kayıt / giriş"] --> B["Dashboard"]
  B --> C{"Stripe hesabı bağlı mı?"}

  C -->|Hayır| D["Stripe'ı entegre et"]
  D --> E["6 haneli bağlantı kodu oluşturulur"]
  E --> F["Stripe Dashboard'da Verimor App açılır"]
  F --> G["6 haneli kod girilir"]
  G --> H["Stripe hesabı Verimor Business'a bağlanır"]

  H --> I["Portal: Entegrasyonu yönet"]
  C -->|Evet| I

  I --> J["Restricted API Key girilir"]
  J --> K["Key doğrulanır ve şifreli saklanır"]
  K --> L["Business'a özel webhook URL gösterilir"]
  L --> M["Stripe Dashboard'da Event Destination oluşturulur"]
  M --> N["Webhook signing secret portala girilir"]
  N --> O["Entegrasyon hazır"]

  O --> P["Test Checkout oluştur"]
  P --> Q["Müşteri ödemeyi tamamlar"]
  Q --> R["Stripe webhook'u Verimor'a gönderir"]
  R --> S["Bildirim kaydı oluşur"]
  S --> T{"Demo kredi var mı?"}

  T -->|Evet| U["SMS kuyruğa alınır ve gönderilir"]
  T -->|Hayır| V["SMS kredi bekliyor durumuna alınır"]
  V --> W["Kredi bekleyen SMS'leri yönet"]
  W --> X["Demo kredi ekle"]
  X --> Y["Manuel veya otomatik gönderim seç"]
  Y --> U

  U --> Z["Bildirimler ve Webhooklar ekranından sonucu izle"]
```

## Portalda Kullanıcının İzlediği Sıra

1. Verimor hesabına kayıt olur veya giriş yapar.
2. Dashboard'dan Stripe entegrasyonunu başlatır.
3. Oluşan 6 haneli kodu Stripe Dashboard içindeki Verimor App'e girer.
4. Restricted API Key'i ve webhook signing secret'ı portalda kaydeder.
5. Portalın verdiği Business'a özel webhook URL'sini Stripe Event Destination olarak ekler.
6. Test Checkout ile ödeme yapar.
7. SMS sonucu Bildirimler ve Webhooklar ekranından izlenir.
8. Kredi yoksa SMS, kredi bekleyenler ekranında bekler; kredi eklendikten sonra gönderim başlatılır.
