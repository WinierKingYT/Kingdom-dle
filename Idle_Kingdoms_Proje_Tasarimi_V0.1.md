# IDLE KINGDOMS
## Oyun Tasarımı ve Geliştirme Başlangıç Dokümanı

**Sürüm:** 0.1 · 6 Aralık 2026  
**Platform:** Roblox Studio / Luau  
**Hedef okuyucu:** Proje sahibi ve Antigravity üzerinden çalışan Gemini geliştirme ajanı  
**Durum:** Başlangıç tasarım taslağı; uygulanmış veya test edilmiş bir oyun değildir.  
**İlk teslim:** V0.0.1 — World, Camera & Living Village

---

## 1. Proje amacı ve tasarım ilkeleri

Idle Kingdoms (geçici isim), oyuncunun küçük bir yerleşim kurarak kendi medeniyetini geliştirdiği, işçilerini görevlendirdiği, kaynak ürettiği, ordular kurduğu ve zamanla çağ atladığı 2.5D çok oyunculu bir Roblox oyunudur. Uzun vadede arkadaşlar arasındaki ekonomik ve askeri rekabet, bölge fetihleri, köy baskınları ve kalıcı Merge gelişimi oyunun kimliğini oluşturur.

Oyuncu klasik Roblox avatarıyla dünyada dolaşmak yerine köyünü üstten/izometrik bir kamera üzerinden yönetir. Oyuncu oyundan uzaklaştığında da belirli ekonomik süreçler devam edebilir. Aktif oynarken görev dağılımı, yapı yerleşimi, fetih ve savaş kararlarıyla ilerlemesini hızlandırır.

Tasarım ilkeleri:

- Basit kontrol, görünür gelişim: Oyuncu ilk dakikalarda ne yapacağını anlayabilmelidir.
- Yaşayan köy: Kaynak üretimi yalnızca değişen sayılardan oluşmamalı; işçiler hareket etmeli, çalışmalı ve taşıma yapmalıdır.
- Idle + aktif oyun: Tekrarlı işleri NPC'ler yapar; oyuncu anlamlı kararlar verir.
- Rekabet gelişimin sonucudur: Ekonomi, ordu ve çağ seviyesi diğer oyuncularla kıyaslanabilir.
- Kalıcı ilerleme korunur: Savaş kaybetmek günlerce yapılan gelişimi yok etmemelidir.
- Her sürüm çalışır durumda kalır: Yeni sistemler küçük, test edilebilir parçalar halinde eklenir.
- Görsel kalite okunabilirliğe hizmet eder; karmaşık RPG detayları zorunlu değildir.

Başarı varsayımı: Popüler Roblox simulator, tycoon, koleksiyon ve rekabet oyunlarında gözlenen gelişim, otomasyon, görünür sahiplik ve arkadaşlarla oynama motivasyonlarını birleştirmek. Bu bir tasarım hipotezidir; oyunun başarısını veya oyuncu tutma oranını garanti etmez.

## 2. Temel oyun döngüsü

```text
NPC elde et ve görevlendir
           ↓
Kaynak üret ve depola
           ↓
Köyünü büyüt, işçi kapasitesini artır
           ↓
Ordu kur, savun ve bölgeleri fethet
           ↓
Yeni kaynaklar ve geliştirmeler aç
           ↓
Çağ atla → daha güçlü bir medeniyet
           ↓
İleride: Merge → kalıcı avantajlarla yeni döngü
```

V0.0.1 için bu döngünün yalnızca ilk üç adımı çalışacaktır: **işçi → kaynak → yeni ev → yeni işçi → daha fazla üretim.** Savaş ve çağ atlama henüz gerekli değildir.

Uzun vadeli motivasyonlar:

