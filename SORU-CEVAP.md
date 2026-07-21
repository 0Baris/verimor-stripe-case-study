********

**S:Webhookları nasıl local ortamda test ettin?**

*C:Aslında webhook yönetimini kendi projelerimde (Voxx - [Terra Health API](https://docs.tryterra.co/unified-api/integration-setup/setting-up-data-destinations/webhooks) ve Saywize - [Polar Payment](https://polar.sh/)) çokça yaptığımdan dolayı direkt Cloudflare Tunnel kullandım localdeki webhook test ederken asıl problem sürekli yenilenen URLler rastgele olduğundan dolayı o kısım zorluyor*

***Kullanım: Docker'ı bulunan herhangi bir bilgisayarda kurulum gerekmeden tek tıkla açılıyor***

```bash

docker run --rm cloudflare/cloudflared:latest tunnel --url http://host.docker.internal:{PORT}

```

********

## Webhook Yönetimi

**S:Webhooklar hangi yöntemi kullandın *account* mu yoksa *metadata* mı?**

*C:Webhook çözümlemesinde yalnızca account alanını kullanıyorum. Stripe Connect OAuth callback’i sırasında dönen `stripe_user_id` değerini Business’a bağlı `StripeConnection.stripe_account_id` alanında saklıyorum. Connected Account’tan gelen webhook event’inde bulunan `account` alanı bu Stripe account ID’sine karşılık geliyor.

Checkout’u her zaman bizim servisimiz oluşturmadığı için `metadata.business_id` değerini tenant kaynağı olarak kullanmıyorum. Webhook geldiğinde Business’ı doğrudan `event.account` → `StripeConnection.stripe_account_id` eşleşmesiyle buluyorum. Ardından:
```text
event.account == stripe_connection.stripe_account_id
```

kontrolünü yapıyorum. Business bulunamazsa `UNKNOWN_WEBHOOK_BUSINESS` hatası dönüyor; Notification ve SMS job oluşturulmuyor.*

![Buradaki Account ID kısmı](docs/image/stripe-account.png)
  

```bash
{
  "id": "evt_1TvPoMK2vSskVXfoZ0sn4zLD",
  "object": "event",
  "account": "acct_1TvPN9K2vSskVXfo", --- servisimizdeki -stripe_account_id- datası
  "api_version": "2026-06-24.dahlia",
  "context": "acct_1TvPN9K2vSskVXfo",
  "created": 1784587042,
  "data": {
    "data": "data",
    "metadata": {  data  },
  },
  "livemode": false,
  "pending_webhooks": 1,
  "request": {
  "id": null,
  "idempotency_key": null,
  "type": "checkout.session.completed"
}

```

*Saywize Projesinden metadata kullanım örneği.*

![Saywize Metadata Örneği](docs/image/saywize-metadata.png)

********

**S:SMS gönderiminde neden gerçek bir API kullanmadın?**
*Burada düşündüğüm şeyi aslında AI ile daha iyi açıklayabildiğim için dokümanı AI ile oluşturttum.*

*C:Bu kararın teknik gerekçesi ve gelecekteki `VerimorSmsSender` entegrasyon sözleşmesi [SMS sağlayıcı entegrasyon dokümanında](docs/sms-provider-integration.md) açıklanmıştır.*

********

**S:Neden bu mimari?**

*C:Mevcut şirketimde çalıştığım projelerde ve kendi projelerim hepsinde Clean Code, Separation of Concerns gibi prensiplere dikkat ediyorum mevcut çağımızdaki agentic kodlama araçlarının hepsi bir noktada çok fazla gereksiz kod önermekte ve yazmakta bu yüzden aslında bu projede kullandığım mimari NestJS tarafındaki mimarime olduğunca benzetmeye çalıştım şu anki tek farkı sanırım servis katmanımızın arkasında bir repo katmanı gelmemesi.*

********

**S:Kimlik doğrulamada neyi seçtin, neden?**

*C:Kimlik doğrulamada OAuth ile giriş yapma yolunu seçtim ve Doorkeeper kütüphanesini kullandım dokümanda yazana göre aslında sanırım bu paket dolaylı yoldan önerilmiş, _Tercihimiz OAuth2 (`client_credentials`); hazır bir kütüphane kullanabilirsin._ Doorkeeper burada aslında OAuth Server gibi kullanılıyormuş onuda öğrenmiş oldum fakat API Key'de kullanılabilirdi task'ın scopeuna baktığımız zaman şu anlık doğrudan alıp sisteme entegre gibi düşünürsek API Key ile yapıp testleri hızlıca bitirip mevcut sistemimize daha hızlı entegre edebilirdik*

********

**S:Bir işletmenin diğerinin verisine erişmediğinden nasıl emin olabiliriz?**

*C:Öncelikle her bir işletme kendi access_token'i üzerinden yetkilendiriliyor yani buradaki güvenilir kaynağımız business_id değil access_token'a bağlı olan Business oluyor bu sayede her endpoint sorgusu [current_business](app/controllers/application_controller.rb) ilişkisi üzerinden yapılıyor bu sayede farklı bir business_id'si veya farklı bir notification_id'si üzerinden sorgu yapılamıyor ayrıca şu anda her webhook olayı [.env](.env.example) içerisinde bulunan stripe_webhook_secret ile doğrulanıyor ardından sonraki aşamalara geçiyor [Webhook yönetiminin detayları](#webhook-yönetimi), [İlgili Test Dosyası](spec/requests/stripe_webhooks_spec.rb)*

********

**S:Aynı ödemeye ikinci bir SMS gitmesini nasıl engelledin?**

C:Aynı ödemeye ikinci SMS gitmemesinin ilk önlemini webhook tarafında duplicate webhook takibini *stripe_payment_intent_id* parametresini kullanarak yaptım bir webhook tekrardan geldiği takdirde aşağıda bulunan senaryolar gerçekleşiyor ardından her bildirimi *sms_enqueued_at* kilitleyerek kontrol ediyorum, aynı notification için paralel veya duplicate webhooklarda yalnızca bir sms görevi kuyruğa alınıyor. İkinci katman ise SMS gönderme tarafında Notification ID’den üretilen idempotency key’i kullanıyor: *notification:<notification_id>* Mock servisimiz bu anahtarı redise kaydediyor ve hata olma durumunda workerımız retry sırasında redis anahtarı olduğundan ikinci sms göndermiyor. Buradaki iki senaryo sayesinde ikincil bir sms gönderimi engelleniyor.

*İlk Gelişi*

```json
{
"accepted": true,
"duplicate": false,
"ignored": false
}
```

*İkinci Gelişi*

```json
{
"accepted": true,
"duplicate": true,
"ignored": false
}
```

********

**S:SMS sağlayıcı hata verdiğinde ne oluyor?**

*C:Workerımız hataları öncelikle ikiye ayırıyor geçici hataları örneğin rate limit 429 veya geçici server 500 hataları için worker belirtilen miktar kadar örneğin ilk deneme sonrası retry:5 ise 5 kere tekrardan deniyor bu denemeler sonrasında yine başaramazsa -failed- olarak işaretliyor ama kalıcı 400 gibi bir hataysa tekrar deneme yapılmıyor ve notificationın durumunu -failed- olarak işaretleyip boşuna processleri yormadan işlemi sonlandırıyor.*

********

**S:Nerede ödünleşme yaptın, hangi varsayımlara dayandın?**

*C:Ödün yaptığım yerler aslında başarılı ödeme işlemleri örneğin -checkout.session.completed- bunları işledim, gerçek SMS sağlayıcısına sahip olmadığım için bunu mocklamak durumunda kaldım ayrıca repository katmanı oluşturmadım proje kapsamı küçük olduğundan ama repository katmanı normalde gerekebilirdi proje canlıya çıkmadan önce Stripe event kapsamı genişletilebilirdi ve daha kapsamlı testler yazılabilirdi*

********

**S:Vaktin olsa neyi düzeltir, üretime almadan önce neyi değiştirirdin?**

C:Projeyi potansiyel bir Verimor entegresi olarak düşündüğümde, bir arayüze entegre edilebilirdi. Daha çeşitli webhook olayları takip edilip işlenebilirdi. Örneğin abonelik veya iade işlemlerinde “-x tutar kartınıza iade edilmek üzere bankaya iletilmiştir” gibi farklı senaryolar oluşturulabilirdi.

Artık her alanda olan yapay zekayı otomatik şablon oluşturma gibi alanlarda da kullanabilirdik. Doğrudan sadece bu servisin olması bugünün dünyasında yeterli olmayabilir. Daha detaylı bir dokümantasyon hazırlanabilir, bu dokümantasyona agent’ların erişimi kolaylaştırılabilir ve n8n gibi low-code araçlarıyla entegrasyonlar düşünülebilirdi.
