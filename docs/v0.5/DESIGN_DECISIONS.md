# V0.5 — Onaylanan tasarım kararları

2026-12-08 · Kaynak: R0.1–R0.10 kullanıcı seçimleri. Kararlar son seçim sırasına göre konsolide edilmiştir. Numaralar bu paket için verilmiştir; eski DEC kayıtlarının yerine geçmez. `O` = açıkça onaylı, `D` = V0.4'ten devralınan ve çelişmeyen tasarım, `P` = teknik öneri veya açık parametre (onaylı sayı değildir).

## R0.1 — Kalıcı köy ve Merge
| ID | Karar | Durum |
|---|---|---|
| R01-01 | Kale, bina seviyeleri, yerleşim, köy boyutu, sur/kapı korunur. | O |
| R01-02 | Merge için Altın ücreti alınır; ardından Odun, Taş, Gıda, Altın, Demir sıfırlanır. | O |
| R01-03 | Mevcut işçiler ve askerler silinir; iki başlangıç işçisi verilir, asker sayısı sıfır olur. | O |
| R01-04 | NPC görev ve atama şablonları korunur. | O |
| R01-05 | Fethedilen topraklar, dış üretim kampları, dış savunma kuleleri, ileri kışlalar, Kadim Hisar sahipliği Merge sırasında korunur. | O |
| R01-06 | Skill Tree korunur (şimdiki V0.5 politikası). | O |
| R01-07 | Kral, XP, ekipman, ırklar, koleksiyon, kalıcı gelişimler korunur. | O |
| R01-08 | Merge yeni Kale tavanı ve içerik erişimi açar; Kale mevcut seviyesinde kalır. | O |
| R01-09 | Ana köy sunucular arasında kalıcıdır; dış dünya sunucuya özeldir. | D |
| R01-10 | Eski medeniyet Age sistemi kaldırılır; içerik kilitleri Merge'e bağlanır. Kale ana ilerleme göstergesidir. | D |

## R0.2 — Köy ve inşaat
| ID | Karar | Durum |
|---|---|---|
| R02-01 | Kale genişlemeyi açar; oyuncu kaynak ödeyerek genişletir. | O |
| R02-02 | Her kaynak için ayrı depo kapasitesi. | O |
| R02-03 | Daha çok inşaat işçisi inşaatı hızlandırır. | O |
| R02-04 | Başlangıçta tek inşaat slotu; Merge veya Robux ile artar. | O |
| R02-05 | Her askeri bina yalnızca kendi sınıfının kapasitesini artırır. | O |
| R02-06 | Bütün sur tek işlemle yükseltilir. | O |
| R02-07 | Bina sayısı sınırı Kale + Skill Tree. | O |
| R02-08 | Köy 12×12 başlar, en fazla 20×20; bina ve sur seviyesi Kale'yi aşmaz. | D |
| R02-09 | Üretim binası seviyesi işçi slotu, toplama hızı ve taşıma kapasitesi sağlar; binaya işçi atanır. | D |
| R02-10 | İnşaat süreli; sur otomatik sınırda, büyüdüğünde taşınır; kapılar ve onarım bulunur. | D |

## R0.3 — Ekonomi
| ID | Karar | Durum |
|---|---|---|
| R03-01 | Shard Merge'de korunur. | O |
| R03-02 | Altın dahil bütün normal kaynaklar çevrimdışı üretilebilir (Shard normal üretim kaynağı değildir). | O |
| R03-03 | Çevrimdışı süre 4 saat; Skill Tree ile 8 saate kadar. | O |
| R03-04 | Çevrimdışı verim %50; Skill Tree ile %75'e kadar. | O |
| R03-05 | Dış kamplar çevrimdışı üretmez. | O |
| R03-06 | Gıda sıfırsa işçiler %25 yavaşlar; gıda üretimi etkilenmez. | O |
| R03-07 | Altın ve Shard da kapasiteyle sınırlı. | O |
| R03-08 | Depoyu aşan normal üretim kaybolur. | O |
| R03-09 | Dış bölge riski arttıkça üretim verimi artar. | O |
| R03-10 | Altın çark, Merge, pazar ve özel geliştirmelerde kullanılır. | O |
| R03-11 | IronOre → Iron zinciri kaldırılır; doğrudan Demir. Altı kaynak: W/S/F/G/Iron/Shard. | D |
| R03-12 | Yumuşak maliyet eğrisi (seviye başına en fazla %20 hedefi); fiyatın dakika cinsinden üretim karşılığı gösterilir. | D |

