# V0.5 — Ekonomi, RNG ve savaş denge planı

**Durum:** Denge hedefleri ve deney protokolü; gerçek simülasyon/test sonucu değildir. Onaylı sabitler ile örnek parametreler birbirinden ayrılır. Değerleri doğrulamadan Config'e kopyalama.

## Onaylı sabitler
8 oyuncu; 10 dk dünya turu, uygun chunk %20, 30 sn varlık kilidi ve 60 sn uyarı (V0.4); 5 dk rejoin; 30 dk Hisar; 10 dk Merge koruması; offline 4h/%50 → 8h/%75; gıda yokluğu -%25 iş hızı (gıda hariç); 2 başlangıç işçisi, 0 asker; altı kaynak/altı nadirlik/dört çağ; 5 dk RNG pazarı, saatlik kaynak fiyatı; 10 dk çevrimiçi iksir; karşı sınıf +%25 başlangıç; Dungeon 10 kat (5 mini, 10 ana); günlük Kraliyet 1, 7 günlük giriş. Bunlar tasarım kararlarıdır, performans ölçümü değildir.

## Örnekler ve açık sayılar

| Parametre | Başlangıç örneği / hedef | Durum |
|---|---|---|
| Kale tavanı M0–M3 | 5/10/15/20 | örnek |
| Köy | 12→14→16→18→20, eşikler 1/5/10/15/20 | kademe örneği; 12 ve 20 tasarım sınırı |
| Merge bedeli | 10.000 G | V0.4 örnek |
| Maliyet/üretim | +%15/+%20, maliyet ve süre artışı ≤%20 hedef | örnek eğri |
| Dış üretim | 100/150/200/250% | örnek |
| Irk çağ etkisi | %25/50/75/100 ek varyant bonusu | V0.4 ırk; diğerleri başlangıç önerisi |
| Irk bonus | %30 ekonomi, %20 savaş üst referans | Mythic tablosu açık |
| Pazar nadirlik | 45/25/17/8/4/1% | altı nadirlik örneği, her çekiliş dağılımı onaylanmadı |
| Pity | 100 çekiliş örneği | açık |
| Boss çıkışı | %50/tur örneği | garanti eşiği açık |
| Boss katkı eşiği | %5 eski referans | açık |
| Taç | üretim +%15, altın +%10 | örnek |
| Arena | 100 puan, 1–8 birim, 180 sn | mevcut G9.4 referansı; yeni çağ dengesi açık |
| Dungeon | kat başına %15 güç örneği, 2x hasar yaklaşık bir üst kat hedefi | denge gerekli |
| Game Pass | yaklaşık 2× gelişim süresi hedefi | test edilecek, garanti değil |

## B1 — Ekonomi ve ilerleme simülasyonu

- Parametreleri versiyonlu tabloda tut: bina maliyet/süre, kaynak hızı, taşıma, rota, depo cap, worker slot, sınıf cap, Merge gereksinimi, pazar ve buff. Kaynak akışlarını toplama/harcama/taşma/ödül olarak ayrı kaydet.
- Örnek senaryolar: M0 yeni oyuncu, M0→M1 ilk Merge, M1→M3; yalnız ana köy; dış kamp uzmanı; boss/Dungeon aktif; günde 1–3 dk ve 10–30 dk; 4/8h offline; 8 oyunculu rekabet; ücretsiz, tek pass ve tüm pass. Aynı seed ve oynanış politikasıyla karşılaştır.
- Metrikler: ilk yükseltme ve Merge süresi, kaynak başına üretim/dk, depo doluluk süresi ve taşma oranı, yatırım geri ödeme süresi, inşa/eğitim slot kullanımı, kaynak sink/source oranı, Shard ve Altın enflasyonu. Sıfır kaynak+2 işçi başlangıcında ilerleme mümkün olmalı; depo ücretleri ulaşılabilir olmalı.
- Örnek matematik: cost(n)=C×1.15^n, production(n)=P×1.20^n ise toplama süresi C/P×(1.15/1.20)^n. İleri seviyede aşırı hızlanmayı ve inşaat/çoklu kaynak darboğazlarını ölç; eğriyi doğrulamadan sabitleme.
- Normal taşma kaybolur; özel ödüller bekleyen ledger. Bekleyen ücretsiz ödüllerin kapasiteyi fiilen sınırsız depoya çevirmediğini test et. Shard arbitrajı ve eski banner ucuz ödül döngüsü yeniden incelenir.

## B2 — RNG ve koleksiyon ekonomisi
- Her çark ayrı tablo, eligibility, pity, luck ve stage. Olasılık toplamı 1, negatif/NaN yok, erişilemez ödül yok. Pity'yi çarklar arasında aktarma yok. Irk kopyaları çağ, diğerleri Shard; stage4 ırk duplicate Shard. Shard cap/claim ve fiyatlar birlikte.
- Saf olasılık hesabı + sabit seed Monte Carlo (örneğin 100k çekiliş, nadir sonuçlar için daha büyük örnek); kategori/nadirlik/item sonuçları, %95 binom güven aralığı ve beklenen frekans. Pity/luck durumlarına göre ayrı analiz. Gerçek Luau RNG dağılımı daha sonra ayrıca test edilir.
- Metrikler: ilk nadir edinim ve Çağ4 median/p90, günlük ücretsiz haklarla erişim, Shard harcama/kazanım, dupe değeri, garanti yolunun süre/maliyet dengesi, ücretli vs ücretsiz fark. Nadirlik yalnız stat üstünlüğü değil uzmanlık. Mythic/Legendary maliyet ve bonus tablosu ayrı incelenir.
- Şans çarpanı örneği: Epic+ ağırlıklarına x uygulanır, tüm ağırlıklar normalize edilir. Gösterilen gerçek olasılıklar pity/erişim/şans dahil olmalı; premium ürün kuralları güncel resmi kaynaklarla doğrulanmalı.

