# Idle Kingdoms V0.5 — R20 FINAL Bütünleşik Kabul, Denge ve Performans Raporu

- **Dal:** `development/v0.5`
- **Aktif Üretim Şeması:** `SchemaMigrations.SCHEMA_VERSION = 7` (`default.project.json` değişmedi; `runtime_importers = 0`, `Baseline comparison diffs = 0`)
- **Güvenlik Bayrakları:** `9/9 false` (canlı DataStore, `OrderedDataStore`, `MarketplaceService.ProcessReceipt`, ücretli satışlar ve v8 aktivasyonu KAPALI)
- **Korunan Referanslar:** `main = 7212bc7`, `v0.3-mechanics-baseline = 24797e1`

---

## 1. R20-B — Runtime Güvenlik Kapanışı ve Oynanabilir İzole Studio Prototipi

### 1.1 Kapatılan 12 Runtime Güvenlik & Entegrasyon Eksikliği (`V05GameRuntime.luau`)
1. `GatherResource`: İstemci `amount` değeri yoksayılır; gerçek `DynamicWorldService.HarvestResourceNode` + `TerritoryConquestService.CanHarvestChunkResource` + `VillageConfigV05` taşıma kapasitesi (`<=25`) + 256'lık sınırlı `_deliveredLoadIds` halkası kullanılır.
2. `AssignWorker`: Yalnız doğrulama değil; `assignmentTemplates` ve `worker.assignedTemplateId`/`targetBuildingId`/`state = "Assigned"` mutasyonları kalıcı uygulanır.
3. `ExploreMove`: Fiziksel hareket olmadan uzak chunk açılmaz; A* ile tek adımda en fazla 1 komşu chunk ilerlenir ve görüş yalnız gerçek `kingChunkId` için güncellenir.
4. Sunucu otoritesi: RNG, seed, `serverRollBps`, Raid sonucu (`resolveServerRaidOutcome`), `serverPriceEpoch`, `serverStockEpoch`, `inSafeVillage` (`kingChunkId == villageChunkId`) ve UTC `dayKey`/`weekId` kesinlikle sunucudan hesaplanır.
5. Geçici durum korunumu: `flushTransientState` + `syncPlayerRecord` ile çevrimiçi buff süresi ve yazılmamış üretim deltaları `UpdateAsync` mutasyonlarında korunur.
6. Yaşam döngüsü & TTL: `JoinOrRejoinPlayer` (300 sn rezerv varsa otomatik `RejoinPlayer`), 60 sn'de bir otomatik `SessionFenceRejoin.RenewSessionLock` ve `DisconnectPlayer` içinde `ReleaseSession` → `OnPlayerDisconnected` kilitsiz sıralaması.
7. Yeniden başlatmaya dayanıklı `operationId`: `worldRunId .. ":" .. prefix .. ":" .. userId .. ":" .. seq`.
8. Otomatik sunucu zamanlayıcıları (`Tick`): `constructionJobs`, `trainingJobs`, `externalConstructionJobs`, 30 sn Raid `Warning -> Active` ve bekleyen iki oyunculu Arena istatistik tekrarları otomatik işlenir; 600 sn'den eski tamamlanmış Raid/Dungeon/Arena kayıtları RAM'den temizlenir.
9. Otomatik iki oyunculu Arena kaydı: `ArenaAction "Resolve"` sonrası `CommitBothPlayersMatchStats` (`MutationGuardV05`) otomatik yürütülür, kısmi hata `pendingArenaStatCommits` kuyruğuna alınır.
10. Sanitize edilmiş istemci snapshot'ı: `BuildClientSnapshot(userId, now, force)` iç makbuzları (`rewardReceipts`, `pendingIntents`, `operations`) ve rakip gizli kadrolarını dışlar; `snapshotVersion` ile temiz tikleri atlar.
11. Debug izolasyonu: `DispatchStudioDebugAction` yalnız `allowStudioDebug == true` ve `studioAuthorized == true` olduğunda çalışır; normal istemci Remote'larından kapalıdır.
12. Yabancı oyuncu reddi & v7→v8 hook: Raid `Warn`/`Start`/`Resolve`, `BuildExternal Complete`, `Dungeon Complete` sahiplik kontrolleri + `migrationHook` içinde gerçek `SchemaV8Migration.MigrateToV8` çağrısı.

