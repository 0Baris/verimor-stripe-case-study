# Ev Ödevi — Ödeme Sonrası SMS Bildirim Köprüsü

Merhaba, öncelikle vakit ayırdığın için teşekkürler.

Aşağıda seni bekleyen görevi anlattık. Amacımız bitmiş, kusursuz bir ürün görmek değil; bir entegrasyon problemini nasıl ele aldığını, hangi kararları neden verdiğini ve kodun nasıl bir şey olduğunu görmek. Görüşmede zaten oturup birlikte bakacağız, o yüzden "her şeyi yapmış olmak" yerine yaptıklarını iyi yapmana ve neden öyle yaptığını anlatabilmene bakıyoruz.

Kabaca yarım günlük (4–5 saat) bir iş olarak tasarladık. Teslim için 2 günün var.

## Kısaca ne yapıyoruz

Biz bir SMS/telekom altyapısıyız. Müşterilerimiz kendi son müşterilerine SMS atmak için bizi kullanan işletmeler — bir e-ticaret sitesi, bir kurs merkezi, bir servis firması, fark etmez.

Senden istediğimiz şey, bu işletmelerin **kendi müşterilerine** otomatik bilgilendirme SMS'i atmasını sağlayan küçük bir aracı servis. Somut örnek: bir işletme Stripe üzerinden başarılı bir ödeme aldığında, ödemeyi yapan kişiye "Ödemeniz alındı" tarzı bir SMS gitsin. İşletme bunu tek tek elle yapmak istemiyor; senin yazdığın servis araya girip halletsin.

Yani ortada üç taraf var:

- **İşletme** — bizim müşterimiz. Kendi Stripe hesabı, kendi SMS başlığı ve mesaj metni var.
- **Son müşteri** — ödemeyi yapan, SMS'i alan kişi.
- **Senin servisin** — ikisinin arasındaki köprü.

Dikkat: servis aynı anda **birden fazla işletmeye** hizmet veriyor. Yani çok kiracılı (multi-tenant) bir şey yazıyorsun; bir işletmenin verisi başka bir işletmeye sızmamalı. Bu bizim için önemli, çünkü gerçek hayatta da tam olarak bu durumdayız.

## Neden Stripe

Ödeme tarafında gerçek bir servisle çalışmanı istiyoruz ki webhook, imza doğrulama, tekrar gelen olaylar gibi gerçek dünyanın dertleriyle uğraşasın. Stripe'ı seçmemizin tek sebebi, ücretsiz test modunun bütün bunları sunması. Test anahtarlarıyla çalışacaksın (`sk_test_...`), gerçek para hiçbir aşamada işin içine girmiyor.

Webhook'u yerelde denemek için Stripe'ın senin makinene ulaşabilmesi lazım. Bunun için ya `ngrok` ile localhost'u dışarı açarsın (Stripe'a ngrok adresini webhook olarak verirsin), ya da Stripe CLI'nin `stripe listen --forward-to` komutunu kullanırsın — ikincisi imza sırrını da hazır veriyor. Hangisini kullandığın önemli değil, kurulumu README'de iki satırla yaz yeter.

SMS tarafında ise gerçek bir HTTP SMS API'sine bağlanabilir ya da basit bir mock yazabilirsin — hangisini seçtiğin senin kararın, sadece nedenini yaz.

## Bir örnek üzerinden gidelim

Diyelim müşterimiz "Kırtasiye AŞ". Yaşanacaklar şöyle:

1. **Kurulum.** Kırtasiye AŞ senin yazdığın arayüze giriyor ve Stripe entegrasyonunu kuruyor. Önce OAuth2 ile bağlanmayı deniyoruz; o mümkün değilse API key girerek kuruyor. Kurulum bittiğinde artık bu işletmenin Stripe hesabına senin servisin ulaşabiliyor.
2. **Şablon.** Aynı arayüzde SMS ayarlarını belirliyor: gönderici başlığı (ör. "KIRTASIYE") ve mesaj metni (ör. "Sayın müşterimiz, {tutar} TL ödemeniz alınmıştır. Teşekkürler.").
3. **Test siparişi.** Kurulumu denemek için bir ödeme yapılıyor — Stripe'ın test kartıyla küçük bir tutar. **Bu ödeme sayfası senin asıl işinin parçası değil.** Basit bir demo checkout sayfası olabilir, hatta Stripe'ın hazır Checkout ekranını kullanabilirsin. Orası bizi ilgilendirmiyor; tek amacı gerçek bir "ödeme başarılı" olayı üretmek.
4. **Bildirim.** Ödeme geçince Stripe senin servisine webhook atıyor. Servis olayın Kırtasiye AŞ'ye ait olduğunu buluyor, imzayı doğruluyor, tutarı ve müşterinin telefonunu çıkarıyor, ve Kırtasiye AŞ'nin başlığı/şablonuyla son müşteriye SMS'i gönderiyor.
5. Gönderilen her bildirimin durumu (bekliyor / gönderildi / başarısız) kayıt altında ve sorgulanabilir.

