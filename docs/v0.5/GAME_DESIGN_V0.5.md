# Idle Kingdoms — Oyun Tasarımı V0.5

**Tarih:** 8 Aralık 2026 · **Durum:** R0.1–R0.10 ana tasarım kararları onaylı; denge parametreleri ve teknik uygulama henüz açık.  
**Öncelik:** Bu sürüm, V0.4 ve daha eski tasarım notlarıyla çeliştiğinde geçerlidir. Onaylı kararlar için `DESIGN_DECISIONS.md`, davranış ayrıntıları için `MECHANICS_SPECIFICATION.md` kullanılır.

## 1. Oyun kimliği ve amaç

> Köyünü kur, koleksiyonunu geliştir, ordunu topla, haritayı fethet ve sekiz krallık arasında Kadim Hisar'ın hâkimi olmak için yarış.

Idle Tycoon ve RNG Collection eşit önemde iki ana sütundur. RTS ve Action RPG, üretimden ve koleksiyondan gelen gücü kullanmanın yollarıdır. Ana rekabet, Kadim Hisar kontrolü, sınırlı topraklar, dünya bossu katkısı ve koleksiyon tabanlı Arena üzerinden kurulur. İlk Hisar fethi sunucuyu bitirmez; her 30 dakikada yeni fetih yarışı açılır.

Hedef kitle Roblox oyuncuları, özellikle kısa oturumları seven mobil oyuncular ve isteğe bağlı daha ayrıntılı RTS yönetimi isteyen oyunculardır. Basit mod ile Komutan modu aynı kuralları kullanır; Komutan modu doğrudan gizli istatistik artışı vermez. Yaklaşık %10 beceri avantajı V0.4 tasarım hedefidir, ölçülmüş sonuç değildir.

| Zaman | Oyuncunun hedefi | Sistemler |
|---|---|---|
| 1–3 dk | Çevrimdışı kazancı gör, işçi ata, inşa başlat, çark çevir | Idle, köy, RNG |
| 10–30 dk | Fetih, boss, raid savunması, Dungeon veya Arena | RTS, RPG, rekabet |
| Gün/hafta | Kale tavanına ulaş, Merge yap, koleksiyonu geliştir, sıralamada ilerle | Kalıcı gelişim |

Temel döngü: **Topla → inşa et → daha verimli üret → koleksiyon kazan → ordu/Kral geliştir → fethet → Merge → daha güçlü başlangıç.** Savaş ve RNG tek başına zorunlu rastgele gelişim kapısı olmamalıdır. Ücretsiz oyuncu bütün temel ilerleme yollarını kullanabilir.

## 2. Kale, Merge ve kalıcı krallık

Kale seviyesinin tek ana gelişim göstergesi olması eski medeniyet Age sisteminin yerini alır. Merge, Kale seviye tavanını ve içerik erişimlerini açar. Kale, bina ve sur seviyelerinin üst sınırını; köy genişlemesinin erişimini ve Skill Tree ile birlikte kapasite sınırlarını belirler. Koleksiyon Çağı, medeniyet Age'inden bağımsız dört kademeli kalıcı gelişimdir.

Merge 0–3 mevcut sınıf sıralamasını korur: Piyade → Süvari → Okçu → Büyücü. Demir Merge 1 ile açılması V0.4 yönüdür. Örnek Kale tavanları 5/10/15/20 ve genişleme eşikleri örnektir, onaylanmış nihai tablo değildir. Merge 4 kapsam dışıdır.

Merge için mevcut Kale tavanı, yapılandırılmış gereksinimler ve Altın ücreti gerekir. İşlem önizlemesi sıfırlanan ve korunan her şeyi açıkça gösterir. Aktif raid ve karşılaşmalar bitmeden işlem yapılamaz. Merge ücretsiz sıfırlama değildir.

