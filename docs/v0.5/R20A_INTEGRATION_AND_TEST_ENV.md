# Idle Kingdoms V0.5 — R20-A Teknik Entegrasyon, Denge Analizi ve R20-B Studio Test Planı

**Dal:** `development/v0.5`
**Durum:** `OfflineVerified` (`1310/1310` offline Lune assertion) · `RuntimeVerificationPending` · `ProductionActivationBlocked`

---

## 1. Görev A — R4–R19 Gerçek Runtime Çağrı Zinciri (`V05GameRuntime`)

Tek yetkili kompozisyon: [V05GameRuntime.luau](../../src/ServerScriptService/V05Runtime/V05GameRuntime.luau) (`0` `require()`, tüm servisler `deps` üzerinden bağlanır; aktif v7 `Bootstrap.server.luau` dokunulmadı).

| Akış | İstek / Olay | Yetkili Servis | Kalıcılık & Koruma | İstemci Snapshot |
|---|---|---|---|---|
| **Oturum / Köy** | `JoinPlayer` / `DisconnectPlayer` / `RejoinPlayer` | `SessionFenceRejoin` + `DynamicWorldService` + `TerritoryConquestService` | `AcquireSession` / `ReleaseSession`, 300 sn rejoin rezervi, otomatik `P2-R01` intent kurtarma | `snap.world`, `snap.retention` |
| **Kaynak / İşçi** | `GatherResource`, `AssignWorker` | `VillageNpcService` + `EconomyLedgerService` | Zorunlu `loadId` dedup, `maxCarryCapacity`, `generation` kontrolü | `snap.world`, `snap.telemetry` |
| **İnşaat / Özel Bina** | `BuildOrUpgrade`, `PlaceSpecialBuilding`, `CompleteSpecialBuildingConstruction` | `ConstructionService` + `MarketWheelBuffService` | R6 süreli iş + slot/alan/kapasite rezervi + `MutationGuardV05`, tamamlanmadan 0 üretim | `snap.market`, `snap.telemetry` |
| **Eğitim / Kale / Merge** | `TrainNpc`, `UpgradeKeep`, `ExecuteMerge` | `VillageNpcService` + `KingdomMergeService` | Aktif Raid/Dungeon Merge engeli, atomik `CommitPersistentMerge` | `snap.king`, `snap.meta` |
| **Koleksiyon & Bonus** | `SwapRaceOrKing`, R9 | `CollectionService` + `ModifierServiceV05` | Güvenli köy içi ücretsiz swap, 9 bağlamlı tavan/filtre | `snap.king`, `snap.market` |
| **Keşif / Savaş / Fetih / Dış Yapı** | `ExploreMove`, `AttackAndConquer`, `BuildExternal` | `DynamicWorldService` + `ArmyCombatServiceV05` + `TerritoryConquestService` | Yetkili savaş kaydı (0 sahte boolean), `P2-R01` kalıcı `ExternalConstructionIntent` + çökme iadesi | `snap.world`, `snap.territory`, `snap.army` |
| **Savunma / Raid** | `RaidAction` | `DefenseRaidService` | Çevrimdışına yeni raid yok, 30 sn uyarı, işçi geri çekilmesi, ana köy yıkılmaz | `snap.defense` |
| **Kral / Boss / Hisar** | `MoveKing`, `BossOrCitadelAction` | `KingServiceV05` + `WorldEventsService` | Katkı bazlı XP, 3 bileşenli GS, Hisar 0 paid, Boss %20 paid cap + R10 chunk kilidi | `snap.king`, `snap.worldEvents` |
| **Dungeon** | `DungeonAction` | `DungeonService` + `ArmyCombatServiceV05` | B2: gerçek yetkili kat savaşı zorunlu, sunucu süresi, R5 pending taşma | `snap.dungeon` |
| **Pazar / Çark / İksir** | `MarketOrWheelOrPotion` | `MarketWheelBuffService` + `MutationGuardV05` | B1: deterministik pre-UpdateAsync roll, R5 pending taşma (yüksek bakiye korunur), kapalı paid spin engeli | `snap.market` |
| **Anıt / Günlük / Sıralama** | `ProgressionMetaService` | `ProgressionMetaService` | 7 gün sıfırlanmaz, çok aşamalı R6 Anıt, pure Ranking adaptörü | `snap.meta` |
| **Arena / Düello** | `ArenaAction`, `CommitBothPlayersMatchStats` | `ArenaDuelServiceV05` | B5: 180 sn 1:1 sim, katılımcı forfeit kontrolü, iki oyunculu kısmi retry, `duelReceipts` | `snap.arena` |

---

## 2. Görev H — U01–U26 Açık Denge Çelişkileri ve R20-C Telemetri Noktaları

