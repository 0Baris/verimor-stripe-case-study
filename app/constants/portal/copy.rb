module Portal
  module Copy
    FLASH = {
      REGISTRATION_SUCCESS: "Verimor hesabınız oluşturuldu.",
      LOGIN_INVALID: "Email veya şifre hatalı.",
      LOGIN_RATE_LIMITED: "Çok fazla giriş denemesi. Biraz sonra tekrar deneyin.",
      LOGGED_OUT: "Oturum kapatıldı.",
      CSRF_EXPIRED: "Formun güvenlik süresi doldu. Lütfen tekrar giriş yapın.",
      STRIPE_NOT_CONNECTED: "Stripe entegrasyonu bulunamadı.",
      API_KEY_SAVED: "Stripe Restricted API Key kaydedildi.",
      WEBHOOK_SECRET_SAVED: "Stripe webhook signing secret kaydedildi.",
      CREDENTIALS_SAVED: "Stripe credential’ları kaydedildi.",
      INTEGRATION_CLEANED: "Stripe entegrasyonu temizlendi. Yeni bağlantı başlatabilirsiniz.",
      CLEANUP_CONFIRMATION_REQUIRED: "Temizleme işlemi için TEMİZLE yazmalısınız.",
      SMS_TEMPLATE_SAVED: "SMS şablonu güncellendi.",
      WEBHOOK_TEMPLATES_SAVED: "Webhook SMS ayarları güncellendi.",
      INVALID_NOTIFICATION_STATUS: "Geçersiz bildirim durumu.",
      CREDIT_RETRY_QUEUED: "%{count} SMS yeniden kuyruğa alındı.",
      CREDIT_RETRY_QUEUED_WITH_REMAINING: "%{queued} SMS kuyruğa alındı; %{remaining} SMS kredi beklemeye devam ediyor.",
      CREDIT_RETRY_NO_CAPACITY: "Kuyruğa alınacak kredi yok. %{remaining} SMS beklemeye devam ediyor.",
      CREDIT_RETRY_NOOP: "Bu SMS zaten kuyruğa alınmış veya yeniden gönderilebilir durumda değil.",
      CREDIT_RETRY_EXPIRED: "Süresi dolan SMS otomatik veya manuel olarak kuyruğa alınamaz.",
      INVALID_CREDIT_WAITING_AGE: "Geçersiz maksimum bekleme süresi.",
    }.freeze

    STATUS_LABELS = {
      "pending" => "Bekliyor",
      "sent" => "Gönderildi",
      "failed" => "Başarısız",
      "waiting_for_credit" => "Kredi bekliyor",
    }.freeze

    STATUS_BADGE_CLASSES = {
      "pending" => "text-bg-warning",
      "sent" => "text-bg-success",
      "failed" => "text-bg-danger",
      "waiting_for_credit" => "text-bg-info",
    }.freeze

    WEBHOOK_STATUS_LABELS = {
      "received" => "Alındı",
      "verified" => "Doğrulandı",
      "processed" => "İşlendi",
      "ignored" => "Yoksayıldı",
      "duplicate" => "Duplicate",
      "rejected" => "Reddedildi",
      "failed" => "Başarısız",
    }.freeze

    ONBOARDING = {
      BUSINESS_READY: "Business hesabı hazır",
      STRIPE_APP_LINKED: "Stripe App hesabı eşleştirildi",
      API_KEY_VERIFIED: "Restricted API Key doğrulandı",
      WEBHOOK_URL_CREATED: "Business webhook URL’si oluşturuldu",
      WEBHOOK_SECRET_CONFIGURED: "Webhook signing secret kaydedildi",
      FIRST_WEBHOOK_RECEIVED: "İlk ödeme webhook’u alındı",
      FIRST_SMS_SENT: "İlk SMS teslim edildi",
    }.freeze

    NOT_FOUND_TITLE = "Kayıt bulunamadı"
    NOT_FOUND_MESSAGE = "Bu kayıt hesabınıza ait değil veya artık mevcut değil."
    NOT_FOUND_BACK = "Bildirimlere dön"
    DEMO_CREDITS_ADDED = "%{amount} demo kredi eklendi."
    DEMO_CREDIT_TEST_BUTTON = "+2 demo kredi ekle"
    DEMO_CREDITS_REMOVED = "Demo kredileri silindi."
    DEMO_CREDIT_WARNING_TITLE = "Demo krediniz bulunmamaktadır."
    DEMO_CREDIT_WARNING_MESSAGE = "SMS gönderimi kredi ekleyene kadar durduruldu."
    PENDING_NOTIFICATION_TITLE = "Bekleyen bildirimler var"
    PENDING_NOTIFICATION_MESSAGE = "%{count} SMS gönderim kuyruğunda bekliyor."

    CREDIT_RETRY = {
      PROMPT_TITLE: "Krediniz eklendi.",
      PROMPT_MESSAGE: "Bekleyen %{count} SMS bulunuyor. Kredi bekleyenler ekranına gidip gönderimi başlatabilirsiniz.",
      NOW: "Şimdi gönder",
      LATER: "Daha sonra",
      WAITING_TITLE: "Kredi bekleyen SMS’ler",
      WAITING_MESSAGE: "%{count} SMS kredi eklendiğinde yeniden gönderilebilir.",
      RETRY_ALL: "Bekleyenlerin hepsini gönder",
      VIEW_WAITING: "Bekleyenleri görüntüle",
      RETRY_SINGLE: "Tekrar kuyruğa al",
      WAITING_DETAIL: "Kredi ekledikten sonra bu SMS’i yeniden kuyruğa alabilirsiniz.",
      AUTO_SEND_ENABLED: "Otomatik gönderim açık. Uygun yaştaki SMS’ler kredi bulunduğunda otomatik kontrol edilir.",
      AUTO_SEND_DISABLED: "Otomatik gönderim kapalı. SMS’ler yalnızca manuel retry ile kuyruğa alınır.",
      QUEUED_LABEL: "Kuyrukta",
      EXPIRED_LABEL: "Süresi doldu",
      WAITING_LABEL: "Kredi bekliyor",
    }.freeze

    INTEGRATION = {
      READY_TITLE: "Entegrasyon hazır",
      SETUP_TITLE: "Kurulum tamamlanıyor",
      READY_MESSAGE: "Stripe API erişimi ve webhook doğrulaması yapılandırıldı. Test Checkout oluşturarak akışı doğrulayabilirsiniz.",
      SETUP_MESSAGE: "API key ve webhook secret farklı güvenlik amaçlarına sahiptir; ikisini de ayrı ayrı tamamlamanız gerekir.",
      NOT_CONNECTED: "Ödeme event’lerini alabilmek için Stripe hesabınızı bağlayın.",
      API_KEY_DESCRIPTION: "Stripe App kurulumu sırasında Stripe’ın bu hesap için oluşturduğu Restricted API Key’i buraya girin.",
      WEBHOOK_DESCRIPTION: "Webhook, Stripe’ın ödeme sonucunu Verimor’a göndermesidir.",
    }.freeze
  end
end