| Korunur | Sıfırlanır / değiştirilir |
|---|---|
| Kale, bütün ana köy binaları, seviyeleri, yerleşim, genişleme, sur ve kapı | Odun, Taş, Gıda, Altın, Demir sıfır |
| Skill Tree (V0.5 politikası), Shard, koleksiyon, tüm çağlar, pity | İşçiler sıfırdan iki başlangıç işçisi |
| Kral, seviye, XP, ekipman, Dungeon ilerlemesi, başarımlar, Anıt | Asker sayısı sıfır; NPC eğitim kuyrukları iptal |
| NPC görev şablonları, ordu grupları ve kayıtlı atamalar | Eski fiziksel NPC kimlikleri geçersiz |
| İnşaatlar ve tamamlanma ilerlemesi | Merge sayısı +1; yeni Kale tavanı ve erişimler |
| Aynı dünyadaki toprak, dış kamp, kule, ileri kışla, Hisar | 10 dk NPC saldırı koruması; yeni fetih kısıtlanır |

Yeni NPC'ler boş kayıtlı görevlere otomatik atanır; görev şablonları eski NPC nesnelerine bağlanmaz. Genel boş işçi otomatik iş bulma yoktur. İki işçinin sıfır kaynakla ekonomiyi yeniden başlatabilmesi zorunludur. Özel başlangıç kaynak paketi onaylanmamıştır.

Ana köy ve kalıcı ilerleme farklı sunucularda yüklenir. Dış dünya sunucuya özeldir; Merge ile yok olmaz, başka sunucuya geçildiğinde taşınmaz. Aynı sunucuya geri dönüşte 5 dk tolerans vardır. Sunucu sona ererse dış sahiplik sona erer.

## 3. Köy, inşaat ve NPC

- Başlangıç 12×12, en fazla 20×20 hücre. Kale uygun genişlemeyi açar, oyuncu kaynak öder. Maksimum alan ilk tahsiste rezerve edilir; köy yerleşimi yerel koordinatla korunur.
- Evler işçi kapasitesi sağlar. Oduncu, madenci, çiftlik gibi üretim binalarına işçi atanır; bina seviyesi slot, toplama hızı ve taşıma kapasitesi sağlar. Meslek veya yorulma yoktur.
- Kışla, ahır, okçu atölyesi ve büyü akademisi kendi sınıfını eğitir ve kapasitesini artırır. İleri kışlalar dış dünyada eğitim ve sınıf kapasitesi sağlar. Askeri eğitim süreli olmalıdır.
- Bina sayısı ve özel bina sayısı Kale + Skill Tree ile belirlenir; kapasite azalınca mevcut NPC silinmez, yeni eğitim engellenir.
- İnşa ve yükseltme süreli; ilk slot bir, Merge veya Robux ile ek slot. Daha fazla işçi inşaatı hızlandırır; işçiler üretimden ayrılır. İnşaatın çevrimdışı nasıl hızlanacağı teknik sözleşmede öneri olarak ayrılır.
- Sur otomatik köy sınırındadır; tek işlemle tamamı yükseltilir. Ahşap, taş, kale suru görsel aşamaları; kapı, sur üstü kule, hasar ve onarım. Kale seviyesi üst sınırdır; genişlemeyle sur yeni sınıra taşınır. Ana köy hiçbir zaman kaybedilmez.
- G9.3'teki yıkım, taşıma, terhis işlevleri korunacak ve yeni kuyruk/kapasite kurallarına uyarlanacaktır. Yıkımın kuyruk, kapasite, bekleyen ödül ve NPC yüküyle ilişkisi teknik doğrulama gerektirir.
- Pazar menüden açılır; V0.4'te listelenen fiziksel Pazar binasının menü erişim koşulu olup olmayacağı açık. Ana köye depo, ev, Anıt, özel üretim binaları kurulabilir; dış topraklara üretim kampları, kuleler ve ileri kışla, fakat ev/ana kale/Anıt kurulmaz.

## 4. Ekonomi ve Idle