| Oyuncu isteği | Oyundaki karşılığı |
|---|---|
| Güçlenmek ve zenginleşmek | Kaynak üretimi, bina seviyeleri, çağlar |
| Bir şey elde etmek | NPC, komutan, nadir kaynak ve ekipman koleksiyonu |
| Sahip olduklarını göstermek | Görünür köy, çalışan birimler ve medeniyet görünümü |
| Arkadaşının önüne geçmek | Çağ yarışı, ekonomi, ordu ve fetih karşılaştırması |
| Taktik geliştirmek | İşçi dağılımı, savunma yerleşimi, bölge ve saldırı seçimi |
| Tekrar oyuna dönmek | Sınırlı çevrim dışı üretim, yeni hedefler ve ileride keşif ödülleri |

## 3. Dünya, kamera ve görsel yön

### 3.1 Dünya yapısı

- Aynı sunucuda birden fazla oyuncu; her oyuncuya kendisine ait bir köy arazisi (plot) tahsis edilir.
- İlk prototip iki oyunculu Studio testini destekler. İlk görsel harita dört plot yuvası içerebilir; sunucu kapasitesi sonradan ölçülür.
- Başlangıç kaynakları her plot için ayrıdır. Oyuncular birbirlerinin temel üretimini engelleyemez.
- Plot dışındaki alanlar gelecekte tarafsız kamplar, ortak madenler ve fethedilebilir bölgeler için kullanılacaktır. İlk prototipte dekor veya boş rezerv alan olabilir.
- Plot dünya konumu sunucu oturumuna bağlı olabilir; kalıcı bina yerleşimleri plot'a göre yerel grid koordinatlarıyla saklanmalıdır.
- Oyuncu ayrıldığında geçici dünya varlıkları temizlenmeli, plot yeniden tahsis edilebilmelidir.

### 3.2 2.5D sunum

- Dünya ve binalar basit, renkli, stilize 3D; NPC'ler tercihen piksel sprite veya düşük maliyetli 2D görsel katman.
- Kamera sabit izometrik açıyla başlar; sürükleme/pan, zoom, plot'a odaklanma desteklenir.
- Masaüstü fare, mobil dokunmatik kontrol hedeflenir. İlk testte ikisi de temel düzeyde denenir.
- Gerçek ortografik kamera ve yerleşik sprite animasyonu özelliklerinin mevcut Studio/API/yayın durumunu ajan resmî belgeler ve yerel Studio sürümü üzerinden doğrulamalıdır. Bunlar zorunlu bağımlılık değildir.
- Ortografik kamera kullanılamıyorsa dar görüş açılı perspektif Scriptable kamera ile izometrik görünüm taklit edilir. NPC sunumunda gerekirse BillboardGui/ImageLabel, sprite sheet veya basit geçici modeller kullanılır.
- Roblox avatarı ana yönetim kontrolü olmayacaktır. Varsayılan karakter/kamera davranışının nasıl devre dışı bırakılacağı Studio ortamında test edilir.
- Harita, etkileşim ve oyun durumu görsel temsilden bağımsız olmalıdır. Geçici bir modelin değiştirilmesi oyun mantığını etkilememelidir.

### 3.3 Sanat yönü

Roblox simulator estetiğine yakın, temiz siluetler, belirgin renk blokları, basit geometri ve yumuşatılmış köşeler. Küçük ekranlarda kolay ayırt edilen işçi, asker, ev, kale ve kaynaklar. Aşırı gerçekçilik, karmaşık RPG dekorasyonu ve pahalı VFX ilk aşamada yok. Model ve sprite üretim araçları kullanılabilir; henüz bitmiş varlıklar yoksa placeholder ile geliştirme sürdürülür. Telif/lisans kaynağı belirsiz varlıkları projeye ekleme.

## 4. Ana köy ve inşaat

Köy, Clash of Clans benzeri serbest grid yerleşimiyle tasarlanır. Farkımız, binaların üretim yapan NPC'lerle doğrudan ilişkili olmasıdır. İlk öneri 12×12 grid; hücre boyutu ve bina footprint'leri prototipte değiştirilebilir.