### 1.2 İzole Studio Prototip Mimarisi (`v05_test.project.json`)
- **Çalışma Modları (`V05TestBootstrap.server.luau`, `RunService:IsStudio()` korumalı):**
  - `MemoryTest` *(varsayılan)*: Sıfır `DataStoreService` çağrısı; tek ve çok oyunculu yerel testler için güvenli bellek adaptörü.
  - `IsolatedDataStoreTest`: Yalnız `ServerStorage` üzerinde `V05_TestMode = "IsolatedDataStoreTest"` **ve** `V05_AllowIsolatedDataStore = true` öznitelikleri açıkça ayarlandığında etkinleşir (`IdleKingdoms_V05_IsolatedTest_V1`). Başarısız olursa **fail-closed (`error`)** durur; sessizce `MemoryTest`'e dönmez.
- **Fiziksel Dünya & İstemci:**
  - `v05_test_src/Server/V05WorkspaceBuilder.luau`: `Workspace.V05World` altında 9×9 biyom karoları, K/G & D/B ana yollar, `AncientCitadel (0,0)`, oyuncu başına 20×20 köy pedi/Kale/Sur/binalar, tükenip yenilenen kaynak düğümleri, Kral işaretçisi ve `workspace:Raycast` LoS yardımcısı.
  - `v05_test_src/Client/V05CameraController.client.luau`: 2.5D açılı RTS kamera (WASD/Ok pan, fare tekerleği zoom, `Space` Kale odağı).
  - `v05_test_src/Client/V05PrototypeHUD.client.luau`: Üst kaynak/durum çubuğu + 5 sekme (`Köy`, `Dünya`, `Olaylar`, `Pazar/RNG`, `Meta/Arena`).
- **Kullanıcının Studio'da Açması:** Kök dizindeki gitignored `IdleKingdoms_V05_MemoryTest.rbxlx` dosyası doğrudan Roblox Studio ile açılıp Play / Local Server (2P–8P) başlatılabilir. Açık bulut v7 Studio yeri (`placeId: 87777069132474`) **hiç değiştirilmemiştir**.

---

## 2. R20-C — Offline Analitik Denge ve Performans Ölçümleri (`tools/r20c_balance_and_perf_sim.luau`)

> **UYARI:** Aşağıdaki CPU/tick ve A* süreleri **Lune 0.10.5 offline VM simülasyonudur**; canlı Roblox Studio istemci FPS, fizik veya `workspace:Raycast` ölçümü **değildir**.

### 2.1 Ekonomi, Kale & Merge Temposu (Geçici `U01` / `U04` / `U06` / `U07` / `U08`)
- **M0 Temel Depo Tavanları:** `Wood=800`, `Stone=800`, `Food=800`, `Gold=4000`, `Iron=400`.
- **Kale Maliyet Eğrisi (Seçili Seviyeler):**
  - `Lv.2`: `Wood=139, Stone=104, Food=93, Gold=70, Iron=0` (`Work=30s`, `12×12`)
  - `Lv.5`: `Wood=217, Stone=163, Food=145, Gold=109, Iron=0` (`Work=46s`, `14×14`)
  - `Lv.10`: `Wood=456, Stone=342, Food=304, Gold=228, Iron=44` (`Work=92s`, `16×16`)
  - `Lv.15`: `Wood=959, Stone=719, Food=639, Gold=479, Iron=88` (`Work=185s`, `18×18`)
  - `Lv.20`: `Wood=2013, Stone=1510, Food=1342, Gold=1007, Iron=177` (`Work=371s`, `20×20`)
- **Merge Kapıları:**
  - `M0 -> M1`: `ReqKeep=Lv.5`, `KeepCap=Lv.10`, `FeeGold=10000`, `Slots=1`, `MaxPlot=16×16`
  - `M1 -> M2`: `ReqKeep=Lv.10`, `KeepCap=Lv.15`, `FeeGold=25000`, `Slots=2`, `MaxPlot=18×18`
  - `M2 -> M3`: `ReqKeep=Lv.15`, `KeepCap=Lv.20`, `FeeGold=60000`, `Slots=2`, `MaxPlot=20×20`