Altı kaynak: Odun, Taş, Gıda, Altın, Demir, Shard. IronOre kaldırılır, eritme zorunluluğu yoktur. Shard normal işçi üretim kaynağı değil, kalıcı koleksiyon para birimidir. Her kaynak kendi kapasitesine sahiptir; Altın ve Shard dahil. Depoyu aşan normal üretim kaybolur. Özel ödüllerde fazlalık bekleyen ödüle geçer; satın alınmış haklar kaybolmaz.

Temel kaynaklar yakında garanti edilir. Odun/taş/demir düğümleri tükenir ve yenilenir; gıda sürekli üretilebilir. Gıda sıfır olunca işçiler %25 yavaşlar, gıda üretimi etkilenmez. Ordu gıda bakımı yoktur. Dış bölge tehlikesi arttıkça üretim verimi artar; nadir bölge verimi ve tehlike oranları dengelenecek. Özel üretim binaları işçisiz otomatik üretir. Altın pasif üretim, satış ve ganimetle gelir; çark, Merge, pazar, geliştirme ve Anıt gibi alanlara gider.

Çevrimdışı üretim: en çok 4 saat, %50 verim; Skill Tree ile 8 saat ve %75. Altın dahil normal kaynaklar hesaplanır, kapasiteye kadar verilir; gerçek ortak dünya düğümleri tüketilmez. Dış kamplar, süreli iksir, kralın bölgesel aurası ve sunucuya özel bonuslar çevrimdışı üretimde kullanılmaz (aura/Hisar hariç tutulması teknik öneridir). Ekonomik Game Pass aktif kalır. Aynı zaman aralığı iki kez ödüllendirilmez. Aktif inşaatlar devam edebilir; NPC eğitimi çevrimdışı davranışı ayrıca netleştirilecektir.

Fiyat-teselli ilkesi: yükseltmeler daha pahalı olur ancak üretime göre erişilebilir kalır; maliyetin dakika karşılığı gösterilir. Seviye başına %20'yi aşmayan maliyet/süre artışı V0.4 hedefi, +%15 maliyet/+%20 üretim örnek eğridir. Bütün oyunda katı geometrik büyüme zorunlu değildir.

## 5. RNG ve koleksiyon

Altı nadirlik: Common, Uncommon, Rare, Epic, Legendary, Mythic. Mythic kontrolsüz güç üstünlüğü değil özel uzmanlık sunar. Kategoriler: Irk, Kral, İşçi, Asker, Bina varyantı, Ekipman; özel üretim binası sahipliği ile koleksiyon varyantı ilişkisi teknik tasarımda ayrıştırılır. Koleksiyon kitabı tek merkezdir; eski banner'lar yerine iki çark ve ganimet yolları vardır.

Tüm koleksiyon kategorileri Çağ 1–4 ile gelişir. Irk ilk kazanımda Çağ 1, aynı ırk tekrar kazanılınca bir çağ yükselir; Çağ 4 sonrası Shard. Irklar Shard ile de açılıp geliştirilebilir. Irk dışındaki tekrarlar Shard'a dönüşür; çağları Shard ile yükseltilir. V0.4'ten gelen %25/50/75/100 çağ eğrisi maksimum **varyant bonusunu** ifade eder; temel birimin tamamına çarpılmaz. Irk dışı kategoriler için bu eğri önerilen ortak başlangıçtır; kategoriye özgü değerler dengeye tabidir. Sahiplik ve çağlar Merge'den bağımsızdır.

Irk krallığın ve birliklerin görünümünü ve genel uzmanlığını belirler. Keep varyantları bu sisteme birleştirilir. Tek aktif ırk ve bağımsız tek aktif Kral seçilir. Irk güvenli köyde ücretsiz değişir. V0.4'ün ırk ekonomi %30/savaş %20 maksimum referansını aşacak Mythic değerleri otomatik eklenmez. Kral aura/yetenek/ekipman uzmanlığı farklıdır. Koleksiyon setleri küçük kalıcı bonus ve kozmetik verir.