| Yapı | İşlev | Uygulama zamanı |
|---|---|---|
| Ana kale | Köy merkezi, başlangıç kapasitesi, ileride çağ geçişi | V0.0.1 |
| Ev | Nüfus kapasitesini artırır ve işçi yetiştirme imkânı sağlar | V0.0.1 |
| Depo | Kaynak kapasitesi, ileride lojistik | V0.1; ilk prototipte kale teslim noktası |
| Kışla | Asker yetiştirme | Savaş aşaması |
| Kule | Otomatik savunma | Savaş aşaması |
| Sur | Düşman rotasını değiştirme, savunma | Savaş aşaması |

İnşaat davranışı: bina seç → grid üzerinde önizleme → uygun hücreye yerleştir → sunucu doğrulasın → maliyet düşsün ve yapı oluşsun. Binalar farklı boyutlarda olabilir. İlk prototipte kare footprint ve yerleştirme yeterlidir; taşıma/döndürme daha sonraki inşaat aşamasında eklenebilir.

Sunucu, plot sahipliği, grid sınırı, footprint çakışması, bina türü ve maliyet gibi koşulları doğrular. Başarısız yerleştirmede para düşmez. İki eş zamanlı talep aynı hücrede iki bina oluşturmamalıdır. Ana kale silinemez. Kaynak ve zorunlu geçiş hücreleri inşaata kapatılır. Gelecekte yerleşim rotaları etkilediğinde kapalı veya geçersiz köy düzenlerine karşı kurallar eklenir.

## 5. NPC ve ekonomi

### 5.1 NPC mantığı

İlk sürümde tek genel işçi tipi yeterlidir. Göreve göre görsel ekipmanı ve animasyonu değişir: oduncu, madenci; ileride çiftçi. Oyuncu NPC'yi seçip bir kaynak düğümüne tıklar veya görev panelinden atama yapar. NPC başka komut gelene kadar görevini tekrarlar.

```text
Idle → MovingToResource → Gathering → Returning → Deposit
          ↑                                      │
          └──────────────────────────────────────┘
```

Bir işçi aynı anda tek üretim görevi alabilir. Üretim, işçi depoya/kaleye teslim ettiğinde artar. Görev değiştirildiğinde önceki görev iptal edilir; eldeki yük ve teslim işlemi iki kez ödüllendirilemez. Rota başarısız olursa sınırlı yeniden deneme ve Idle/Blocked durumu; oyuncuya yeniden görevlendirme imkânı. Oyuncu ayrıldığında hareket ve görev döngüleri temizlenir.

NPC kimliği, sahipliği, tipi, görev durumu ve hedefi sunucuda tutulur. Görsel hareket/animasyon istemciye uygun maliyetle yansıtılır. İlk sürümde nadirlik, seviye, ekipman, kişilik, bireysel envanter veya kalıcı ölüm sistemi yoktur.

### 5.2 Kaynaklar ve başlangıç ekonomisi

| Kaynak | Kaynak noktası | Kullanım |
|---|---|---|
| Odun | Ağaç / orman | Ev, diğer yapılar, ilk prototipte işçi yetiştirme |
| Taş | Kaya / maden | Yapı maliyeti, ileride kale ve savunma |
| Gıda | Tarla | V0.1'de işçi ve asker yetiştirme |

Gıda ilk prototipte yoktur. İşçi yetiştirme maliyeti geçici olarak odunla karşılanır; gıda geldiğinde maliyet tanımları değiştirilir. Kaynak düğümleri ilk testte tükenmez, böylece temel döngü test edilir. Sonraki aşamalarda sınırlı stok ve yenilenme değerlendirilebilir.

**V0.0.1 örnek denge ayarları (test edilecek, kesin değil):**