## R0.4 — RNG ve koleksiyon
| ID | Karar | Durum |
|---|---|---|
| R04-01 | Common, Uncommon, Rare, Epic, Legendary, Mythic. | O |
| R04-02 | Irk ve kral bağımsız seçilir. | O |
| R04-03 | Keep varyantları ırk sistemine birleştirilir. | O |
| R04-04 | Bütün koleksiyon kategorilerinde dört çağ bulunur. | O |
| R04-05 | Irk dışındaki tekrar kazanılan koleksiyonlar Shard'a dönüşür. | O |
| R04-06 | Kraliyet Çarkı günde 1 ücretsiz hak + boss, Dungeon, başarımlar. | O |
| R04-07 | Altın ve Kraliyet çarkları ayrı pity sayacı kullanır. | O |
| R04-08 | Shard ile ırk açma ve çağ yükseltme mümkündür. | O |
| R04-09 | Koleksiyon tamamlama ödülleri kozmetik ve küçük kalıcı bonus. | O |
| R04-10 | Güvenli köyde ırk değişimi ücretsiz. | O |
| R04-11 | Irk kopyası Çağ 1→4 ilerletir, sonraki kopyalar Shard olur; bonus eğrisi %25/50/75/100. | D |
| R04-12 | Irk ekonomisi %30 ve savaşı %20 tavanı (V0.4 referansı); Mythic özel uzmanlık, kesin yeni tablo denge aşamasında. | D |

## R0.5 — Dünya
| ID | Karar | Durum |
|---|---|---|
| R05-01 | 8 oyunculu sunucu. | O |
| R05-02 | Köy doğuş noktası rastgele atanır. | O |
| R05-03 | 10 dakikada uygun bölgelerin %20'si yenilenir. | O |
| R05-04 | Fethedilmiş bölgenin kaynaklarını yalnız sahibi kullanır. | O |
| R05-05 | Toprak kapasitesi Kale + Skill Tree. | O |
| R05-06 | Her uygun bölge fethedilebilir. | O |
| R05-07 | Haydutlar karşı saldırıyı kazanırsa bölge kaybedilir. | O |
| R05-08 | Merge sonrasında geçici NPC saldırı koruması. | O |
| R05-09 | Üç aşamalı sis: keşfedilmemiş, keşfedilmiş, aktif görüş. | O |
| R05-10 | Aynı sunucuya dönüşte dış varlıklar 5 dakika korunur. | O |
| R05-11 | Dünya etkinlikleri boss, nadir kaynak, hazine ve yeni kamplar. | O |
| R05-12 | Yenilenmede bölge türü, kaynak ve düşman değişebilir. | O |
| R05-13 | 10–12 kenar doğuş noktası; 20×20 rezerv, yakın orman/taş garanti, ana yollar/merkez/safe ring sabit. | D |
| R05-14 | Fetihler/binalı bölgeler korunur; son 30 sn oyuncu birimi bulunan bölge atlanır; 1 dk önce uyarı. | D |

## R0.6 — Savaş
| ID | Karar | Durum |
|---|---|---|
| R06-01 | Piyade > Süvari > Okçu > Piyade; başlangıç karşı sınıf hasarı +%25, büyücü alan hasarı. | O |
| R06-02 | Birden fazla ordu grubu. | O |
| R06-03 | Dengeli, savunma, hücum, dağınık formasyon. | O |
| R06-04 | Açık dünyada NPC kaybı gerçek; koleksiyon korunur. | O |
| R06-05 | İsteğe bağlı otomatik asker yenileme, kaynak karşılığı. | O |
| R06-06 | İleri kışla asker eğitir ve kapasite sağlar. | O |
| R06-07 | Kral aurası yakındaki kendi birimlerine uygulanır. | O |
| R06-08 | Ortak temel yetenekler + nadir krallara özel yetenek. | O |
| R06-09 | Kral kayıpsız doğar, ordu savaşmaya devam eder. | O |
| R06-10 | Ordu, savunma, Kral GS ayrı hesaplanır; toplam gösterilir. | O |
| R06-11 | Normal düşmanlar bölge bazlı sabit; özel etkinlikler kontrollü ölçeklenir. | O |
| R06-12 | Kalıcı savaş bonuslarına tavan; geçici buff'lar ayrıca dengelenir. | O |