> **Not:** Aşağıdaki tespitler yalnızca statik/offline denge gözlemidir; **kullanıcı onayı olmadan hiçbir kesin denge kararı verilmemiştir**. Tüm `U01–U26` parametreleri `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false` durumundadır.

1. **İlk Oyuncu Başlangıç Süresi vs İnşaat Maliyeti (U01/U07/U08):** Sıfır kaynak + 2 işçiyle ilk Farm (`~20s`) ve House (`~20s`) ulaşılabilir; ancak Keep Lv.1→5 maliyeti ile Lv.1 depo kapasitesi (`800W`) arasında Depo/Warehouse yükseltme sırası zorunlu hale gelmektedir (R20-C'de ortalama ilk 15 dk akışı ölçülecek).
2. **İlk Merge Erişilebilirliği (U01/U04):** `Merge 0→1` Altın bedeli (`10000G`) Keep Lv.5 + GoldVault Lv.5 tavanının (`18016G`) altındadır; ancak ücretsiz oyuncunun `10000G` biriktirme süresi (pasif gelir + Pazar + Dungeon) canlı oturumda doğrulanmalıdır.
3. **Özel Üretim Binaları vs Normal İşçi Ekonomisi (U10/U22):** `Special_AutoSawmill` (`24 Wood/dk`) işçisiz üretim sağlar; erken aşamada işçili Orman üretimine göre baskın olup olmadığı R20-C'de karşılaştırılacaktır.
4. **RNG Çarkları & Pity Ekonomisi (U21):** Altın Çarkı (`250G`, 20 pity) ile Pazar Altın akışı ve Kraliyet Çarkı (günlük 1 ücretsiz + Boss/Dungeon/Başarım hakları, 10 pity) arasındaki Shard üretimi, Shard depo tavanı (`750` M0 → `3000` M3) ile uyumludur ancak ücretsiz vs ücretli ilerleme oranı R20-C'de simüle edilecektir.
5. **Savaş Gücü Tavanları (U11/U15/U17):** R9 kalıcı savaş tavanı (`+150%`), geçici buff tavanı (`+100%`) ve +%25 karşı-sınıf üçgeni birlikte yüksek burst oluşturabilir; canlı 8 oyunculu Boss/Hisar testinde TTK (time-to-kill) izlenmelidir.
6. **Telemetri Noktaları (`V05GameRuntime.telemetry` + `EvaluateReceiptRetentionStatus`):** `actionsDispatched`, `actionsSucceeded`, `actionsRejected`, `ticksExecuted`, `joins`, `disconnects`, `rejoins`, `rewardCount`, `duelCount`, `purchaseCount`, `pendingIntentCount`, `archivedRewardEpoch`, `archivedDuelEpoch`.

---

## 3. Görev I — R20-B İzole Studio Test Ortamı ve Çalıştırma Planı

### İzole Test Projesi (Aktif v7 İle Karışmaz)
- **Rojo Proje Dosyası:** [v05_test.project.json](../../v05_test.project.json) (aktif v7 `default.project.json` ve `Bootstrap.server.luau` tamamen ayrı tutulur).
- **Test Giriş Noktaları:** [V05TestBootstrap.server.luau](../../v05_test_src/Server/V05TestBootstrap.server.luau) (`RunService:IsStudio()` zorunlu korumalı) + [V05PrototypeHUD.client.luau](../../v05_test_src/Client/V05PrototypeHUD.client.luau).
- **İzole DataStore Namespace:** `IdleKingdoms_V05_IsolatedTest_V1` (Studio API kapalıysa otomatik bellek içi fallback; üretim ve v7 DataStore'larına erişmez).
- **Derleme Komutu (R20-B onaylandığında):** `rojo build v05_test.project.json -o IdleKingdoms_V05_Test.rbxlx` veya `rojo serve v05_test.project.json`.

### R20-B Canlı Studio Test Planı (Kullanıcı Onayı Bekliyor — Henüz Başlatılmadı)
1. **2 Oyunculu Testler:** Oturum kilidi, 300 sn rejoin + eski oturum reddi, PvP toprak saldırı engeli, iki oyunculu `CollectionArena` / `ArmyDuel` gizli hazırlık & istatistik kalıcılığı, `P2-R01` dış yapı iptal/çökme kurtarma.
2. **8 Oyunculu Yük Testleri:** 9×9 (81 chunk) deterministik harita + 8 oyuncu 20×20 rezerv, %20 chunk yenileme + 30 sn varlık kilidi + BFS bağlantılılık, 3 kademeli Fog of War istemci replikasyonu, WorldBoss ölçekleme & Hisar yarışı.
3. **Fizik / Performans / Bütçe Ölçümleri:** NPC hareketi & pathfinding, `workspace:Raycast` LoS, sunucu/istemci FPS, CPU frame time, RAM, ağ bant genişliği ve DataStore `UpdateAsync` dakikalık istek bütçesi.