## B3 — Savaş, GS ve Arena
- Piyade→Süvari, Süvari→Okçu, Okçu→Piyade +%25; Mage splash. Dünya ve Arena için ortak AttackResolver ve bağlam filtresi; normalize Arena yalnız base + varyant + stage. Dünya bonusları çift hesaplanmaz.
- Analitik 1v1 ve karma takım simülasyonları; 1–8 slot, 100 puan referans, her sınıf, her çağ, nadirlik, dağıtılmış/sıkı formasyon, menzil, hedefleme, engel/LoS. G9.4'te 7 standart süvari 11W/0L, 8 standart okçu 0W/11L raporlanmıştı; yeni kuralla tekrar ölç. Bu sonuçlar gerçek Roblox çalışma zamanı değildir.
- Metrikler: win rate (eşit koşul/seed), kalan normalize HP, TTK, cost efficiency, hareket/menzil etkisi, splash ve counter; Legendary ve Mythic her durumda üstün veya her durumda verimsiz olmamalı. GS bileşenleri sonucu makul tahmin etmeli, tek başına galibiyet garantisi değil.
- Kalıcı bonus tavanı ve ayrı geçici buff sınırları; additive/multiplicative formül önerileri karşılaştırılır. Arena ve Hisar ücretli hasar 0 etkisi; bossta sınırlama ve sıralama katkısı. Arena puan/stage tablosu tüm sınıflar yeniden dengelenmeden sabitlenmez.

## B4 — Dünya, raid, Hisar ve Dungeon
- 8 oyuncu, farklı Merge seviyeleri, 20×20 köy rezervleri, korunan chunk, düşük/orta/yüksek tehlike, dış kamp ve rota. Ölç: kaynak arzı/işçi talebi, rota başarısızlığı, yenilenme adaleti, uygun chunk oranı, bölge kapasitesi, Hisar kontrol süreleri ve aynı kazanan zinciri.
- Boss: sabit katılımcı sayısı snapshot senaryoları 1/2/4/8; efektif hasar/overkill, minimum katkı, ödül havuzu, birincilik ek ödülü, ücretli limit. Ödül toplamı, boss başına XP/Shard ve saatteki kaynak oranı. Hiç boss çıkmama garanti eşiği belirlenir.
- Raid: yeni/ileri oyuncu, Merge sıfır asker koruması, AFK otomatik, offline no-new-raid, 5 dk disconnect, gerçek toprak kaybı; kaynak kaybı yüzdesi, kesinti süresi, recovery ve beklenmeyen zincirleme kayıp. Kalıcı köy silinemez.
- Dungeon: kat başına TTK, DPS, efektif HP, mekanik kaçış, Kral/ordu modları, ilk/tekrar/sweep gelir/dk, XP ve çark hakkı. 2x hasarın 2x GS olmadığı gerçekçi savaşla ölçülür. %15 güç artışında teorik 2x ≈ ln2/ln1.15 ≈ 4.96 kat; yaklaşık bir kat hedefi bu örnekte garanti değil. Buff kullanılan rekorlar ayrı değerlendirilsin.

## B5 — Pazar, ücretli ilerleme ve istismar
- Saatlik fiyat dalgalanması, alış/satış farkı ve işlem kotası birlikte; zamana bağlı arbitraj simülasyonu. Sınırlı ticaret kârı kabul, üretim yerine baskın risksiz para döngüsü kabul değil.
- 5 dk ortak stok/kişisel kota, premium yenileme, cross-server değişim, fiyat değişim anı, kapasite/para yetersizliği, tekrar istek. Özel bina ROI ve pasif Altın geri beslemesi; Anıt kalıcı etkisi.
- Aynı buff kategorisi max, farklı kategoriler birlikte; offline iksir yok, Game Pass dahil. Tek pass/tümü ile M0–M3 paired run; yaklaşık 2× hedefinin aşılması halinde çarpan ve sink tasarımını gözden geçir. Ücretsiz oyuncunun bütün temel ilerleme yolları açık.

## Ölçüm politikası
Her deneye commit/config hash, seed, koşul, sayım, metrik, hata, tekrar üretme komutu ekle. Offline Python/Luau sonuçları gerçek Studio ölçümü diye raporlama. Benchmarks: NPC yükü, pathfinding, tick p50/p95/p99, CPU/memory, network/replication ve DataStore bütçesi. Nihai hedefler R1 ve gerçek benchmark sonrasında belirlenir. Mevcut BALANCE_BACKLOG korunur ve V0.5'e göre geçersiz/taşınan/yeniden ölçülecek olarak etiketlenir.