## R0.7 — Rekabet
| ID | Karar | Durum |
|---|---|---|
| R07-01 | Kadim Hisar kazananı en yüksek geçerli savaş katkısı. | O |
| R07-02 | Hisar yeniden fetih turu 30 dakika. | O |
| R07-03 | Taç ekonomi ve kozmetik prestij sağlar; savaş bonusu yok. | O |
| R07-04 | İlk sürümde oyuncular birbirinin toprağına saldırmaz. | O |
| R07-05 | Her 10 dk boss RNG; uzun süre çıkmazsa garanti. | O |
| R07-06 | Boss ödülü katkıya göre paylaşılır, birinciye ek ganimet. | O |
| R07-07 | Boss zorluğu tür ve katılımcı sayısı ile kontrollü ölçeklenir. | O |
| R07-08 | NPC raid ana köy, dış kamplar ve fethedilen topraklara uygulanır. | O |
| R07-09 | Ana köy raid kaybı: sur hasarı, asker ve sınırlı kaynak; binalar korunur. | O |
| R07-10 | Merge koruması 10 dakika. | O |
| R07-11 | Gerçek çevrimdışı oyuncuya yeni raid yapılmaz. | O |
| R07-12 | RNG Arena mevcut motorla korunur, varyant çağlarına uyarlanır. | O |
| R07-13 | Kalıcı ve haftalık global sıralamalar. | O |
| R07-14 | Haftalık ödül kozmetik, unvan, çark hakkı, sınırlı Shard. | O |
| R07-15 | Raid 30 sn ön uyarı, işçiler geri çekilir, otomatik savunma. | D |