Altın Çarkı: oyun içi Altın, tekrar kullanılabilir; kaynak, Shard, iksir ve ağırlıklı daha düşük nadirlikler. Kraliyet Çarkı: günde bir ücretsiz hak, boss/Dungeon/başarımdan kazanım ve politika izin verirse ücretli hak; daha değerli ödüller. Her çark ayrı pity sayacı kullanır. Merge sayacı sıfırlamaz. Yüksek nadirliklere ücretsiz erişim bulunur. Kesin ağırlıklar, pity eşikleri, Shard fiyatları, ırk listesi ve görünüm tablosu henüz onaylı değildir.

## 6. Dinamik dünya

8 oyuncu, 10–12 uygun kenar doğuş noktasından rastgele tahsis; köy için 20×20 alan rezervi. Ana yollar, Kadim Hisar, köyler ve güvenli halka sabittir. Çevreden merkeze doğru artan sabit bölge zorluğu ve getiri. Orman, taşlık, ova, maden, haydut kampı, göl/dağ, nadir bölgeler; harita ölçüleri teknik performans ve erişilebilirliğe göre belirlenecek.

Her 10 dk uygun chunk'ların %20'si yenilenir; 1 dk önce uyarı. Fethedilmiş ve üzerinde oyuncu binası olan bölgeler, sabit alanlar ve son 30 sn oyuncu/Kral/birim bulunan bölgeler değiştirilmez. Yenilenmede bölge türü, kaynak, düşman değişebilir. Nadir kaynak, hazine, yeni kamp ve boss etkinlikleri vardır. Yenileme yeni erişilemez alanlar veya kopuk yollar yaratmamalı.

Her uygun bölge fethedilebilir. Sahip dış bölgenin kaynaklarını yalnız kullanır; tarafsız kaynaklar paylaşılır. Kapasite Kale + Skill Tree. Haydutlar saldırıyı kazanırsa bölge kaybedilir; yalnız muhafız yokluğu otomatik kayıp nedeni değildir. Dış yapıların ve NPC görevlerinin kaybedilen bölgeyle nasıl temizleneceği sözleşmeye tabidir. Oyuncular ilk sürümde birbirinin topraklarına saldırmaz.

Sis üç aşamalı: keşfedilmemiş, keşfedilmiş (son bilinen), aktif görüş (güncel). Yenilenen bölgenin yeni içeriği aktif görüşe girene kadar açılmaz. Büyük haritada StreamingEnabled test edilecek; sis sunucu yetkilendirmesinin yerine geçmez.

## 7. Ordu, Kral, GS

Piyade, Süvari, Okçu, Büyücü. Piyade süvariye, süvari okçuya, okçu piyadeye başlangıçta %25 ek hasar; büyücü alan hasarıyla uzmanlaşır. Ordu otomatik savaşır, oyuncu hedef ve grup seçer. Dengeli, savunma, hücum, dağınık formasyonlar gerçek konum avantajı verir; ekstra gizli formasyon hasarı önerilmez. Birden fazla grup, muhafız görevleri ve sınıf kapasitesi. Açık dünyada ölen NPC kaybedilir; koleksiyon korunur. İsteğe bağlı otomatik yenileme kaynak harcar ve normal eğitim kuyruğunu kullanır.

Kral oyuncunun kontrol ettiği karakter; kalıcı seviye, XP, ekipman ve koleksiyon çağı. Yakın kendi birimlerini aura ile güçlendirir, diğer oyunculara uygulanmaz. Temel saldırı, ağır saldırı, atılma, alan saldırısı ve savunma; nadir krallara özel yetenekler. Ölünce ana köyde kayıpsız doğar, ordu savaşmaya devam eder. Dungeon'da ölüm karşılaşmayı kaybettirir. Kralın ve ordusunun aktif katkısından XP; son vuruş tek koşul değildir. Kral seviye tavanı ve XP eğrisi dengeye tabidir; V0.3 50 seviyesi başlangıç referansı.