| Parametre | Başlangıç önerisi |
|---|---|
| Başlangıç stoğu | 60 odun, 20 taş |
| Başlangıç yerleşimi | 1 ana kale, 1 ev, 2 işçi |
| Nüfus kapasitesi | Kale +2, her ev +2; ilk toplam 4 |
| Ev maliyeti | 40 odun + 10 taş |
| İşçi yetiştirme maliyeti | 20 odun; ilk prototip için geçici |
| Üretim hedefi | İşçi başına yaklaşık 12 odun/dk veya 8 taş/dk (rota dahil hedef) |
| Yetiştirme süresi | 5 saniye öneri; kapasite ve maliyet talep sırasında rezerve edilir |
| İlk başarı hedefi | 2 işçiden 10 işçiye ulaşma; yaklaşık 5–12 dk hedef, ölçümle düzenlenecek |

İşçi üretimi otomatik olarak ücretsiz olmasın: oyuncu yetiştirme butonuna basar, nüfus kapasitesi ve kaynak maliyeti kontrol edilir. İlk yerleşim oyuncunun ilerleyebilmesine yetecek kaynak sağlar. Tüm sayısal değerler ortak yapılandırma dosyalarında tutulur, kod içinde dağınık sabitler olarak yazılmaz.

### 5.3 Idle ve kayıt yaklaşımı

V0.0.1: Oyuncu sunucuda olduğu sürece atanmış işçiler otomatik çalışır. Kalıcı veri ve çevrim dışı kazanç ilk teslim kapsamı dışındadır; bu sınırlama test ekranında açıkça belirtilir.

V0.1: Roblox DataStore ile sürümlü kayıt, güvenli yükleme/kaydetme, hata ve oturum çakışması ele alınır. Başarısız yükleme yeni boş kayıtla ezilmemelidir. Çevrim dışı üretim son başarılı kayıt zamanı, görev dağılımı, üretim hızı ve kapasite üzerinden sunucuda hesaplanır; örnek olarak %50 verim ve 8 saat sınırı test edilebilir. Aynı çevrim dışı süre için iki kez ödül alınamaz. Çevrim dışı savaş/fetih otomatik yapılmaz.

## 6. Gelişim, savaş ve arkadaş rekabeti — gelecek yönü

Bu bölüm uzun vadeli tasarım bağlamıdır. İlk teslimde bunları kodlama.

### 6.1 Çağlar ve Merge

İlk genişletmede iki çağ yeterli: Yerleşim Çağı (temel ahşap yapılar, işçiler) ve Krallık Çağı (taş yapılar, kuleler, sur ve gelişmiş askerler). Çağ geçişi kale seviyesi, kaynaklar ve bir gelişim hedefi gerektirir. Gelecekte çağlar farklı birimler, üretim ve taktikler açacaktır.

Merge, bu projedeki geçici kullanımıyla klasik eşya birleştirme değil, Prestige/Rebirth benzeri medeniyet yenilenmesidir. Belirli bir gelişim eşiğinden sonra oyuncu çağ döngüsüne yeniden başlar; kalıcı medeniyet puanı, koleksiyon ve bazı teknolojileri tutar. Normal kaynaklar, standart askerler, çağ ve bina seviyeleri sıfırlanabilir. Kesin reset listesi, çarpanlar ve eşleştirme kuralları henüz kararlaştırılmadı. İlk kayıt modeli çağ ile kalıcı ilerlemeyi ayırmaya elverişli olmalı; kullanılmayan Merge mekaniklerini şimdiden uygulamak gerekmez.

### 6.2 Savaş ve harita

Önce tarafsız düşman kampına PvE saldırısı: asker üret → grup seç → hedef göster → otomatik hareket ve saldırı → sonuç ve ödül. Temel birim değerleri: can, hasar, saldırı aralığı, menzil, hareket hızı. Basit savaş kuralları ve hedef seçimi sunucuda gerçekleşir.

Daha sonra üç rekabet biçimi değerlendirilecek:

| Mod | Temel kural |
|---|---|
| Arkadaş düellosu | İsteğe bağlı, 2–3 dakika hedefli, kalıcı varlık kaybı yok |
| Ortak bölge fetihleri | Maden/orman/karakol sahipliği ve sınırlı üretim bonusu el değiştirir |
| Köy baskını | Clash of Clans benzeri savunma düzeni; sınırlı ganimet, savaş sonrası yapıların geri gelmesi |

Blockade tarzı yol kontrolü, belirli köprü/karakol ve sur yerleşimleriyle rota seçimini etkileyebilir. Ortak haritaya sınırsız engel koyma ilk sürüm için kapsam dışıdır. Baskınlarda çevrim dışı koruma, intikam, güç aralığı, saldırı sıklığı, kayıp sınırı gibi kurallar daha sonra tasarlanır. Ana köy güvenli üretim alanı olarak kalır; ileride baskın örnekleri ana köyün kalıcı yıkımı anlamına gelmez.

### 6.3 Arkadaş deneyimi

İki arkadaş aynı dünyada ekonomisini farklı şekilde geliştirebilir: biri inşaat ve işçi, diğeri ordu ve fetih odaklı ilerler. Başlangıçta birbirlerinin köylerini ve kaynak üretim hızını görebilirler; ileride çağ, asker gücü, fetih puanı ve koleksiyon üzerinden karşılaştırma eklenir. Tek bir güç puanı savaş sonucunu doğrudan belirlememelidir. Geride kalan oyuncunun temel kaynaklara erişimi engellenmez.

NPC koleksiyonu, nadir uzmanlar, komutanlar ve RNG ileride ekonomik ve askeri seçenekleri zenginleştirir. Bunlar oynayarak elde edilebilmeli; ücretli şans mekanikleri ve monetizasyon ilk sürüme dahil değildir.

## 7. Kullanıcı arayüzü

V0.0.1 ekranı sade olmalı:

```text
┌─────────────────────────────────────────────┐
│ Yerleşim  | Odun 60 | Taş 20 | Nüfus 2/4    │
│                                             │
│            2.5D KÖY / OYUN ALANI            │
│        Ev · Kale · İşçiler · Kaynaklar      │
│                                             │
│  Seçili NPC / Bina: görev, maliyet, durum     │
│         [İnşa] [İşçiler] [Köye dön]          │
└─────────────────────────────────────────────┘
```

- Üstte kaynak stoğu, nüfus ve mümkünse üretim hızı; ekranın merkezinde köy.
- İnşa butonundan ev seçimi; maliyet, yerleştirme önizlemesi ve geçersiz yer için anlaşılır geri bildirim.
- İşçi seçme, kaynak seçerek atama, Idle/Gathering/Returning durumunu görme; işçi yetiştirme butonu.
- Mobil ekranda okunaklı metin, büyük dokunma alanları ve kamera hareketi ile UI etkileşiminin birbirine karışmaması.
- Henüz çalışmayan Ordu, Dünya, Merge, Ticaret gibi butonlar eklenmez. V0.1'de aşamalı olarak açılır.

## 8. Teknik mimari ve veri sınırları

Roblox Studio + Luau kullan. Mevcut proje ve araç zincirini incele; Rojo veya başka senkronizasyon yöntemi varsa koru. Yoksa önce yerel Studio ile en küçük çalışan akışı belirle; Rojo kurulumu zorunlu değildir. Antigravity/Gemini'nin Studio kontrolü veya dosya senkronizasyon erişimi doğrulanmadan doğrudan entegrasyon varmış gibi davranma.

Önerilen mantıksal yapı (mevcut proje organizasyonuna uyarlanabilir):