- **Tespit Edilen Denge Notu (`U01` vs `U04`):** Temel M0 Altın tavanı `4,000`, Merge 1 ücreti `10,000`'dir; bu nedenle Merge 1 öncesi Hazine/Depo yükseltmesi zorunludur. İsteğe bağlı olarak R21 öncesi kullanıcı onayıyla `U01`/`U04` ayarı yapılabilir.

### 2.2 10.000 Çevirme RNG Monte Carlo (`MarketWheelConfigV05` Gerçek Havuzları)
- **GoldWheel (`5,000` çevirme, `pity=20`):** `208` pity tetiklemesi, `23,140` doğrudan Shard, dağılım: `C=2206`, `U=1157`, `R=1341`, `E=296` (%5.92 efektif Epic).
- **RoyalWheel (`5,000` çevirme, `pity=10`):** `102` pity tetiklemesi, `124,950` doğrudan Shard, dağılım: `R=3693`, `L=903` (%18.06), `M=404` (%8.08).

### 2.3 Savaş, Dungeon & Arena Denge Özeti
- Karşı-sınıf üçgeni çarpanı: `1.25x` (`CombatConfigV05`).
- `CollectionArena` takım bütçesi: `100` puan (`ArenaConfigV05`).
- Dungeon (`10` kat, günlük `5` Sweep): `F1 DiffPower=120 (20 Shard)`, `F5 Mini-Boss DiffPower=520 (60 Shard)`, `F10 Boss DiffPower=1800 (180 Shard)`.

### 2.4 Çok Oyunculu Tick, Dirty-Snapshot ve `TD01` Payload Ölçümleri (Offline Lune CPU)
| Senaryo | Süre (60 tick) | Ort. / Tick | Temiz Atlanan Snapshot | Tasarruf |
| --- | --- | --- | --- | --- |
| `1P` | `0.66 ms` | `0.011 ms` | `60 / 60` | `%100.0` |
| `2P` | `0.69 ms` | `0.011 ms` | `120 / 120` | `%100.0` |
| `4P` | `0.81 ms` | `0.013 ms` | `240 / 240` | `%100.0` |
| `8P` | `0.93 ms` | `0.015 ms` | `480 / 480` | `%100.0` |

- **100× A\* (`c_-4_-4 -> c_4_4`):** `100/100 ok`, toplam `19.74 ms`, ortalama `0.197 ms`.
- **`TD01` Epoch Rollover (`180` ödül makbuzu):** Öncesi `14,725 bayt` (`nearCap=true`) → Sonrası `2,164 bayt` (`count=0`, `archivedEpoch=2`, `status=Committed`) — **%85.3 boyut azalması**.

---

## 3. U01–U26 Geçici Denge Durumu & R21 Hazırlık Kararı

- **Onaylı Politikalar:** `U02`, `U03`, `U05` (13 kullanıcı kararı kalıcı koda işlendi ve doğrulandı).
- **Geçici / Onay Bekleyen Denge Parametreleri (`PROVISIONAL_UNAPPROVED = true`):** `U01`, `U04`, `U06–U26` tüm V0.5 config modüllerinde merkezi olarak ayrılmış, üretime kapalı tutulmuştur.
- **Kapanış ve R21 Kararı:**
  - **Offline / Statik Mimari Kapısı:** **PASS** (tüm `src`/`tests`/`tools`/`v05_test_src` derleme PASS, 17 offline test paketi 0 hata, `v05_test.project.json` + `default.project.json` Rojo build exit=0, `Baseline comparison diffs = 0`).
  - **Canlı Studio / Multiplayer / Real DataStore Kapısı:** **`NotRun` / `RuntimeVerificationPending`** (kullanıcının açık bulut v7 Studio oturumuna dokunulmadığı için `IdleKingdoms_V05_MemoryTest.rbxlx` üzerinde kullanıcı onaylı Studio Play ve `IsolatedDataStoreTest` oturumu gereklidir).
  - **Üretim Aktivasyonu:** **`ProductionActivationBlocked`** (`F05 W6` canlı DataStore kanıtı, `U01/U04/U06–U26` final denge onayı, canlı 2P/8P Studio testi ve `9/9` güvenlik bayrağı).
  - **R21 Hazırlığı:** **Koşullu Hazır (OfflineReady)** — V0.5 sunucu ve istemci snapshot/aksiyon sözleşmeleri R21 UI katmanı için stabildir; canlı Studio prototip testi tamamlandığında R21'e geçilebilir.