GS: ordu gücü, savunma gücü ve Kral gücü ayrı hesaplanır, toplam GS basit arayüzde gösterilir. Yaşayan asker, kule, Kral, ekipman ve kalıcı etkiler hesaba katılır; kaynak ve kullanılmayan koleksiyon doğrudan güç sayılmaz. Süreli buff rekorları ayrı değerlendirilir. Düşmanlar sabit bölge seviyesindedir; özel etkinlikler kontrollü ölçeklenir. Kalıcı savaş bonusları tavanı, geçici buff dengesi ayrı. Bonuslar tek merkezi hesaplama katmanından geçer.

## 8. Rekabet ve NPC raid

Kadim Hisar: güçlü NPC muhafızları/lider; en yüksek geçerli katkı (son vuruş değil) kazanır. Her 30 dk yeniden fetih. Taç yalnız ekonomi ve kozmetik prestij, savaş bonusu yok; Merge ile korunur. Koruma boyunca yeni fetih kısıtlıdır. Süreli veya ücretli hasarın Hisar rekabetine taşınması engellenir.

Dünya bossu: her 10 dk RNG ihtimali, uzun süre çıkmayınca garanti. Tür ve katılımcı sayısıyla kontrollü ölçekleme; katkıya göre ödül, en yüksek katkıya ek ganimet. Kaynak, Shard, Kral ekipmanı, Kraliyet Çarkı hakkı; kesin dağılım açık. Ücretli hasar sınırlı. Boss üretim ve ödül nesilleri benzersiz olmalı. Doğrudan açık dünya PvP yok.

Raid: ana köy, dış kamp, toprak. 30 sn uyarı; işçiler güvenli yere çekilir, muhafızlar savunur. Ana köy kaybı olmaz; sur hasarı, asker kaybı ve sınırlı kaynak kaybı. Dış bölge kaybedilebilir. Çevrimiçi AFK otomatik savunma; gerçekten çevrimdışıyken yeni raid yok. Merge 10 dk NPC saldırı koruması ve yeni fetih kısıtı; mevcut savaşta Merge yok.

Arena: normal davetli ordu düellosu ve CollectionArena ortak motor; gerçek kayıp yok. RNG Arena için gerçek ordu gerekmez, varyant ve çağ ile takım seçilir. Dünya/ırk/Kral/Skill Tree/ekipman/ücretli buff hariç. V0.3 100 puan/8 birim başlangıç referansı, çağ bazlı puan yeniden dengelenecek. Davetli mod korunur; dereceli lig/global matchmaking yok.

Sunucu sıralaması: toprak, Kale, GS, boss, Arena, Merge ve uygun ekonomik/koleksiyon ölçüleri. Global kalıcı ve haftalık sıralama; haftalık ödüller kozmetik, unvan, çark hakkı ve sınırlı Shard. PvP puan istismarı ve aynı rakiple sürekli ödül üretme engellenir. Kesin kategoriler ve ödül limitleri açık.

## 9. Dungeon

BanditHideout ve BattleTower tek merdivene birleşir. İlk sürüm 10 kat; her 10 katta tema ve düşman değişimi desteklenir. Kat 5 mini boss, kat 10 ana boss. Kral ve ordu odaklı farklı karşılaşmalar; ilerleme sıralı, sabit zorluk, GS tavsiye niteliğinde. Ücretsiz ve sınırsız deneme; ödüllerde tekrar azaltımı/denge. Gerçek askerler yerine geçici kopya, açık dünya görevi aynı anda yok; Dungeon kaybı gerçek asker kaybı oluşturmaz. Köy, üretim, eğitim ve savunma devam eder. Merge sırasında aktif karşılaşma engeli.