```text
ReplicatedStorage/
  Shared/          # Types, Config, ortak saf hesaplamalar
  Remotes/         # Sınırlandırılmış istemci/sunucu sözleşmeleri
ServerScriptService/
  Bootstrap        # Servislerin başlatılması ve yaşam döngüsü
  Services/
    PlotService    # Tahsis, sahiplik, yerel grid
    BuildingService# Yerleştirme, maliyet, kapasite
    EconomyService # Kaynak bakiyesi ve atomik değişiklikler
    UnitService    # NPC kimliği, görev, üretim, nüfus
    PlayerState    # Sunucu oturum durumu; sonra kalıcı kayıt
StarterPlayer/StarterPlayerScripts/
  CameraController # Kamera ve hareket
  InputController  # Seçim ve etkileşim
  Presentation     # NPC görselleri, animasyon, önizleme
StarterGui/
  HUD             # Kaynaklar, nüfus, inşaat, işçi paneli
```

Bu bir klasör zorunluluğu değil, sorumluluk ayrımı önerisidir. Büyük framework, ECS, DI container veya ayrı veri tabanı ekleme; ölçülen ihtiyaç varsa değerlendirilir. Yeni bina ve NPC tipi eklemek için genel sistemin yeniden yazılması gerekmemelidir.

### 8.1 Minimum veri modeli

| Nesne | Alanlar (örnek) |
|---|---|
| PlayerState | userId, schemaVersion, resources, age, buildings, units |
| Plot | plotId, ownerUserId, origin, gridSize, occupiedCells |
| Building | id, definitionId, gridX, gridZ, rotation, level |
| Unit | id, definitionId, ownerUserId, taskType, targetId, state |
| ResourceNode | id, resourceType, plotId, position, enabled |
| Definitions | yapı footprint/maliyet/kapasite; NPC maliyet/üretim/hareket ayarları |

Plot ve ResourceNode oturum verisidir; kalıcı kayıtta Instance, geçici dünya koordinatı veya coroutine saklama. NPC görevi kalıcı yapılacaksa yeni oturumda güvenli biçimde eşleştirilebilir mantıksal hedef anahtarı kullan. Kapasiteyi yapılar ve rezervasyonlardan türet; iki bağımsız gerçek kaynağı oluşturma.

### 8.2 Sunucu otoritesi ve güvenlik

- İstemci sadece niyet bildirir: PlaceBuilding, AssignWorker, RecruitWorker gibi. Kaynak artışı, sahiplik, maliyet ve sonuç istemciden kabul edilmez.
- Sunucu parametre tipi/aralık, plot ve NPC sahipliği, hedef geçerliliği, kapasite, maliyet, çakışma ve istek sıklığını doğrular.
- Aynı talebin tekrarı iki kez harcama veya üretim yaratmamalıdır; gerektiğinde request ID veya işlem koruması kullan.
- İnşaat/yetiştirme sırasında kontrol ve mutasyon bölümü yield etmemelidir veya eşdeğer güvenli seri işlem uygulanmalıdır. Başarısız işlemler durumu değiştirmemeli, rezervasyonlar iptalde iade edilmelidir.
- NPC üretimi sunucu simülasyonundan gelir; istemci animasyonu kaynak vermez. Negatif bakiye, taşan kapasite ve başka oyuncunun NPC'sini yönetme önlenir.
- Birim başına her karede pahalı yol hesabı yapma. Sınırlı NPC sayısı, seyrek güncelleme, basit yol ağı/rota ve gerektiğinde Roblox pathfinding değerlendirmesi. Önce ölç, sonra optimize et.
- Her oyuncu ayrıldığında bağlantılar, görevler, rezervasyonlar, görseller ve plot temizlenir. İkinci oturumda sızıntı veya sahipsiz üretim olmamalı.

## 9. Aşamalı geliştirme planı

Her aşamada çalışan, test edilebilir bir oyun üret. Gelecek aşamalara ait sistemleri erkenden yazma. Aşamaların sınırları küçük geri bildirimlere göre değişebilir.

