# V0.5 — Sistem bağımlılıkları ve veri sahipliği

**Durum:** Teknik mimari önerisi; mevcut kodun tam bağımlılık grafiği değildir. R1 sırasında gerçek require, Remote, callback, loop ve kayıt yolları çıkarılmalı. Mevcut servis adları V0.3 raporlarına dayanır.

## Mimari ilkeler
- Aşamalı modüler monolit; ikinci savaş, ekonomi veya kayıt motoru yok.
- Kalıcı krallık ile sunucu dünyası ayrılır. İstemci görünüm ve komut üretir, kuralları sunucu uygular.
- Her verinin tek yetkili sahibi; değişiklikler servis API'sinden geçer. Servisler arası doğrudan tablo mutasyonu yok. Bootstrap yaşam döngüsü koordine eder; kural motoru değildir.
- Ortak katalog ve erişim çözümleyicisi, ModifierService, transaction/reward katmanı. Mevcut API'ler modülerleştirme aşamasında uyumluluk adaptörüyle korunur.

```mermaid
flowchart TD
  UI[Basit / Komutan UI] --> API[Sunucu komut ve yetki katmanı]
  API --> P[İlerleme / Merge]
  API --> B[Köy / inşa / eğitim]
  API --> R[RNG / Pazar / ödül]
  API --> C[Savaş / karşılaşma]
  P --> S[Kalıcı profil ve oturum]
  B --> E[Ekonomi ve kapasite]
  R --> E
  E --> S
  C --> E
  P --> CAT[Katalog / erişim]
  B --> CAT
  R --> CAT
  C --> MOD[ModifierService / bağlam]
  B --> MOD
  E --> MOD
  MOD --> CAT
  C --> W[Chunk / toprak / dünya olayları]
  B --> W
  W --> N[Navigasyon ve bölgesel indeks]
  S --> DS[DataStore yetkili kayıt]
```

Oklar önerilen işlevsel bağımlılıktır; doğrudan Luau require zorunluluğu değildir. Döngüsel bağımlılıkları callback/port ve koordinatör üzerinden çöz; örneğin Economy kapasite hesaplamak için Building'i doğrudan karşılıklı require etmesin.

## Veri sahipliği ve servis dönüşümü

| Mevcut servis / modül | Yeni sorumluluk | Bağımlılık ve değişim |
|---|---|---|
| Config, ContentCatalog | Veri tabloları, ID, 6 rarity, stage, Merge erişimi | Ortak saf veri; eski Age alanlarını migrasyon dışında kaldır |
| PlayerStateService | Kalıcı kayıt, session, migrasyon, operation dedup | Tek yetkili kayıt; reward/receipt/offline atomikliği |
| WorldSessionService | Krallık yükleme, dünya üyeliği, rejoin, Merge koordinasyonu | Yeni köy yaratmadan aynı krallık; cross-server fencing |
| MergeService | Uygunluk, önizleme, kısmi reset planı | Progression, ledger, session, görev, world guard |
| EconomyService | Cüzdan, ayrı kapasiteler, harcama/üretim/ödül | Capacity port, dayanıklı kayıt, ModifierService |
| PassiveIncomeService | Köy pasif gelirleri | Economy grant, süre, bonus snapshot |
| BuildingService | Bina kimliği/konum/seviye; inşa işi | Plot, Economy, access, work progress |
| PlotService | Rastgele rezerv, yerel grid ve genişleme | WorldGenerator, navigation değişimleri |
| UnitService | İşçi, görev şablonu, eğitim/iş ataması | Building, Resource, Economy, Navigation, Modifier |
| CombatService | Savaş kural ve koordinasyonu | Soldier/Guard/Enemy/Tower modülleri, ortak AttackResolver |
| NavigationService | Bölgesel yol bulma, nesil geçersizliği | Chunk, plot, engel indeksleri |
| ResourceService | Düğüm, erişim, tükenme ve respawn | Chunk nesli, Territory yetkisi, Economy teslimat |
| SkillService | Kalıcı skill, erişim ve kapasite katkısı | Progression, Economy, Modifier |
| ModifierService | Tek stat/bonus pipeline ve context filtresi | Catalog ve read-only stat snapshot; döngü yok |
| RNGService | Çark, pity, sahiplik, çağ ve Shard işlemleri | Catalog, access, Economy/reward, policy |
| ProductionService | İşçisiz bina üretimi ve ortak iş zamanlama için yeniden kullanım adayı | Eritme mekaniği kaldırılır; OutputPending ve idempotence korunabilir |
| TradeService | Saatlik fiyat ve kaynak ticareti | Economy, epoch ve işlem dedup |
| EncounterService / EncounterCatalog | Tek Dungeon merdiveni, geçici NPC kopyası | Combat context, King, reward, session |
| KingService | Kral konumu, aura, yetenek ve ölüm | Combat, Modifier, Navigation, XP |
| TerritoryService | Bölge sahibi, dış yapı izinleri, fetih/kayıp | Chunk, session, Building, Combat |
| WorldBossService | Boss yaşam döngüsü ve katkı | WorldEvent, ortak Combat ve reward |
| DuelService | ArmyDuel ve CollectionArena | Social invite, Catalog, Modifier, Combat/reward stats |
| SocialService | Davet ve sıralama okuma | Yetki, session, sıralama projection |
| Bootstrap / HUD / SharedWorldUI | Yaşam döngüsü, Remote routing / küçük UI modülleri | Public API; sunucu yetkilendirmesi |