Buradaki ince nokta 4. adımda: gelen webhook'un hangi işletmeye ait olduğunu nasıl anlayacaksın? İşletme başına ayrı bir webhook adresi mi, Stripe Connect'in `account` alanı mı, `metadata` mı? Bu senin vereceğin bir tasarım kararı. Doğrusu bir tane değil; hangisini seçtiysen README'de kısaca gerekçelendir yeter.

## Üzerinde durduğumuz noktalar

**Kimlik doğrulama.** İşletmelerin servise eriştiği uçlar kimlik doğrulamalı olmalı. Tercihimiz OAuth2 (`client_credentials`); hazır bir kütüphane kullanabilirsin. Bunu abartılı bulursan işletme başına API key ile de çözebilirsin — ama neden o yolu seçtiğini duymak isteriz.

**Kiracı izolasyonu.** Bir işletme başka bir işletmenin ayarını, bildirimini, hiçbir verisini göremesin. Bunu nasıl garanti ettiğini görüşmede konuşacağız.

**Aynı ödemeye tek SMS.** Stripe aynı olayı birden fazla kez gönderebilir (bilerek böyle çalışıyor, "en az bir kez" teslim). Webhook tekrar gelse de, bir hata sonrası tekrar denesen de, aynı ödeme için müşteriye iki SMS gitmemeli. Idempotency'yi hem webhook hem SMS tarafında düşünmeni bekliyoruz — çoğu zaman veritabanındaki bir unique kısıt işi çözer.

**Dış servisler bazen patlar.** SMS sağlayıcı hata dönebilir, yavaşlayabilir, hız sınırına takabilirsin. Timeout koy, makul bir yeniden deneme (üstel geri çekilmeli) düşün.

Bunların dışında beklentimiz standart: okunabilir kod, katmanların ayrık olması (controller HTTP işini yapsın, iş mantığı ayrı dursun), tutarlı bir stil, işi anlatan birkaç test. Test yazarken dış servislere gerçekten gitme — WebMock/VCR ile mock'la. Özellikle idempotency, imza doğrulama ve kiracı izolasyonu test edilmeye değer yerler.

## Teknik çerçeve

- **Dil ve framework:** Ruby on Rails.
- **Veritabanı:** Senin seçimin.
- **Konteyner:** Uygulama ve bağımlılıkları Docker'da çalışsın; `docker-compose up` ile tek komutta ayağa kalksın.
- **Gizli anahtarlar:** ENV'den okunsun, repoya commit edilmesin. `sk_test_...` veya SMS anahtarını yanlışlıkla push etme.
- **Yapay zeka:** Copilot, Claude, ChatGPT, ne kullanıyorsan kullan, bizde yasak yok. Görüşmede muhtemelen "burada AI ne önerdi, sen neyi değiştirdin" diye soracağız — o yüzden yazdığın kodu sahiplen yeter.

## Bonus (tamamen opsiyonel)

Vaktin kalırsa küçük bir arayüz hoş olur: işletme bazında bildirim listesi, durumlar, birkaç istatistik. Arka plan işleri için Sidekiq, farklı Stripe olayları, şablon değişkenleri gibi eklemeler de yapabilirsin. Ama asıl işimiz backend; arayüz olmaması bir eksi değil.

## Neleri dert etme

- Üretime hazır olması gerekmiyor.
- Detaylı loglama, monitoring, alarm kurmana gerek yok.
- Her Stripe olayını, her hata senaryosunu kapsamak zorunda değilsin — kapsamadığın yeri README'de bir cümleyle söyle, yeter.
- Bir yerde varsayım yapman gerekiyorsa yap, sadece yazılı bırak.

## Bize ne göndereceksin

GitHub ya da GitLab reposu, içinde bir `README.md`, docker-compose dosyası ve nasıl çalıştıracağımıza dair kısa bir tarif (Stripe test anahtarını ve SMS ayarlarını nereye koyacağımız dahil).

README'de şu soruları kısaca yanıtlarsan görüşmeye daha hazır geliriz:

- Neden bu mimari?
- Kimlik doğrulamada neyi seçtin, neden?
- Bir işletmenin diğerinin verisine erişmediğinden nasıl emin olabiliriz?
- Gelen webhook'un hangi işletmeye ait olduğunu nasıl buldun?
- Aynı ödemeye ikinci bir SMS gitmesini nasıl engelledin?
- SMS sağlayıcı hata verdiğinde ne oluyor?
- Nerede ödünleşme yaptın, hangi varsayımlara dayandın?
- Vaktin olsa neyi düzeltir, üretime almadan önce neyi değiştirirdin?

## Nasıl değerlendiriyoruz

Kısaca: problemi doğru anlamışsın mı, mimari sağlam mı, kimlik doğrulama ve kiracı izolasyonu güvenli mi, idempotency ve dış servis dayanıklılığı düşünülmüş mü, kod okunuyor mu, ve kararlarını anlatabiliyor musun. Kaç özellik yetiştirdiğinden çok bunlara bakıyoruz.

Sonrasında bir teknik görüşme ayarlayacağız; kodu birlikte açıp verdiğin kararları, ödünleşimleri ve "üretimde olsaydı ne yapardın"ı konuşacağız. Kolay gelsin, elinden geleni bekliyoruz.