| Aşama | Teslim | Kabul ölçütü |
|---|---|---|
| S0 — Kurulum ve teknik keşif | Mevcut repo/Studio, araç erişimi, kamera ve sprite doğrulaması | Çalıştırma yolu belgelenmiş; fallback kararı alınmış |
| S1 — Dünya ve kamera | Plot, grid, placeholder dünya, kamera, iki oyunculu sahiplik | Her oyuncu kendi plot'una erişiyor; pan/zoom ve seçim çalışıyor |
| S2 — İnşaat | Kale, ev, grid önizleme, sunucu maliyet ve çakışma kontrolü | Geçerli ev inşa ediliyor; geçersiz talep kayıp yaratmıyor |
| S3 — Yaşayan köy | İşçi seçimi, kaynak atama, taşıma, ekonomi, yeni işçi üretimi | 2 → 10 işçi temel döngüsü oynanabilir; **V0.0.1 teslimi** |
| S4 — Kalıcı gelişim | Kayıt, çevrim dışı kazanç, gıda, yükseltmeler, iki çağ | Yeniden girişte köy korunuyor; çağ geçişi çalışıyor |
| S5 — PvE savaş | Kışla, asker, düşman kampı, ganimet, temel savunma | Bir kamp fethedilebiliyor, ödül tek kez veriliyor |
| S6 — Arkadaş rekabeti | Köy ziyareti, karşılaştırma, ortak bölge veya kayıpsız düello | İki oyuncu bağımsız gelişip birbirleriyle rekabet edebiliyor |

S4–S6 bir sonraki V0.1 genişletmesinin aday kapsamıdır; S3'ten sonra oyun sahibi geri bildirimiyle yeniden önceliklendirilir. Köy baskını, gelişmiş yol kontrolü, Merge, gacha, lonca, ticaret, boss, karmaşık üretim zinciri ve monetizasyon daha sonraki sürümlerdedir.

## 10. V0.0.1 kabul testleri

İlk teslim yalnızca S0–S3 tamamlandığında kabul edilir. Uygun otomatik testler, Studio Play ve iki istemcili Test Server ile doğrula. Gerçek Studio çalıştırılamıyorsa bunu raporla; test yapılmış gibi davranma.

| ID | Senaryo | Beklenen sonuç |
|---|---|---|
| T01 | Yeni oyuncu sunucuya girer | Kendi plot'u, kale, ev, 2 işçi ve başlangıç stoğu oluşur |
| T02 | Kamera pan/zoom ve köye dön | Görünüm kullanılabilir; UI tıklaması yanlış dünya işlemi yaratmaz |
| T03 | İşçiyi ağaca / taşa ata | İşçi gider, toplar, teslim eder ve tekrarlar |
| T04 | İşçinin görevini değiştir | Eski görev durur; çift üretim oluşmaz |
| T05 | Geçerli ev inşa et | Doğru maliyet düşer; kapasite +2 artar |
| T06 | Plot dışı, çakışan veya yetersiz kaynakla inşaat | Reddedilir; kaynak ve grid değişmez |
| T07 | İşçi yetiştir / kapasite doluyken tekrar dene | Geçerli işlem bir işçi üretir; kapasite aşılmaz |
| T08 | Aynı anda tekrar inşaat veya yetiştirme isteği | Çift harcama, negatif bakiye, çakışma, fazla nüfus oluşmaz |
| T09 | 2 işçiden 10 işçiye ulaş | Normal oyuncu döngüsüyle mümkün; geliştirici hilesi gerekmiyor |
| T10 | İkinci oyuncu katılır | Ayrı plot, kaynak, NPC ve binalar; oyuncular birbirini izleyebilir |
| T11 | Başkasının NPC'sine/yapısına işlem gönder | Sunucu reddeder; diğer oyuncunun durumu değişmez |
| T12 | Rota engellenir / kaynak geçersiz olur | İşçi kilitlenmez; durum görünür, görev yeniden atanabilir |
| T13 | Oyuncu ayrılır ve tekrar girer | Eski görev/plot temizlenir; prototipte yeni başlangıç beklenir |
| T14 | Mobil emülasyon ve masaüstü | Temel seçim, kamera, inşa ve işçi komutları kullanılabilir |
| T15 | En az 2 oyuncu × 10 işçi ile test | Çökme veya sürekli hata yok; ölçülen performans ve cihaz bilgisi raporlanır |