## Yeni sorumluluklar (ayrı servis olmak zorunda değil)

| Sorumluluk | Önerilen sahip | Ana veri |
|---|---|---|
| Progression / Capacity | Config + resolver modülü | Merge/Kale/skill erişim ve limit tablosu |
| Construction / Training jobs | Building/Unit ve ortak job helper | jobId, workRemaining, rezerv, state |
| Reward settlement | PlayerState + Economy ortak işlem API | rewardId, pending, teslimat durumu |
| WorldGenerator / Chunk | Dünya modülleri | seed, chunkId, generation, protected |
| Exploration | Dünya modülü | oyuncu başına son bilinen ve aktif görüş |
| WorldEvent / Raid / Citadel | Dünya koordinatörü + Combat | eventId, raid state, katkı, sahiplik |
| Buff / MarketStock | Ekonomi alt modülleri | kalan süre, epoch, kişisel kota |
| Receipt / Policy | Premium sınır katmanı | receiptId, entitlement, policy, delivery |
| GS / Ranking | read-only projection | kalıcı/haftalık metrik, leaderboard snapshot |

## Yaşam döngüsü ve mutasyon sınırları

| Olay | Önce | Atomik / yetkili değişim | Sonra |
|---|---|---|---|
| Giriş | session edin, şema doğrula | migrate + offline + timestamp | köy tahsis, bina/NPC yükle, uygun rejoin |
| Merge | savaş/raid engeli, freeze | profil, kaynak, NPC reset, mergeCount, operationId | dünya sahipliğini koru, yeni nesil, 2 işçi, koruma |
| Ayrılma | yeni emirleri durdur, üretim flush | snapshot + release/session politikası | dış varlık 5 dk rezerv, eski mutasyon yasak |
| Chunk refresh | aday ve uyarı | recheck, nesil artışı, değişim | rota/target/cache invalidation |
| Bölge kaybı | eventId doğrula | owner temizle, dış kapasiteyi güncelle | bina/iş/atama temizliği, overcap |
| Ödül | sonuç ve eligibility | rewardId + wallet/pending + progression | bildirim, güvenli tekrar |
| Satın alma | receipt/policy | dayanıklı teslimat + receipt dedup | PurchaseGranted ancak commit sonrası |

## R1'de gerçek koddan çıkarılacaklar
Require DAG/cycle, servis başlatma ve cleanup sırası, bütün Remote ve doğrulayıcıları, Heartbeat/tick bütçesi, mutasyon sahipleri, kayıt şeması, Age/IronOre referansları, test senaryoları, feature flags. Eski bağımlılık haritası korunmalı; yeni harita gerçek bulgularla revize edilmeli.