İlk tamamlama yüksek; tekrar azaltılmış ödül; XP, kaynak, Shard, ekipman, Kraliyet Çarkı hakkı. Sweep yalnız tamamlanmış kat, günlük sınırlı ve azaltılmış tekrar ödülü; yeni kat ve ilk tamamlama ödülü açmaz. Ekipman sadece dört çağ sistemi ile gelişir, ayrı enchant/gem vb. yok. İlerleme Merge'de korunur. En yüksek kat, süre, haftalık performans sıralaması; buff kullanılan süre rekorlarının ayrılması önerilir. V0.4'ün buff ile yaklaşık bir üst kat hedefi analitik ve canlı savaş testlerine tabidir.

## 10. Pazar, buff, Anıt ve gelir

Kaynak pazarı saatlik kontrollü RNG fiyat değişimi; alış/satış farkı ve limitlerle sınırlı ticaret kârı mümkündür. RNG pazarı her 5 dk ortak stok, kişisel alım kotası. Epik+ stok duyurusu; Altınla özel işçisiz üretim binası ve iksir. Robux kişisel stok yenilemesi başkalarını etkilemez. Sunucu değişimiyle kota istismarı engellenir. Kesin stok tablosu/olasılık ve fiyatlar açık.

İksirler 10 dk çevrimiçi süre; offline etkisi yok, kalan süre korunur. Aynı kategoride en güçlü etki uygulanır, farklı kategoriler birlikte çalışır. Kalıcı Game Pass: üretim, eğitim, inşaat, XP, şans ve kontrollü PvE hasarı. Ücretli hasar Hisar/düello/Arena hariç, boss sınırlı. Altın ve Shard doğrudan Robux ile satılmaz. Ek inşaat slotu, anında tamamlama, çark hakları, kişisel yenileme ve kozmetik premium seçenekleri politika/test kapılarına bağlıdır. Ücretli oyuncunun yaklaşık 2× hızlı ilerlemesi hedef, mutlak garanti değil.

Yedi günlük giriş ödülü döngüsü; kaçırılan günde ilerleme korunur. Günlük ücretsiz Kraliyet Çarkı hakkından ayrı. Anıt çok aşamalı kaynak yatırımı, kalıcı bonus ve prestij; Merge'de korunur. Pet sonraya.

Ücretli rastgele ürünler, şans ve stok yenileme için güncel Roblox kurallarına göre ürün bazlı uygunluk, gerçek olasılık açıklaması ve güvenli makbuz işleme gereklidir. Kullanıcı bazında PolicyService ve sunucu tarafı satın alma doğrulaması; F05 ve kayıt/ekonomi testleri çözülmeden premium satış yok. Ücretli ödül kapasite nedeniyle kaybolmaz; baskıcı satın alma arayüzü yok.

## 11. Mobil, UI ve görsel kapsam

Mobil Basit varsayılan; dokunarak birim/kamp ve hedef seçimi, tüm askerleri seç, joystick ve Topla/Saldır/yetenek düğmeleri. Komutan modunda PC kutu seçimi/sağ tık ve kısayollar, ayrıntılı formasyon. Alt 5 sekme Köy/İnşa/Ordu/Gelişim/Koleksiyon, üstte sıradaki hedef; bina panelinde maliyet/süre/getiri, işçi atama ve yükseltme. Kaynak ve ödül taşması anlaşılır olmalı. Çocuklar için sade görsel dil; son UI, mobil, modeller, animasyon, ses, VFX sonraki fazlarda.

## 12. Uygulama durumu

V0.3 G9.4 kodlama referansı 24797e1, freeze raporu 7212bc7. V0.5 kaynak kodu henüz yazılmadı. G9.5, eski kapsamlı QA ve görsel işler ertelendi. V0.3'ün modüler olarak aşamalı dönüşümü R1–R23 yol haritasıyla yürütülür. Tasarım kararı, uygulama tamamlanması ve canlı doğrulama ayrı tutulur. Açık sayısal ve davranış parametreleri için `BALANCE_PLAN.md` ve `DEFERRED_FEATURES.md`.