## R0.8 — Dungeon
| ID | Karar | Durum |
|---|---|---|
| R08-01 | Kral ve ordu odaklı farklı karşılaşmalar. | O |
| R08-02 | Her 10 katta yeni tema ve düşmanlar. | O |
| R08-03 | İlk sürüm 10 kat, genişletilebilir altyapı. | O |
| R08-04 | Dungeon ilerlemesi Merge'de korunur. | O |
| R08-05 | Ücretsiz, sınırsız deneme. | O |
| R08-06 | Geçici asker kopyaları; gerçek asker kaybı yok. | O |
| R08-07 | Köy ekonomisi, inşaat ve otomatik savunma devam eder. | O |
| R08-08 | İlk tamamlama yüksek, tekrar azaltılmış ödül. | O |
| R08-09 | Her 5 katta mini boss, her 10 katta ana boss (10'un katlarında ana boss öncelikli). | O |
| R08-10 | Sweep: tamamlanmış katlarda günlük sınırlı kullanım ve azaltılmış ödül. | O |
| R08-11 | Ekipman yalnız dört çağ sistemiyle gelişir. | O |
| R08-12 | Kral ve ordusunun aktif savaş katkısından XP. | O |
| R08-13 | En yüksek kat, süre ve haftalık Dungeon sıralaması. | O |

## R0.9 — Pazar ve gelir
| ID | Karar | Durum |
|---|---|---|
| R09-01 | Kaynak pazarı fiyatları saatlik kontrollü RNG. | O |
| R09-02 | RNG pazarı ortak stok listesi, kişisel kota. | O |
| R09-03 | Robux ile yenileme yalnız kişisel stokta. | O |
| R09-04 | Özel binalar işçisiz otomatik üretir. | O |
| R09-05 | Özel bina kapasitesi Kale + Skill Tree. | O |
| R09-06 | Aynı kategoride en güçlü buff, farklı kategoriler beraber. | O |
| R09-07 | İksir 10 dk, çevrimdışı süre işlemez. | O |
| R09-08 | Game Pass: üretim, eğitim, inşaat, XP, şans, kontrollü PvE hasarı. | O |
| R09-09 | Altın ve Shard doğrudan Robux ile satılmaz. | O |
| R09-10 | Ücretli hasar Hisar, düello ve Arena'da hariç; dünya bossunda sınırlı. | O |
| R09-11 | 7 günlük giriş döngüsü; gün kaçırınca ilerleme korunur. | O |
| R09-12 | Çok aşamalı Anıt ve kalıcı bonus. | O |
| R09-13 | Pet sistemi ilk sürüm sonrasına. | O |
| R09-14 | Premium satış yalnız kayıt güvenliği ve ekonomi testleri tamamlanınca. | O |
| R09-15 | RNG pazarı 5 dk, özel binalar/iksirler Altın ile; Epik+ stok duyurusu. | D |
| R09-16 | Altın Çarkı sınırsız oyun içi Altın; Kraliyet Çarkı ücretsiz ve ek haklarla; ücretli çekiliş politika koşullu. | D |
| R09-17 | Ücretsiz oyuncu ilerleyebilir; ücretli oyuncu yaklaşık 2× hız hedefi. | D |

## R0.10 — Bütünleşik kararlar
| ID | Karar | Durum |
|---|---|---|
| R10-01 | Merge sonrası yeni NPC'ler kayıtlı boş görevlere otomatik atanır. | O |
| R10-02 | Merge sırasında inşaat korunur, NPC eğitim kuyruğu sıfırlanır. | O |
| R10-03 | Irk dışındaki koleksiyon çağları Shard ile yükseltilir. | O |
| R10-04 | Depoyu aşan özel ödüller bekleyen ödül sistemine alınır. | O |
| R10-05 | Offline üretimde iksir etkisi hariç, süre korunur. | O |
| R10-06 | Ekonomik Game Pass çevrimdışı aktif kalır. | O |
| R10-07 | Kapasite azalınca mevcut NPC korunur, yeni eğitim engellenir. | O |
| R10-08 | Mythic: özel uzmanlık ve kontrollü bonus artışı. | O |
| R10-09 | Aktif raid/karşılaşma bitmeden Merge engellenir. | O |
| R10-10 | Kaynak pazarı sınırlı ticaret kârına izin verir, istismar engellenir. | O |
| R10-11 | Merge koruması boyunca yeni fetih kısıtlanır. | O |
| R10-12 | V0.5 olarak konsolide et; V0.3 kodunu aşamalı dönüştür. | O |

## R3.1 — Onaylanan Migrasyon, Merge ve Bekleyen Ödül Politikaları (`U02` / `U03` / `U05`, 2026-12-13)
Ayrıntılı eşleme ve R3.2 dönüşüm manifestosu: [MIGRATION_POLICY.md](MIGRATION_POLICY.md) · [SCHEMA_V8_SPECIFICATION.md](SCHEMA_V8_SPECIFICATION.md).

| ID | Karar | Durum |
|---|---|---|
| U02-01 | Eski `Age 1 → Kale Lv.1`, `Age 2 → Kale Lv.3`, `Age 3 → Kale Lv.5`. | O |
| U02-02 | Eski `Age 3` kazanılmış Demir erişimi kalıcı legacy entitlement olarak korunur; `mergeCount` artırılmaz. | O |
| U02-03 | `IronOre` `3 cevher → 1 Demir` oranıyla dönüştürülür; kalan yukarı yuvarlanır (`ceil`); ek Odun kesilmez. | O |
| U02-04 | `IronSmelter` kaldırılır; doğrulanabilir yatırım maliyeti tamamen iade edilir. | O |
| U02-05 | Girdileri tüketilmiş üretim döngülerinin kazanılmış tarif çıktısı 1 kez teslim edilir; `OutputPending` kaybolmaz; daha önce teslim edilmiş çıktılar tekrar verilmez. | O |
| U02-06 | Kaldırılan `SmeltingEfficiency` ve `SmelterCapacity` yeteneklerinin doğrulanabilir yatırım maliyetleri iade edilir. | O |
| U02-07 | Eski Keep eşlemesi: `Standard → İnsan`, `Economy → Cüce`, `Military → Ork`; başlangıç koleksiyon çağı `1`; eski sahiplik ve seçim korunur (kesin ırk katalog/statları R8). | O |
| U02-08 | Eski `BattleTower` için birebir kat eşlemesi hedeflenir (gerçek eşdeğerlik R16'da doğrulanır); eski first-clear ve teslim kimlikleri korunur. | O |
| U03-01 | Bekleyen normal kaynak ödülleri Merge sırasında sıfırlanır; Shard, koleksiyonlar, ücretli teslim hakları ve korumalı migrasyon tazminatları korunur (karışık ödüllerde `SplitOnMerge`). | O |
| U03-02 | İksir envanteri ve aktif iksirlerin kalan çevrimiçi süreleri Merge sırasında korunur. | O |
| U03-03 | Merge sırasında NPC eğitim kuyruğu sıfırlanır ve ödenmiş bedeller iade edilmez; inşaat kuyruğu korunur. | O |
| U03-04 | Merge sonrası NPC görev doldurma önceliği: `Gıda → Odun → Taş → Demir → Diğer kayıtlı görevler`; kayıtlı olmayan yeni görev kendiliğinden oluşturulmaz. | O |
| U05-01 | Normal özel ödüllerde `50` kayıtlık kota, süre aşımı olmaması (`expiresAt = nil`) ve güvenli kısmi teslim; ücretli teslim hakları normal kotadan ayrıdır ve kaybolmaz. | O |

## Devralınan diğer hükümler
- Mobil Basit mod varsayılan, Komutan modu isteğe bağlı; aynı mekanikler, beceri avantajı yaklaşık %10 hedef. Alt 5 sekme: Köy, İnşa, Ordu, Gelişim, Koleksiyon. Sıradaki hedef çubuğu, dokunmatik hedef seçimi, joystick, PC kısayolları; büyük harita için StreamingEnabled test edilerek açılır (V0.4 §7 ve Revision Notes §13).
- Ordu bakım maliyeti, meslek/yorulma, komşuluk bonusu, tohum/mutasyon ve genel boş işçi otomatik iş arama yok. Merge sonrası kayıtlı görev doldurma, genel otomatik iş aramadan farklıdır.
- Kaynak tükenmesi ve gıdanın sürekli üretimi V0.3'ten devralınır. Çark/özel bina fiyatları, GS formülü, Kale tavan tablosu, koruma ayrıntıları, taşma kotaları henüz açık.
- `DEFERRED_FEATURES.md` açık tasarım parametrelerini ve tarihsel notlardan gelen belirsiz kapsamı listeler.