Denge değerlendirmesi: ilk kaynak teslimine kadar geçen süre, ilk ev ve ilk yeni işçi süresi, 10 işçiye ulaşma süresi, oyuncunun takıldığı noktalar. İlk denemede hedef değerler tutmayabilir. Ekonomi ayarlarını test sonucuna göre güncelle; geriye dönük testleri tekrar çalıştır.

## 11. Gemini / Antigravity için çalışma protokolü

Bu doküman ilk proje referansıdır. Mevcut proje varsa önce incele; boş repo ise sadece ilk aşama için gerekli dosyaları oluştur. Sahip onayı olmadan daha önce çalışan kodu silme, başka projeleri değiştirme, yayınlama veya ücretli hizmet başlatma.

1. Repo, Roblox Studio sürümü, varsa MCP/Studio bağlantısı ve araç zincirini kontrol et. Mevcut proje dosyalarını listele. Hangi işlemlerin gerçekten yapılabildiğini belirt.
2. S0/S1 için küçük bir uygulama planı yaz. Kamera/sprite özelliği yalnızca Studio Beta ise yayınlanabilir fallback seç. Yeni bağımlılıkları gerekçelendir.
3. Mevcut dosyalarla uyumlu modüller ve placeholder varlıklarla çalışır S1 oluştur. Kapsamı S2/S3'e kendiliğinden genişletme.
4. Kod, config, test ve kurulum yönergelerini güncelle. Studio doğrulaması yapabiliyorsan yap; yapamıyorsan kullanıcının uygulayacağı kesin adımları belirt.
5. Her aşama sonunda değişen dosyalar, çalıştırılan testler ve gerçek sonuçlar, bilinen hatalar, alınan kararlar ve sonraki küçük adımı raporla. Kullanıcı incelemesinden sonra bir sonraki aşamaya geç.

Önerilen proje içi kayıtlar (mevcut düzenle uyumlu şekilde): `README.md` (çalıştırma), `docs/GAME_DESIGN.md` (bu doküman), `docs/PROJECT_STATUS.md` (aşama ve testler), `docs/DECISIONS.md` (önemli kararlar ve gerekçe). Git varsa küçük, açıklayıcı commit'lerle ilerle; geçmişi yeniden yazma. Araç erişimi, test veya güvenlik engeli varsa gizleme.

### İlk görev — ajan için başlangıç talimatı

> Bu dokümanı proje referansı olarak kullan. Öncelikle S0 ve S1'i ele al: mevcut proje/Studio ortamını incele, teknik erişimi doğrula, kamera ve NPC sprite yaklaşımını belirle, plot ve grid temelini kur. İlk çıktı iki oyuncunun ayrı plot'lara sahip olduğu, izometrik görünümlü ve temel kamera etkileşimleri çalışan küçük bir test dünyası olmalıdır. Geçici modeller kullanabilirsin. Ekonomi, NPC toplama, PvP, Merge ve diğer gelecek sistemlerini henüz uygulama. Mevcut kodu ve araç zincirini koru. Test sonuçlarını gerçek kanıtlarla raporla ve sonraki aşamaya geçmeden önce yaptığın işleri göster.

---

**Açık kararlar:** Nihai sanat standardı, grid boyutu, kamera açısı, fiyatlar, üretim hızları, çevrim dışı verim, çağ süreleri, rekabetin kesin ödül ve kayıp kuralları. Bunlar deneme ve oyuncu geri bildirimiyle belirlenecektir. Gerçek Roblox Studio uyumluluğu, beta özellik durumu ve performans bu doküman hazırlanırken test edilmemiştir.
