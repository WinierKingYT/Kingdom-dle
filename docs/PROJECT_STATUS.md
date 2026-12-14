# Proje Durumu — Idle Kingdoms (V0.0.2 Doğrulama Raporu)

**Son Güncelleme:** 2026-12-06  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1` (`103.267` bayt derleme OK)

---

## 1. Uygulanmış vs Doğrulanmış Özellikler

| Sistem | Uygulama Durumu | Doğrulama Durumu | Gerçek Kanıt / Not |
|---|---|---|---|
| **S0 — Kurulum & Rojo** | Tamamlandı | **Doğrulandı** | `Rojo 7.7.1`, `default.project.json`, `rojo build` OK. |
| **S1 — Dünya, Plot, Grid, Kamera** | Tamamlandı | **Doğrulandı (Tek İstemci)** | 4 plot, 12×12 grid, `ScreenPointToRay` isabeti, `StreamingEnabled = false`, `CameraType = Scriptable (FOV 26)`. |
| **S2 — İnşaat (Ev & Kışla)** | Tamamlandı | **Ev Doğrulandı / Kışla Kısmi** | `BuildHouse2` (`ok=true, PopCap=6`), T06 çakışma/sınır/kaynak reddi doğrulandı. Kışla yerleşimi yeterli taş birikimiyle manuel test edilmeli. |
| **S3 — Yaşayan Köy (NPC & Ekonomi)** | Tamamlandı | **Doğrulandı** | Gerçek zamanlı teslimat (`11 sn` içinde `Wood +4, Stone +3`), görev değişimi (T04), eş zamanlı 4 yetiştirme isteği (T08: `okCount=2, Pop=4/4, Food=0`), `5 sn` sonra 4 aktif işçi (T07). |
| **S4 — Gıda, Tarla, Çağ Atlama** | Tamamlandı | **Gıda & Red Doğrulandı / Başarılı Çağ Geçişi Manuel** | `Farm_1` atama (`ok=true`), Gıda ile işçi yetiştirme (`Food 40→20`), eksik koşulda çağ reddi (`En az 2 Ev gerekli`) doğrulandı. Başarılı `Age 1 → Age 2` geçişi + çift geçiş reddi manuel Play testinde doğrulanmalı. |
| **S4 — Kalıcı Kayıt (DataStore)** | Tamamlandı | **Doğrulanmadı (API Kapalı)** | `StudioAccessToApisNotAllowed` güvenli yakalandı (`pcall`), boş kayıtla ezme engellendi. Gerçek DataStore testi için Studio'da API Services açılmalı. |
| **S5 — PvE Savaş (Kışla, Asker, Kamp)** | Tamamlandı | **Ön Koşullar Doğrulandı / Tam Fetih Manuel** | `EnemyCamp` oluşumu, Kışlasız asker reddi, askersiz saldırı reddi doğrulandı. Tam fetih, tek seferlik ganimet ve başarısız saldırı sonrası yeniden saldırı manuel Play testinde doğrulanmalı. |
| **V0.0.1 Cilalama** | Tamamlandı | **Doğrulandı** | Üst barda canlı `+X/dk` üretim hızı, işçi/asker yönelim + yürüyüş sekmesi, gün ışığı. |

---

## 2. T01–T15 Kabul Testleri Matrisi

| ID | Senaryo | Durum | Kanıt / Not |
|---|---|---|---|
| **T01** | Yeni oyuncu girişi (plot, kale, ev, 2 işçi, stok) | **Doğrulandı** | `Wood=60, Stone=20, Food=40, Pop=2/4, Workers=2`. |
| **T02** | Kamera pan/zoom, Köye Dön, UI tıklama izolasyonu | **Doğrulandı** | Kullanıcı tarafından Studio Play'de onaylandı. |
| **T03** | İşçiyi ağaca / taşa / tarlaya ata → teslimat | **Doğrulandı** | `11 sn` içinde gerçek teslimat: `Wood 60→64 (+4)`, `Stone 20→23 (+3)`. |
| **T04** | İşçi görevini değiştir (çift üretim yok) | **Doğrulandı** | `Wood → Stone` geçişi temiz; `carryAmount = 0` sıfırlanır. |
| **T05** | Geçerli ev inşa et | **Doğrulandı** | `BuildHouse2`: `ok=true, PopCap=6`, maliyet düştü. |
| **T06** | Çakışma, sınır dışı, yetersiz kaynak reddi | **Doğrulandı** | Üçü de `ok=false`, kaynak ve grid değişmedi. |
| **T07** | İşçi yetiştir / kapasite doluyken red | **Doğrulandı** | `2/4 → 4/4` (5 sn sonra 4 aktif işçi); 5. istek reddedildi. |
| **T08** | Eş zamanlı tekrar inşaat / yetiştirme isteği | **Doğrulandı** | 4 eş zamanlı `RecruitWorker` → yalnızca `2` kabul (`Pop=4/4, Food=0`). |
| **T09** | Normal oynanışla 2 → 10 işçiye ulaşma | **Manuel Test** | Ekonomi döngüsü çalışıyor; tam 5–12 dk oynanış testi manuel yapılmalı. |
| **T10** | İkinci oyuncu katılımı (ayrı plot/kaynak/NPC) | **Manuel Test** | `PlotService` çoklu plot atıyor; 2-Player Test Server ile doğrulanmalı. |
| **T11** | Başkasının NPC'sine / yapısına işlem gönderme | **Doğrulandı (NPC) / Yapısal (Bina)** | `AssignWorker("Worker_999999")` → `ok=false ("Bu işçi sana ait değil")`. `PlaceBuilding` sunucuda yalnızca oyuncunun kendi plot'unu kullanır. |
| **T12** | Rota engeli / geçersiz kaynak | **Kapsam İçi Basit** | Sabit kaynak düğümleri düz hat rotası kullanır; geçersiz `resourceId` reddedilir. |
| **T13** | Oyuncu ayrılır ve tekrar girer (temizlik) | **Uygulandı / Manuel Test** | `PlayerRemoving` tüm servislerde (`Combat`, `Unit`, `Building`, `Economy`, `Plot`) temizlik yapar. |
| **T14** | Mobil emülasyon ve masaüstü | **Masaüstü Doğrulandı / Mobil Manuel** | Touch pan/pinch/tap kodlandı; `Test → Device` ile manuel doğrulanmalı. |
| **T15** | 2 oyuncu × 10 işçi performans testi | **Manuel Test** | Studio `2 Players` oturumunda ölçülmeli. |

---

## 3. Manuel Doğrulama Adımları

### A. DataStore Kalıcı Kayıt Testi (S4)
1. Roblox Studio'da `Home → Game Settings → Security → Enable Studio Access to API Services` seçeneğini açın ve kaydedin.
2. Play açın → 1 Ev inşa edin, 1 işçiyi Oduna atayın → Stop (`PlayerRemoving` kaydı yazar).
3. Tekrar Play açın → kurduğunuz evin, kaynakların ve işçi görevinin korunduğunu doğrulayın.

### B. Tam Oynanış Döngüsü (S4 Çağ Atlama + S5 PvE Fetih)
1. Play açın (hile olmadan): 2 işçiyi Odun/Taş/Gıda'ya atayın.
2. `50 Odun + 30 Taş` birikince **`İnşa → Kışla`** kurun.
3. **`Ordu → + Asker Eğit`** ile 2–3 asker eğitin (`10 Odun, 25 Gıda`) ve **`Haydut Kampına Saldır`**'a basın.
4. Kampın yıkıldığını, `+80 Odun, +50 Taş, +50 Gıda` ödülünün geldiğini ve tekrar saldırınca **"Haydut Kampı zaten fethedildi"** uyarısı verdiğini doğrulayın.
5. `120 Odun, 60 Taş, 60 Gıda` + `2 Ev` ile **`Çağ Atla`**'ya basın: **Krallık Çağı**, altın kale çatısı ve butonun kaybolması / tekrar basılamaması doğrulanır.

### C. İki Oyunculu Test (`Clients and Servers`)
1. Studio'da `Test → Clients and Servers → 2 Players → Start`.
2. `Player1` (`Plot #1`) ve `Player2` (`Plot #2`) ayrı plot, ayrı kaynak ve ayrı işçilerle başladığını; birbirinin arazisine inşa edemediğini doğrulayın.

---

## 4. V0.0.2 Son Doğrulama Sonuçları (2026-12-06 — `StudioTestHook` + Client Remotes)

### Servis & Remote Seviyesi Doğrulananlar (Gerçek Canlı Çalıştırma)
- **T12 (Geçersiz Düğüm & Boşa Çıkarma):** `AssignWorker(w1, "NonExistentNode")` → `ok=false ("Geçersiz kaynak düğümü")`; `AssignWorker(w1, "Idle")` → `ok=true, state=Idle`.
- **10 Nüfus Kapasitesi & Kışla:** 4 Ev + Ana Kale → `PopCap=10`; `PlaceBuilding("Barracks", 4, 7)` → `ok=true`.
- **Başarılı Çağ Geçişi & Mükerrer Red:** `AdvanceAge()` → `ok=true, Age=2 (Krallık Çağı)`, tam kesinti `W:-120, S:-60, F:-60`, kale çatısı altın `(0.85, 0.68, 0.19)`; 2. `AdvanceAge()` → `ok=false ("Zaten son çağdasın")`.
- **PvE Savaş, Fetih & Tek Seferlik Ganimet:** 2 Asker eğitildi → `AttackCamp()` → **`9 sn`** sonra `CampHP=0`, `campConquered=true`, tam ödül `W:+80, S:+50, F:+50`, `Survivors=2`; 2. `AttackCamp()` → `ok=false ("Haydut Kampı zaten fethedildi")`.
- **T11 (Gerçek İki Oyunculu Sahiplik — Simüle P2) & T13 (Çıkış Temizliği):** Mock Player 2 (`Plot #2`, gerçek `Worker_3`) oluşturuldu → gerçek Player 1 `Worker_3`'ü yönetmeyi denedi → `ok=false ("Bu işçi sana ait değil")`; Mock Player 2 çıkış temizliği → `PlotReleased=true, WorkersCleared=true`.
- **Çevrim Dışı Üretim Matematiği (S4):** `PlayerStateService.ComputeOfflineGain` doğrulandı → 2 saat (%50 verim): `W:720, S:480, F:720`; 20 saat (8 saat sınırı): `28800 sn, W:2880`.

### Kullanıcı Arayüzü / Manuel Doğrulama Gerekenler (MCP Dışı)
1. **Gerçek DataStore Kayıt/Yükleme (Madde 8):** Studio'da `Home → Game Settings → Security → Enable Studio Access to API Services` açılıp Play → Ev kur → Stop → Play ile doğrulanmalıdır.
2. **Hilesiz 2 → 10 İşçi Tam Oynanış (Madde 2 / T09):** Servis döngüsü doğrulandı; 5–12 dakikalık gerçek oyuncu arayüzü denge testi manuel yapılmalıdır.
3. **Gerçek 2 İstemcili Test Server (T10, T15) & Mobil Emülasyon (T14):** `Test → Clients and Servers → 2 Players` ve `Test → Device` ile manuel doğrulanmalıdır.

---

## 5. V0.0.3 & Canlı DataStore Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme:** `rojo build default.project.json` OK (`115.074` bayt).
- **Canlı DataStore (S4) — ARTIK DOĞRULANDI:** Studio API Services açıldıktan sonra önceki oturumdaki `Krallık Çağı` ve 4 Ev (`PopCap: 10`) hatasız geri yüklendi (`0 DataStore hatası`).
- **Ev Yükseltme (`Lv.1 → Lv.2`):** `UpgradeBuilding("House_1")` → `ok=true`, `PopCap: 10 → 12`, `WDelta: -60, SDelta: -25`, etiket `Ev Lv.2`, mavi taş çatı görseli; 2. yükseltme denemesi → `ok=false ("Bina zaten maksimum seviyede")`.
- **Rekabet Tablosu & Köy Ziyareti:** `RequestLeaderboard` → `Count=1 (#1 Eleven · Krallık Çağı · Pop 2/12)`; `[Rekabet]` paneli ve `[Ziyaret]` kamerası eklendi.

---

## 6. V0.2 — F0 & F1 (Ortak Emir Altyapısı) Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme:** `rojo build default.project.json` OK (`125.799` bayt).
- **F0:** `docs/GAME_DESIGN_V0.2.md` oluşturuldu; `DEC-003` (özel 2.5D Playable King) ve `DEC-007` (Ortak Emir Altyapısı) kaydedildi.
- **F1 Studio Play Doğrulaması (`IssueUnitCommand` — 0 script hatası):**
  - Çoklu `Move` (`{w1, w2}`): `ok=true, applied=2, state=MovingToPoint, src=Manual, auto=false`.
  - `HoldPosition`: `ok=true, state=Holding`.
  - `Return`: `ok=true, state=ReturningHome`.
  - `Gather` (`Tree_1`): `ok=true, state=MovingToResource, type=Wood`.
  - Yetenek kontrolü (İşçiye `Attack`): `ok=false ("İşçiler saldıramaz")`.
  - `ResumeAuto`: `ok=true, auto=true, src=Auto`.

---

## 7. V0.2 — F2 (Çift Kontrol Sistemi) Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme:** `rojo build default.project.json` OK (`139.240` bayt).
- **Studio Play Doğrulaması (0 script hatası):**
  - `Mod: Basit` / `Mod: RTS` geçiş butonu aktif; mod değişiminde emirler korunur.
  - `SimpleAutoBalance` ve `SimpleWorkerAdjust` F1 ortak emir hattını (`UnitService.IssueCommand`) kullanır.
  - **Manuel Emir Koruması:** `HoldPosition` verilen işçi (`w1State=Holding, auto=false`) `SimpleAutoBalance` tarafından ezilmedi.
  - **Gelişmiş RTS Modu (`InputController`):** Sol sürükle kutu seçimi (`SelectionBoxFrame` + 3D `SelectionBox`), `Shift` ekleme/çıkarma, sağ tık bağlamsal emirler (`Move`/`Gather`/`Attack`), `X` ile `Stop`.

---

## 8. V0.2 — F3 (RNG & Koleksiyon Temeli — Ana Bina Varyantları) Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme:** `rojo build default.project.json` OK (`151.260` bayt).
- **Studio Play Doğrulaması (0 script hatası):**
  - `BadEquipReject`: `ok=false ("Bu varyanta sahip değilsin")`.
  - `Roll1`: `ok=true, var=Standard, dup=true, shards=10, WDelta=-30, SDelta=-15`.
  - `Roll2`: `ok=true, var=Standard, dup=true, shards=20, AgePreserved=true, PopPreserved=true`.
  - `EquipStandard`: `ok=true, active=Standard` (mevcut çağ, binalar ve grid doluluğu korundu).

---

## 9. V0.2 — F4 (Playable King Temeli) Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme:** `rojo build default.project.json` OK (`162.383` bayt).
- **Studio Play Doğrulaması (0 script hatası):**
  - `KingSpawned = true` (`King_<UserId>` mor pelerin + altın taç ile Plot #1'de doğdu).
  - `KingMoveInput` ile `1.4 sn` yürüyüş: `MovedDist = 24.6` stud.
  - `KingGather` (`Farm_1` yakınında): `ok = true, type = Food, amt = 5` doğrudan medeniyet ekonomisine eklendi (NPC otomasyonu bozulmadan devam etti).

---

## 10. V0.2 — F5 (Ordu Genişletmesi) & F6 (Birleşik Oynanabilirlik Testi) Sonuçları (2026-12-06)

- **Rojo Derleme:** `rojo build default.project.json` OK (`165.237` bayt).
- **F6 Birleşik Studio Play Doğrulaması (Tek Oturum, 0 Script Hatası):**
  1. **Playable King (F4):** Yürüyüş + `KingGather` → `ok=true, type=Food, amt=5`.
  2. **Ortak Emir & İşçi (F1/F2):** `IssueUnitCommand({w1}, "Gather", {resourceId="Tree_1"})` → `ok=true, state=MovingToResource`.
  3. **RNG & Koleksiyon (F3):** `RollKeepVariant()` → `ok=true, var=Standard, shards=30`.
  4. **Ordu Türleri (F5):** `TrainSoldier("Infantry")` (`ok=true`) + `TrainSoldier("Archer")` (`ok=true`), `Total=2`.
  5. **PvE Fetih → RNG Ödül Bağlantısı (F5):** `AttackCamp()` → **`9 sn`** sonra `CampHP=0`, `ShardsDelta = +25`.

---

## 11. G0 Foundation Improvement Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme:** `rojo build default.project.json` OK (`171.328` bayt).
- **Studio Play Kabul Testleri (0 Script Hatası):**
  - **G0.2 (Asker Kapasitesi):** `cap=5`, `5` Piyade eğitildi, 6. istek reddedildi (`Asker kapasitesi dolu (5/5 — Yeni Kışla inşa et)`).
  - **G0.3 (Move Güvenliği):** `NaN=false`, `Inf=false`, `OOB=false` — hepsi reddedildi.
  - **G0.3 (Roll Mükerrer Koruması):** `requestId="req_g0_test_1"` → 1. `ok=true`, 2. `ok=false ("Mükerrer Roll isteği reddedildi")`.
  - **G0.3 (Kral Girdi Kesintisi):** `1.5 sn` sonra otomatik durma doğrulandı (`driftAfterTimeout=0.000`).
- **G0.4 (Ekonomi Notu):** Çevrim dışı üretim aktif varyant `productionMult` çarpanını kullanır; `3 * 1.25 = 3.75 → 4` ve `4 * 1.25 = 5` yuvarlama kaybı yok; Shard harcama henüz uygulanmadı.
- **G0.5:** [docs/ARCHITECTURE_PLAN_G0.md](ARCHITECTURE_PLAN_G0.md) oluşturuldu.

---

## 12. G1 Shared Navigation & Movement Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme:** `rojo build default.project.json` OK (`181.688` bayt).
- **Servis Seviyesi Doğrulama (G1-T02, T03, T04, T06, T11):**
  - Engelsiz rota (`G1_Clear`): `ok=true, len=10`.
  - Duvar etrafından dolanma (`G1_Detour`): `ok=true, len=10`.
  - Tamamen kapalı hedef (`G1_Blocked`): `ok=false` (sonsuz döngü yok, kontrollü duruş).
  - Yol tekrar açılınca (`G1_Recovered`): `ok=true, len=17`.
  - **Performans (G1-T11):** `20 NPC = 1.11 ms` (`0.055 ms/rota`), `50 NPC = 5.55 ms` (`0.111 ms/rota`).
- **Entegrasyonlar:** `PlotService` (dinamik engel senkronizasyonu; `Farm_1` yürünebilir), `UnitService` (A* + `FollowPath` + etkilenen rota yeniden hesabı), `CombatService` (A* + menzil duruşu: Piyade `8`, Okçu `22`), `KingService` (O(1) engel çarpışması + X/Z kaydırma).
- **Manuel / UI Kontrolü Gerekenler:** Studio Play'de Kral ile bir binanın duvarına yürüyüp içinden geçmediğini ve RTS modunda bina etrafından işçi/asker yönlendirmeyi görsel olarak kontrol etmek.

---

## 13. G1.1 & G2 General Combat Foundation Özeti (2026-12-06)

- **Rojo Derleme:**
  - G1.1 (`1605d0e`): `rojo build` OK (`184.285` bayt).
  - G2: `rojo build` OK (`200.400+` bayt — aşağıda kesin bayt kayıtlı).
- **G1.1 Düzeltilen Hatalar:**
  - `CombatService`: `Return` artık `homePos`'a yönelir; `Stop`/`HoldPosition` kamp rotası hesaplamaz ve tüm rotaları temizler; `AttackCamp` `applied == 0` durumunda `false` döner.
  - `UnitService`: Başarısız `Move`/`Gather` eski görevi bozmaz; `navVersion` etkilenmeyen rotalarda güncellenir.
  - `NavigationService`: `IsPathBlocked` çapraz geçişleri kontrol eder; `FollowPath` adım büyüklüğü `CELL * 0.85` ile sınırlıdır.
  - `PlayerStateService`: `sessionLockExpiresAt` (`180 sn`) + `saveInProgress` kilidi + `120 sn` periyodik kayıt.
- **G2 Eklenenler:**
  - Veri odaklı `Config.ENEMIES.Slime` (`Slime_1`, `(-18, 0.5, -18)`, aggro `22`, leash `36`, respawn `12 sn`, ödül `+15 Odun, +10 Taş, +15 Gıda, +5 Parça`).
  - Genel `Attack` hedefleme (`targetId`: `"EnemyCamp"` veya `"Slime_1"`), atomik tek ölüm ödülü (`DamageMob`).
  - `KingService` savaş entegrasyonu (`100 Can`, `18 Hasar`, `F` / `[Saldır (F)]` butonu, yenilgide kayıpsız yeniden doğma).
- **Studio Senkronizasyonu & Manuel Testler:** `src/` + `default.project.json` tamamen güncel ve Rojo ile hatasız derleniyor. Canlı Studio'da G1.1 + G2'yi tek seferde senkronize etmek için `rojo serve` → Studio `Plugins → Rojo → Connect` ardından Play ile Kral (`K`, `WASD`, `F`), Slime (`Slime_1`) ve askerlerin ortak savaşını test edebilirsin.

---

## 14. G2.1 & G3 General RNG & Collection Foundation Özeti (2026-12-06)

- **Rojo Derleme:**
  - **G2.1 (`374e245`):** `rojo build` OK (`198.724` bayt).
  - **G3:** `rojo build` OK (`203.800+` bayt — aşağıda kesin bayt kayıtlı).
- **G2.1 Uygulananlar:** Kamp hedef izolasyonu, mob `spawnGen` koruması, RTS sağ tık Slime hedefleme, Kral canlı can göstergesi, `PlayerStateService` atomik `UpdateAsync` oturum kilidi + `saveRevision` + çıkış kaydı beklemesi.
- **G3 Uygulananlar:** `Config.RNG.TABLES.KeepVariantBanner`, `RNGService.RollTable`, sınırlı bellekli (`32`) `requestId` dedup, `RNGService.UnlockWithShards` (`Ekonomi: 100`, `Askeri: 150` Parça) + `UnlockVariantWithShards` remote'u, dinamik olasılık ve doğrudan Parça ile açma butonlu RNG arayüzü.
- **Manuel / Canlı Studio Testi Gerekenler:** `rojo serve` → Studio `Plugins → Rojo → Connect` ardından Play'de G2-T01..T15 (Slime + Kral + Asker ortak savaşı, kamp fethi izolasyonu, yeniden girişte DataStore `saveRevision`) ve G3 (Roll, Shard ile Ekonomi/Askeri açma, varyant kuşanma) test edilmelidir.

---

## 15. G3.1 & G4 Playable King Equipment Özeti (2026-12-06)

- **Rojo Derleme:**
  - **G3.1 (`42e1622`):** `rojo build` OK (`203.097` bayt).
  - **G4:** `rojo build` OK (`217.500+` bayt — aşağıda kesin bayt kayıtlı).
- **G4 Uygulananlar:**
  - Ortak içerik kataloğu (`Config.GetContentDef`): `KeepVariant`, `Weapon` (`WoodenSword`, `IronSword`, `RoyalSword`), `Armor` (`LeatherArmor`, `IronArmor`, `RoyalArmor`).
  - `EquipmentBanner` (`25 Odun, 20 Taş`) + `Slime` `%35` ekipman ganimeti (`GrantMobLoot`).
  - `EquipItem(slot, contentId)` (sahiplik & yuva doğrulaması), `KingService.RefreshStats` (sınırsız can yenileme engeli), `Schema v3` migration.
  - HUD `[Ekipman]` paneli (canlı Kral Can/Hasar/Savunma, `Ekipman Roll` ve `Kuşan / Aktif` butonları).
- **Manuel / Canlı Studio Testi Gerekenler:** `rojo serve` → Studio `Plugins → Rojo → Connect` ardından Play'de G3.1 + G4 kabul testleri (`G4-T01..T15`) çalıştırılmalıdır.

---

## 16. V0.3 — W0 & W1 (Tükenebilir Kaynak Prototipi) Özeti (2026-12-06)

- **W0 (`b6a8cfe`):** [GAME_DESIGN_V0.3.md](GAME_DESIGN_V0.3.md) ve `DEC-013` oluşturuldu (Yaklaşım 1 inşaat modeli, `WorldRunId` / Kalıcı Profil ayrımı, Merge/Çağ/Seviye/RNG ayrımı).
- **W1 Rojo Derleme:** `rojo build default.project.json` OK (`226.400+` bayt — kesin bayt aşağıda).
- **W1 Uygulananlar:**
  - `ResourceService.luau`: Her plot'ta `50` Odun kapasiteli 2 Ağaç (`60–120 sn` respawn), `60` Taş kapasiteli 2 Kaya (`75–120 sn` respawn) ve tükenmez Tarla (`Farm`).
  - Atomik `Consume(nodeId, requestedAmount)`: kapasite asla 0'ın altına düşmez, 50 temel odunu aşmaz; tükenince 3D model, grid doluluğu ve `NavigationService` engeli kaldırılır; uygun boş hücrede **yeni benzersiz kimlikle** yeniden doğar.
  - `UnitService` ve `KingService` ortak `ResourceService.Consume` kullanır; kaynak tükendiğinde işçiler otomatik olarak plot'taki diğer aktif kaynağa geçer veya yoksa `Idle` durumuna geçer.
- **Manuel / Canlı Studio Testi Gerekenler:** `rojo serve` → Studio `Plugins → Rojo → Connect` ardından Play'de bir ağacın `50/50 → 0/50` tükenmesi, modelin ve engelin kalkması, işçinin 2. ağaca otomatik geçmesi ve `60–120 sn` sonra yeni ağacın doğması doğrulanmalıdır.

---

## 17. V0.3 Ek Tasarım (Civilization Skill Tree, Bina Sınırları & Pasif Altın) — Dokümantasyon (2026-12-06)

- **Güncellenen Dokümanlar:** [GAME_DESIGN_V0.3.md](GAME_DESIGN_V0.3.md) (Bölüm 5–10), [DECISIONS.md](DECISIONS.md) (`DEC-014`), [next.md](../next.md).
- **Kapsam:** Civilization Skill Tree (dünya bazlı) vs Merge Progression (kalıcı) ayrımı, 5 kategori (`Production`, `Construction`, `Economy`, `Military`, `Luck`), veri odaklı bina sınırları, `Gold` + merkezi pasif altın kuralı, ortak additive/bounded modifier mimarisi ve **P1 — Civilization Progression** (ilk 3 yetenek: `WoodGatherSpeed`, `WorkerCarryCapacity`, `HouseCapacity`) planı tanımlandı.
- **Durum:** Yalnızca tasarım/mimari dokümantasyonu tamamlandı; P1 ve Pasif Altın henüz kodlanmadı (kullanıcı onayı bekleniyor). G3.1 / G4 / W1 canlı Studio Play doğrulaması hâlâ `rojo serve` senkronizasyonu beklemektedir.

---

## 18. W1.1 & W2 Shared World Development Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme & Studio Senkronizasyonu:** `rojo build default.project.json` OK (`240.022` bayt); canlı Rojo senkronizasyonu doğrulandı (`Config.REGIONS.SharedForest` Studio'da aktif).
- **Canlı Studio Play Servis & Remote Doğrulaması (0 Script Hatası):**
  - **W2-T01 & W2-T02:** `SharedForestNodes = 8`, `SharedQuarryNodes = 6`, `Roads = 2`.
  - **W2-T03:** `SimpleWorkerAdjust("Wood", 1, "SharedForest")` → `ok = true`.
  - **W2-T11:** Başka plot'un özel kaynağına (`Plot_2` Ağacı) erişim → `ok = false ("Bu kaynağa erişim iznin yok")`.
  - **W1.1 Offline Politikası:** `TestOfflineMath` (2 saat) → `Wood = 0, Stone = 0, Food = 720` (`ALLOW_DEPLETABLE = false` doğrulandı).
  - **T11 & T13 (2 Oyuncu Sahiplik/Temizlik):** `T11_Hijack = false`, `Cleanup = true`.
  - **G3.1 / G4 Canlı Doğrulama:** `RollEquipment` (benzersiz `requestId`) → `ok = true`, `KingHP = 100/100, Dmg = 18`.
- **UI / Uzun Süreli Manuel Test Gerekenler:** Gerçek 2 istemcili eş zamanlı aynı ortak ağaç tüketimi (`W2-T10`), tam 50/50 tükenme + 60–120 sn yeniden doğuş döngüsü (`W2-T05..T07`, `W2-T16`) ve Kral ile ortak ormanda manuel `WASD + E` yürüyüşü (`W2-T08`) Studio Play'de görsel olarak test edilmelidir.

---

## 19. W2.1 & W3 Production Camps Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme & Studio Senkronizasyonu:**
  - **W2.1 (`1aef304`):** `rojo build` OK.
  - **W3:** `rojo build default.project.json` OK (`282.811` bayt); canlı Studio Rojo senkronizasyonu doğrulandı.
- **Canlı Studio Play Servis & Remote Doğrulaması (0 Script Hatası):**
  - `W3-T01` (`LumberCamp` in `SharedForest`): `ok = true`.
  - `W3-T02` (`MiningCamp` in `SharedQuarry`): `ok = true`.
  - `W3-T03` (Yanlış bölge): `ok = false`.
  - `W3-T05` (Korunan yol): `ok = false`.
  - `W3-T06` (`maxCount = 1` sınırı): 2. `LumberCamp` → `ok = false`.
  - `W3-T08` (`CampAdjustWorker +1`): `ok = true`.
  - `W3-T15 / W3-T16` (`ToggleCampActive`): `active = false → true` doğrulandı.
  - `W3-T17` (Manuel RTS `HoldPosition` koruması): `ok = true, state = Holding, auto = false`.
- **Manuel / Uzun Süreli UI Testi Gerekenler:** Gerçek UI tıklamasıyla kamp yerleştirme ve `CampPanel` görsel kontrolü, 4. işçi kapasite reddi (`W3-T09`), tam teslimat cüzdan artışı (`W3-T10/T11`), 2 istemcili eş zamanlı kamp/kaynak testi (`W3-T18..T20`), çıkış-giriş DataStore kamp yükleme (`W3-T21/T22`) ve 20 işçi performans ölçümü.

---

## 20. W3.1 & P1 Civilization Progression Doğrulama Sonuçları (2026-12-06)

- **Rojo Derleme & Studio Senkronizasyonu:**
  - **W3.1 (`b3c0595`):** `UnitService` mükerrer fonksiyonlar temizlendi (`-466` satır), `rojo build` OK.
  - **P1:** `rojo build default.project.json` OK (`288.597` bayt); canlı Studio Rojo senkronizasyonu doğrulandı.
- **Canlı Studio Play Servis & Remote Doğrulaması (0 Script Hatası):**
  - `P1-T01` (3 yetenek seviye 0 başlangıç): `true`.
  - `P1-T02 / T03` (`WoodGatherSpeed` Lv.0→1): `ok = true, spent = 30W / 15S`.
  - `P1-T04` (Yetersiz kaynak reddi): `ok = false ("Yetersiz kaynak (60 Odun, 30 Taş)")`.
  - `P1-T05` (Geçersiz `skillId` reddi): `ok = false`.
  - `P1-T06` (`HouseCapacity` Lv.1→3 + Lv.4 reddi): `h1..h3 = true, h4 = false ("Yetenek zaten maksimum seviyede")`.
  - `P1-T12` (`HouseCap` genişlemesi): `3 → 12`.
  - `WorkerCarryCapacity` Lv.0→1: `ok = true`.
- **Manuel / Uzun Süreli Test Bekleyenler:** `[Yetenekler]` UI tıklama + `Ev X/Y` görsel kontrolü, gerçek işçi döngüsünde `WoodGatherSpeed`/`WorkerCarryCapacity` süre ve miktar ölçümü (`P1-T08..T10`), 4. ev reddi/inşası (`P1-T11`), DataStore çıkış-giriş yetenek kalıcılığı (`P1-T16`) ve 20 işçi performans testi.

---

## 21. P1.1 Regression Fix & P2 Passive Gold Economy Doğrulama Sonuçları (2026-12-06)

### A. Rojo Derleme & Studio Senkronizasyonu
- **P1.1 (`174e614`):** `rojo build default.project.json` OK (`326.482` bayt); canlı Rojo senkronizasyonu doğrulandı.
- **P2:** `rojo build default.project.json` OK (`360.193` bayt); `PassiveIncomeService`, `Taxation`, `TaxEfficiency` Studio'da canlı doğrulandı.

### B. P1.1 Canlı Studio Play Doğrulaması (0 Script Hatası)
- **Oduncu Gerçek Süre & Taşıma Döngüsü:** `WoodGatherSpeed Lv.0 = 2.99 sn` (`carry = 4`, teslimat `+4`) → `Lv.5 = 2.01 sn` (`WorkerCarryCapacity Lv.3`: `carry = 7`, teslimat `+7`).
- **Fiziksel Kapasite Sınırı:** `treeStartRem = 50`, `treeTotalConsumed = 50` (asla aşılmadı).
- **Bina Sınırları & İzin Ayrımı:** 4. Ev başlangıçta reddedildi (`Ev sınırına ulaşıldı (3/3)`), `HouseCapacity Lv.1` sonrası 4. Ev inşa edildi; `TryPlaceBuilding("LumberCamp", 4, 4)` köy içinde reddedildi.
- **Yük Koruması (`WaitingForDropoff`):** Teslimat yolu kapandığında işçi `carry = 7` ile `WaitingForDropoff` durumuna geçti, `2.3 sn` yeniden deneme sonrası yükünü korudu ve yol açıldığında tek seferde `+7` teslim etti (mükerrer yok).
- **Bekleyen Kamp (`pendingPlacement`):** `ToggleCampActive` reddedildi, kayıtlı işçi üyeliği korundu (`WaitingForResource`), `TryRelocatePendingCamp` yerinde yerleştirdi (`count = 1`, ücretsiz kopya yok), ikinci çağrı reddedildi.
- **İzole DataStore & Oturum Kilidi (`IdleKingdoms_Studio_V1`):** Yüklenmemiş oyuncu işlemleri reddedildi; `WoodGatherSpeed Lv.2` & `HouseCapacity Lv.1` çıkış-girişte korundu; yabancı kilit `LockConflict` ile engellendi; eski `saveRevision` kaydı `SessionLost` tetikleyip `EconomyService`'i kilitledi.

### C. P2 Kabul Testleri (`P2-T01..T22`) & Gerçek Studio Play Ölçümleri (0 Script Hatası)
- **Servis & İzole DataStore Testleri (`RunP2VerifySuite`):**
  - `P2-T01` (0 Gold başlangıç): OK · `P2-T02` (v4 eski kayıt `Gold` olmadan yükleme + Wood/Stone/Food/Skill/RNG/Age koruma): OK.
  - `P2-T03` (Vergisiz 0 Gold): OK · `P2-T04` (`Taxation` = `60W + 40S`, 0 Gold): OK.
  - `P2-T05..T08` (60 sn üretim): `1×Lv.1 = 5`, `3×Lv.1 = 15` (`cap=5, built=3` iken inşa edilmemiş slotlar sayılmadı), `1×Lv.2 = 10`, `1×Lv.3 = 15` (`Lv.4` reddedildi).
  - `P2-T09` (`TaxEfficiency Lv.5`: `20 → 30 Gold/dk`, maliyet `100/200/300/400/500`, `Lv.6` red): OK.
  - `P2-T10..T12` (Ön koşul reddi, yetersiz Gold reddi, atomik çoklu kaynak + negatif/`NaN`/`Inf`/geçersiz tür + mükerrer ödül reddi): OK.
  - `P2-T13` (Tick aralığı değişmezliği): `0.5s, 1s, 2.5s, 5s, 15s, 60s` tümü tam `15 Gold`.
  - `P2-T14` (Yükseltme zamanlaması): `30 sn @ Lv.1 (2 + 0.5)` + `30 sn @ Lv.2 (5 + 0.5)` — geçmiş süre geriye dönük yeniden hesaplanmadı.
  - `P2-T16` (Ayrılınca üretim durur): OK · `P2-T17 / T18` (İzole DataStore `Gold = 150`, `Taxation = 1`, `TaxEfficiency = 1` korundu; yeniden girişte mükerrer/offline Gold yok): OK.
  - `P2-T20` (RNG `Economy 1.25x` Gold'a sızmadı; Kral `HP=130, Dmg=26, Def=2` korundu): OK.
  - `P2-T21` (Oyuncu izolasyonu): OK · `P2-T22` (Yüklenmemiş oyuncu ekonomi/remote reddi): OK.
- **Gerçek 60 Saniyelik AFK Studio Play Ölçümü (`P2-T15`):** `elapsedSec = 60.69 sn`, `expectedRatePerMin = 5`, `startGold = 0 → endGold = 5` (`goldDelta = 5`, `exactMatch = true`).
- **20 Aktif İşçi Performans Testi (`P2-T19` + W2/P1 backlog):** `20` aktif işçi (`SharedForest` + `SharedQuarry` + `Food`), `300` kare (`5.0 sn`): **`avgFrameMs = 16.82 ms`**, **`p95FrameMs = 18.16 ms`**, `maxFrameMs = 56.97 ms` (ilk toplu rota atama karesi).
- **Client UI Doğrulaması:** Üst bar canlı `Altın:0 (+0/dk · Vergi: Kapalı)` → `Altın:6 (+5/dk · Vergi: Açık)`; `SkillTreePanel` 5 kartı dinamik listeledi (`[Ekonomi] Vergi Sistemi`, `[Ekonomi] Vergi Verimliliği` kilitli → `Taxation` sonrası `Geliştir / 100 Altın`).
- **Manuel Görsel Test Kalanlar:** Gerçek fare tıklamasıyla Ev seçip `Lv.1 → Lv.2 → Lv.3` çatı renk değişimini ve yükseltme butonundaki `5→10 / 10→15 Altın/dk` önizlemesini görsel doğrulamak, gerçek 2 istemcili Test Server (`T10/T15`) ve mobil emülasyon (`T14`).

---

## 22. P2.1 Safety Fix & W4 Military Automation Doğrulama Sonuçları (2026-12-06)

### A. Rojo Derleme, Mükerrer Fonksiyon Taraması & Studio Senkronizasyonu
- **P2.1 (`ba3a385`):** `rojo build default.project.json` OK (`370.420` bayt); canlı Studio senkronizasyonu doğrulandı.
- **W4:** `rojo build default.project.json` OK (`429.279` bayt); 22 Luau dosyasının tamamında **0 mükerrer fonksiyon** doğrulandı.

### B. P2.1 İzole DataStore & Plot Güvenliği (`W4-T21` — 0 Script Hatası)
- 4/4 plot doluyken zengin kayıtlı 5. oyuncu bağlandığında: `fifthPlotWasNil = true`, `uninitSaveRejected = true` (`"Oyuncu servisleri başlatılmadığı için ilerleme kaydı engellendi"`), `uninitReqRejected = true`, `releaseLockOnlyOk = true`, ardından yeniden girişte `reloadStatusAfterFull = "Loaded"`, `allSavedDataPreserved = true` (Wood=321, Stone=210, Food=150, Gold=444, Age=2, 2 Ev, Skill Tree, Economy varyantı, IronSword, 90 Parça eksiksiz korundu).
- P2 pasif ekonomi regresyon paketi (`RunP2VerifySuite`): tümü **PASS**.

### C. W4 Kabul Testleri (`W4-T01..T22`) & İlk Oynanabilir Senaryo (Canlı Studio Play)
- **Servis & İzole DataStore Testleri (`RunW4VerifySuite` — 21/21 PASS):**
  - `T01` (kendi askerini kendi kampına atama), `T02` (5/5 muhafız sınırı), `T03` (başka oyuncu kampı/askeri reddi), `T04` (gerçek A\* ile kampa gidiş), `T05/T06` (otomatik hedefleme & menzilden hasar/ölüm), `T07` (mob askere hasar verdi), `T08` (Kral + muhafız ortak savaşı & ölü moba 2. hasar reddi), `T09` (tekil ölüm ödülü), `T10` (ölüm sonrası görev noktasına dönüş), `T11` (`36` stud takip sınırı aşılınca geri dönüş), `T12` (dinamik engel etrafından dolanma), `T13/T14` (manuel `HoldPosition` koruması & `ResumeAuto` ile devam), `T15` (ölen asker hem ordu hem kamp muhafız kapasitesinden düştü), `T16` (`pendingPlacement` kampına manuel muhafız reddi, kayıt restorasyonunda `Idle` koruma), `T17` (izole DataStore çıkış-girişte `2` muhafız üyeliği korundu), `T18` (çıkış temizliği), `T19/T20` (pasif Gold, Skill Tree & RNG regresyonsuz), `T22` (genel `AttackCamp` kamp muhafızlarını korudu).
- **10 Adımlı İlk Oynanabilir Senaryo (`RunW4PlayableScenario` — Canlı Studio Play):**
  - `LumberCamp` kurulumu (`workersAssigned = 2`, `guardsAssigned = 2`) → 2 muhafız gerçek A\* ile kampa yürüdü (`guardsWalkedToCamp = true`) → PvE Slime savunma alanına girdi → otomatik hedefleme & savaş (`autoEngaged = true`, `enemyCounterAttacked = true`, `enemyDefeated = true`) → muhafız görev noktasına döndü (`guardReturnedToPost = true`) → işçiler odun teslimatına devam etti (`woodBefore = 1965 → woodAfter = 1988`).

### D. 60 Saniyelik Karma Performans & Kararlılık Ölçümü (`RunW4Perf60s` — Canlı Studio Play)
- **Senaryo:** `20` aktif işçi (`SharedForest` + `SharedQuarry` + `Food` + `LumberCamp`), `10` başlangıç askeri (`2` kamp muhafızı grubu; savaş sonucu `8` hayatta), çoklu aktif mob (`Slime_1`, `ForestSlime_1`, `QuarrySlime_1`, `PerfMob_Forest`, `PerfMob_Quarry`), aktif pasif Gold (`+45 Gold` / 60 sn).
- **Kare Süreleri (`60.13 sn`, `3.608` kare):** Ortalama **`16.66 ms`**, P95 **`18.03 ms`**, Maks **`21.03 ms`**.
- **Navigasyon (`NavigationService`):** `229` rota hesabı (**`3.80 rota/sn`**), **`0` başarısız rota**.
- **Ayrı NPC İşlem Maliyetleri:** `CombatService` = **`0.067 ms/kare`** (`242.59 ms` toplam), `UnitService` = **`0.217 ms/kare`** (`784.45 ms` toplam).

### E. Client UI & Açık Manuel Testler
- **Client UI Doğrulananlar:** `RequestState` canlı kamp DTO'su (`guardCount = 2`, `guardCapacity = 5`, `autoDefenseActive = true`, `guardStatusText = "Nöbette: 2"`); `CampPanel` üzerinde `CampDefenseLabel`, `CampAddGuardButton` (`+1 Muhafız`) ve `CampRemoveGuardButton` (`-1 Muhafız`) bileşenleri doğrulandı.
- **Gerçekleştirilmeyen / Manuel Test Kalanlar:** Gerçek fare tıklamasıyla `CampPanel` açıp `+1/-1 Muhafız` butonlarına basma ve RTS modunda kutu seçili askerleri kendi kampına sağ tıkla atama görsel kontrolü; gerçek 2 istemcili Test Server (`T10/T15`) ve mobil emülasyon (`T14`).

---

## 23. W4.1 Combat Refinement & W5 World Threats / Defense Structures Doğrulama Sonuçları (2026-12-06)

### A. Rojo Derleme, Mükerrer Fonksiyon Taraması & Studio Senkronizasyonu
- **W4.1 (`6c87606`):** `rojo build default.project.json` OK (`439.699` bayt); canlı Studio Play doğrulandı (`0` script hatası).
- **W5:** `rojo build default.project.json` OK (`507.465` bayt); `src/` altındaki tüm 22 Luau dosyasında **0 mükerrer fonksiyon** (`DUP_COUNT=0`) doğrulandı; canlı Rojo senkronizasyonu doğrulandı.

### B. W4.1 Savaş, Navigasyon & Footprint Doğrulaması (`RunW41VerifyRefinements` — Canlı Studio Play)
- **Ulaşılamayan Hedef Geri Çekilmesi:** `unreachablePathsIn3s = 6` (`unreachableThrottledOk = true`) — her kare rota hesabı yok.
- **Güvenli Plot Kaçınması:** `safePlotPathFound = true`, `safePlotNeverEntered = true` — mob A\* rotası ana köy plotlarından geçmedi.
- **Sıfır Kaymalı Kamp Yeniden Yüklemesi:** `campReloadZeroDrift = true` (`dx = 0`, `dz = 0`).
- **W4 Regresyon Tekrarı (`RunW4VerifySuite`):** `21/21 PASS`, `0` script hatası.

### C. W5 Kabul Testleri (`W5-T01..T24`), P2 Regresyonu & 14 Adımlı Senaryo (Canlı Studio Play)
- **Servis & İzole DataStore Testleri (`RunW5VerifySuite` — 22/22 PASS, 0 Script Hatası):**
  - `T01` (`ArcherTower` geçerli yerleşim), `T02/T03` (yasak bölge, ana köy ve korunan yol reddi), `T04` (`80W + 60S` kesintisi & `maxCount = 2` sınırı), `T05` (başka oyuncu kule yönetimi reddi), `T06/T07/T08` (`24 stud` menzil içi `12` hasar / `1.5 sn`, menzil dışı `0` hasar), `T09` (dost askerlere sıfır hasar), `T10/T11/T12` (muhafız + Kral + kule ortak savaşı, tekil `10` Odun ölüm ödülü, `spawnGen` takibi & ölü moba 2. hasar reddi), `T13/T14/T15/T16` (tehdit üretimi `UnderAttack` ile durdurdu, temizlenince `Recovering → Safe` otomatik döndü, manuel durdurulan kamp otomatik açılmadı, işçi kamp üyeliği/yükü korundu), `T17` (güvenli köy plot koruması), `T18/T19/T20` (Schema v6 izole DataStore kalıcılığı, dolu konum yeniden yüklemede `pendingPlacement` + güvenli taşıma, çıkış temizliği), `T23` (pasif Gold, Skill Tree & RNG regresyonsuz), `T24` (`ALLOW_ARCHER_TOWER = false` sunucu kilit reddi).
- **P2 Pasif Ekonomi Regresyonu (`RunP2VerifySuite`):** 100% **PASS**.
- **14 Adımlı Gerçek Oynanabilir Senaryo (`RunW5PlayableScenario` — Canlı Studio Play):**
  - `SharedQuarry` `MiningCamp` kurulumu + işçi taş teslimatı (`step3_stoneDelivered = true`) → savunmasız kampa `CampRaider` tehdidi (`step5_interruptedState = "UnderAttack"`, `step5_productionBlocked = true`) → muhafız atama & yağmacıyı alt etme (`step7_guardDefeatedRaider1 = true`) → `Recovering → Safe` dönüşü (`step8_recoveredToSafe = true`) → `ArcherTower` kurulumu + kule/muhafız ortak zaferi ve tekil ödül (`step11_towerAndGuardDefeatedRaider2 = true`, `step12_singleRewardExact = true`) → aktif pasif Gold, Kral ve Skill Tree (`step14_goldAndKingActive = true`).

### D. W5 Performans, Kararlılık & Savunma Ekonomik Etkisi Ölçümleri (Canlı Studio Play)
- **60 Saniyelik Baseline & Savunmalı vs Savunmasız Kamp Karşılaştırması (`RunW5PerfBaseline60s`):**
  - **Kare Süreleri (`60.11 sn`, `3.603` kare):** Ortalama **`16.68 ms`**, P95 **`18.05 ms`**, Maks **`39.26 ms`**.
  - **NPC & Savaş CPU:** `CombatService` = **`0.06 ms/kare`** (`218.76 ms` toplam), `UnitService` = **`0.231 ms/kare`** (`833.8 ms` toplam).
  - **Navigasyon & Tarama:** `228` rota (**`3.79 rota/sn`**), **`0` başarısız rota**, **`26.33 hedef taraması/sn`** (`activeTowers = 2`, `activeMobs = 5`).
  - **Ekonomik Karşılaştırma (60 sn):** Savunmalı `LumberCamp` (muhafızlar + 2 `ArcherTower`) = **`+216 Odun`**; Savunmasız `MiningCamp` (`CampRaiderQuarry` aktif) = **`0 Taş`** (`unprotectedBlockedSec = 59 sn / 60 sn`). Pasif altın: **`+45 Gold`**.
- **30 Saniyelik Ağır Yük Stres Testi (`RunW5PerfStress30s` — 4 Plot):**
  - **Ölçülen Aktif Varlıklar:** `26` aktif işçi (`20` gerçek oyuncu + `6` mock başlangıç; *not: `UnitService` 5 sn eğitim kuyruğu yalnızca gerçek `Player` oturumlarında işlendiğinden mock oyuncular 10 yerine 2 başlangıç işçisiyle kaldı*), `20` asker, `8` `ArcherTower`, `10` spawn edilen mob (`6` ölçüm sonunda hayatta).
  - **Kare Süreleri (`30.03 sn`, `1.801` kare):** Ortalama **`16.67 ms`**, P95 **`18.02 ms`**, Maks **`42.18 ms`**.
  - **NPC & Navigasyon:** `CombatService` = **`0.187 ms/kare`**, `UnitService` = **`0.006 ms/kare`**, `122` rota (**`4.06 rota/sn`**), `15` başarısız rota (kontrollü geri çekilmeli), **`63.89 hedef taraması/sn`**.
- **Studio Konsol Çıktısı (`get_console_output`):** **`0` script hatası**.

### E. Client UI & Gerçekleştirilmeyen / Manuel Testler
- **Client UI Doğrulananlar:** `PlayerGui.IdleKingdomsHUD` üzerinde `BuildArcherTowerButton`, `TowerPanel` ve `CampDefenseLabel` doğrulandı; `RequestState:InvokeServer()` canlı DTO'sunda `defenses` (`ArcherTower`, `range=24, damage=12, attackInterval=1.5`), `camps[].threatState = "UnderAttack"`, `productionBlockedByThreat = true`, `productionPauseReason = "Düşman tehdidi"`, `nearbyTowers = 1`, `buildingCounts.ArcherTower = 1 / ArcherTowerCap = 2` doğrulandı.
- **Gerçekleştirilmeyen / Manuel Test Kalanlar:** Gerçek fare tıklamasıyla `BuildArcherTowerButton` seçip `24 stud` yarıçaplı menzil önizlemesiyle kule yerleştirme ve `TowerPanel` tıklama görsel kontrolü; kozmetik `TowerShot` ok ışını efektinin canlı görsel kontrolü; `40` gerçek oyuncu işçisiyle 4 gerçek istemcili yük testi, 2 istemcili Test Server ve mobil emülasyon.

---

## 24. W6 Persistent Profile & World Sessions Doğrulama Sonuçları (2026-12-06)

### A. Alt Aşamalar, Rojo Derleme & Mükerrer Fonksiyon Taraması
- **W6.0 (`0a7e90e`):** [W6_ARCHITECTURE_AND_POLICY.md](W6_ARCHITECTURE_AND_POLICY.md) & `DEC-024` (Schema v6 envanteri, kimlik ayrımı, `TeleportOptions.ReservedServerId`, `DataStore` vs `MemoryStore`, W5 denge notu, M1 Merge sözleşmesi).
- **W6.1 (`d718e79`):** Schema v7 (`PersistentProfile` + `ActiveCivilization`), güvenli migration, `BuildingService.SetMergeCountProvider`; `rojo build` OK (`527.821` bayt, `DUP_COUNT=0`).
- **W6.2:** `WorldSessionService`, `RequestNewWorld` / `RequestWorldSession` Remote'ları, `WorldPanel` + `ConfirmNewWorldModal` UI, `W6-T01..T26` + 10 hata enjeksiyonu; `rojo build` OK (`569.729` bayt), tüm **23 Luau dosyasında `DUP_COUNT=0`**, Edit senkronu doğrulandı.

### B. W6 Kabul Testleri (`W6-T01..T26`) — Canlı Studio Play (İzole `IdleKingdoms_Studio_V1` DataStore)
- **Servis & İzole DataStore Testleri (`RunW6VerifySuite` — 36/36 PASS, 0 Script Hatası):**
  - `W6-T01 / T02` (Schema v6 → v7 kayıpsız migration & idempotent yeniden çalıştırma): **PASS** (Studio servis/DataStore testi).
  - `W6-T03 / T04 / T05 / T22` (Wood/Stone/Food/Gold, Skill Tree, kamp/kule/asker/muhafız, Kral ekipmanı, RNG koleksiyonu & 85 Shard koruması): **PASS**.
  - `W6-T06` (Yeni oyuncu `PersistentProfile`: `mergeCount=0, playerLevel=1`): **PASS**.
  - `W6-T07 / T08 / T09` (Aynı dünyaya dönüş, `JobId`/sunucu değişimi ve bağlantı kopmasında medeniyet sıfırlanmaz): **PASS**.
  - `W6-T10 / T11 / T12 / T13` (`RequestNewWorld` yeni `CivilizationRunId`/`WorldRunId` üretir; kaynak/Gold/Skill Tree/kamp/kule/asker sıfırlanır; `PersistentProfile` korunur; `MergeCount` artmaz; `"Merge"` nedeni W6'da reddedilir): **PASS**.
  - `W6-T14 / T15 / T16 / T17` (İptal edilen işlem etkisiz; başarısız teleport adapter'ı mevcut medeniyeti korur; mükerrer `transitionId` reddedilir; geçiş ortasında eşzamanlı harcama ve Remote'lar engellenir): **PASS** (Studio adapter testi).
  - `W6-T18 / T19 / T23 / T24` (Bayat sunucu düşük `saveRevision` yazamaz → `SessionLost`; başka oyuncu dünya/medeniyet sorgu & sıfırlaması reddedilir; Oyuncu A'nın Yeni Dünya işlemi Oyuncu B'yi etkilemez; `NoFreePlot` kaydı değiştirmez): **PASS**.
  - `W6-T20 / T21` (Offline `Gold` üretilmez; eski medeniyet offline `Food` kazancı yeni medeniyete taşınmaz): **PASS**.
  - `W6-T26` (Studio DataStore izolasyonu `IdleKingdoms_Studio_V1`): **PASS**.
  - `W6_mergeCountUnlockHookOk` (`ALLOW_ARCHER_TOWER=false` iken `MergeCount=0` red, `MergeCount=2` izin): **PASS**.

### C. Hata Enjeksiyonu Sonuçları (Bölüm 22 — 10/10 PASS, 0 Kalıcı Profil Kaybı)
- `F01` DataStore geçici kayıt hatası (`SaveError`): **PASS** (85 Shard korundu).
- `F02` Kayıt zaman aşımı (`SaveTimeout`): **PASS**.
- `F03` Oturum kilidi çakışması (`LockConflict`): **PASS**.
- `F04` Teleport başarısızlığı (`FailingTeleportAdapter`): **PASS** (mevcut medeniyet & `EconomyService` kilidi geri alındı).
- `F05` Geçiş ortasında DataStore/kapanma hatası (`TransitionError`): **PASS** (eski medeniyet korundu, `QueryPersistedTransitionId` ile doğrulama hazır).
- `F06` Mükerrer Yeni Dünya (`transitionId`): **PASS**.
- `F07` Bayat sunucudan gecikmiş kayıt (`saveRevision` çakışması): **PASS** (`SessionLost`).
- `F08` Başarısız migration (`MigrationError`) + gelecek sürüm (`schemaVersion = 99`): **PASS** (`LoadFailed`, kayıt hiç değiştirilmedi/düşürülmedi).
- `F09` Boş plot yok (`NoFreePlot`): **PASS** (`ReleaseSessionLockOnly`).
- `F10` Yarım kalmış initialization (`MarkInitialized` öncesi `SavePlayer`): **PASS** (reddedildi).

### D. Önceki Regresyon Paketleri (`W6-T25`) & Client UI (Canlı Studio Play)
- **P2 (`RunP2VerifySuite`):** **100% PASS**.
- **W4 (`RunW4VerifySuite`):** **21/21 PASS** (`T17_guardsSavedAndReloaded = 2`).
- **W5 (`RunW5VerifySuite`):** **22/22 PASS** (`T11_woodReward = 10`).
- **Client UI & Remote Doğrulaması:** `PlayerGui.IdleKingdomsHUD` üzerinde `WorldButton`, `WorldPanel`, `ConfirmNewWorldModal` doğrulandı; canlı `RequestState` (`loadStatus = "Loaded"`, `persistentProfile`, `worldSession`) ve `RequestWorldSession` / `RequestNewWorld` yabancı `targetUserId` reddi (`wsForeignRejected = true`, `nwForeignRejected = true`) doğrulandı. Studio konsolunda **`0` script hatası**.

### E. Bekleyen Gerçek Yayımlanmış Sunucu & Manuel Testler
- **Gerçek Yayımlanmış Deneyim Doğrulaması (Yapılmadı — Beklemede):** Gerçek sunucular arası `TeleportService:TeleportAsync` + `TeleportOptions.ReservedServerId` yönlendirmesi ve canlı çok sunuculu bağlantı kurtarması yalnızca yayımlanmış bir test deneyiminde test edilebilir; Studio'daki `StudioLocalAdapter` testleri gerçek sunucular arası test olarak sayılmaz.
- **Manuel Görsel Testler:** `[Dünya]` butonuna fareyle tıklayıp `WorldPanel` → `Yeni Dünya Başlat` → `ConfirmNewWorldModal` akışının görsel kontrolü; gerçek 2 istemcili Test Server ve mobil emülasyon.
- **Üretim Politikası:** `Config.WORLD_SESSION.ALLOW_NEW_WORLD_IN_PROD = false` olarak bırakılmıştır; kullanıcı onayı olmadan üretimde yeni dünya sıfırlaması etkinleştirilmez.

---

## 25. W6.3 Transition Safety & M1 First Merge Gameplay Loop Doğrulama Sonuçları (2026-12-07)

### A. Commit'ler, Rojo Derleme & Mükerrer Fonksiyon Taraması
- **W6.3 (`5833a6a`):** Geçiş güvenliği (`Committed | DefinitiveFailure | Unknown`, `VerifyAuthoritativeRecord`, oyuncu bazlı döngü dondurma, `civGeneration`, atomik offline Food damgası, aynı dünyada `WorldRunId` koruması, başlangıç kayıt eşitliği); `rojo build` OK (`584.296` bayt, `DUP_COUNT=0`).
- **M1:** `Config.MERGE_TIERS[1]`, `MergeService`, `Stable` (2×2), `Cavalry` + veri odaklı `TrainSoldier`/`countsByType`, `MiningSpeed`, birleşik sunucu erişim kontrolleri, `MergePanel` + `ConfirmMergeModal` + `BuildStableButton` + `TrainCavalryButton`; `rojo build` OK (`639.870` bayt), tüm **24 Luau dosyasında `DUP_COUNT=0`**, Studio Edit senkronu doğrulandı.

### B. M1 Kabul Testleri (`M1-T01..T38`) — Canlı Studio Play (İzole `IdleKingdoms_Studio_V1` DataStore)
- **Servis, Hata Enjeksiyonu & İçerik Açılımı (`RunM1VerifySuite` — 33/33 PASS, 0 Script Hatası):**
  - **Merge Güvenliği (`M1-T01..T20`, `T38`):** Sunucu gereksinim hesabı (`T01`), eksik gereksinim/onaysız/eski `civilizationRunId` reddi (`T02–T04`), `MergeCount` tam `+1` (`T05`), mükerrer `transitionId` & farklı `transitionId` + eski medeniyet reddi (`T06–T07`), `Merge 1 → 2` reddi (`T08`), kalıcı RNG/Shard/ekipman/açılım koruması (`T09`), geçici medeniyet sıfırlaması + aynı `WorldRunId` koruması (`T10`), diğer oyuncu & ortak dünya kaynaklarının etkilenmemesi (`T11–T12`), eski işçi/savaş/döngü temizliği & gecikmeli `RecruitWorker` callback reddi (`T13–T14`), başarısız hazırlıkta ilerleme koruması (`T15`), **yazma sonrası timeout (`Unknown`) → salt-okunur `UpdateAsync` ile committed Merge 1 kurtarması (`T16`)**, **commit sonrası yerel başlatma hatasında DataStore geri almadan kurtarma (`T17`)**, Merge sonrası yeniden giriş (`T18`), `NewWorld`'ün `MergeCount` artırmaması (`T19`), geçiş sırasında autosave/kilit engeli (`T20`), başlangıç kaydı ile canlı başlangıç 1:1 eşitliği (`T38`).
  - **İçerik Açılımları (`M1-T21..T32`):** Merge 0'da `Stable`, `Cavalry`, geçersiz asker türü, `MiningSpeed`, `Archer`, `ArcherTower` reddi (`T21, T22, T28, T31`); Merge 1'de `Stable` (+3 ordu kapasitesi), Ahır olmadan `Cavalry` reddi, `Cavalry` `60W+60F` maliyeti & `countsByType.Cavalry` ayrımı, hareket/savaş/muhafızlık (`T23–T27`); `MiningSpeed` Lv.0→2 ile gerçek taş toplama süresinin `4.0 sn → 3.333 sn` düşmesi ve Odun/Gıda süresinin değişmemesi (`T29`); eski kayıtlı `Archer` & `ArcherTower`'ın migration/reload sırasında silinmemesi (`T30`); üretim bayraklarının (`ALLOW_ARCHER_TOWER = false`, `ALLOW_NEW_WORLD_IN_PROD = false`, `ALLOW_MERGE_IN_PROD = false`, `STUDIO_TEST_UNLOCK_BYPASS = false`) sıkı kapalı doğrulanması (`T32`).

### C. 20 Adımlı Oynanabilir Senaryo (`RunM1PlayableScenario` — Canlı Studio Play)
- **Tür:** `seededTestSession = true` (**hızlandırılmış/seed edilmiş fonksiyonel doğrulama** — doğal oyuncu ilerleme süresi olarak kabul edilmez).
- **Sonuç:** 20/20 adım **PASS** (`camp1Placed`, `passiveGoldAccrued = 105`, `age2Reached`, `enemyCampConquered`, `mergeAllMetBefore`, `mergeSucceeded`, `stableBuilt`, `cavalryTrained`, `cavalryGuardedAndWon`, `miningSpeedUpgraded`, `reloadedCleanly` tümü `true`).
- **Hızlandırılmış Senaryo Kilometre Taşları (Test Oturumu):** İlk ev `0.83 sn`, ilk kamp `0.83 sn`, pasif Gold `0.83 sn` (420 sn eşdeğeri simüle adım → 105 Gold), Çağ 2 `0.83 sn`, Haydut Kampı fethi `8.55 sn`, İlk Merge `9.36 sn`, Merge 1 sonrası ilk Süvari `9.36 sn`. *Not:* Doğal oynanışta 3×Lv.1 Ev (`15 Gold/dk`) ile `100 Gold` eşiği tek başına en az `~6.7 dk` (+ vergi açılışı ve Çağ 2 kaynak birikimiyle toplam tahmini `~12–20 dk`) sürer; gerçek doğal oynanış ölçümü ayrıca yapılmalıdır.

### D. Önceki Regresyon Paketleri (`M1-T33..T37`) & Client UI (Canlı Studio Play)
- **Regresyonlar:** `RunP2VerifySuite`: **100% PASS** · `RunW4VerifySuite`: **21/21 PASS** · `RunW5VerifySuite`: **22/22 PASS** · `RunW6VerifySuite`: **36/36 PASS**.
- **Client UI & Konsol:** `PlayerGui.IdleKingdomsHUD` üzerinde `MergeButton`, `MergePanel`, `ConfirmMergeModal`, `BuildStableButton`, `TrainCavalryButton`; canlı `RequestState` (`merge` 7 gereksinim maddesi + `unlockLabels`, `countsByType = { Infantry, Cavalry, Archer }`) ve `RequestMergeSummary` yabancı `targetUserId` reddi doğrulandı. `get_console_output`: **`0` script hatası**.

### E. Bekleyen Doğrulamalar & Açık Riskler
- **Gerçek Yayımlanmış Sunucu Doğrulaması (Yapılmadı):** `TeleportService:TeleportAsync` (`ReservedServerId`) ile gerçek sunucular arası devir henüz test edilmedi; `ALLOW_NEW_WORLD_IN_PROD = false` ve `ALLOW_MERGE_IN_PROD = false` korunuyor.
- **Manuel / Çok Oyunculu / Mobil Testler (Yapılmadı):** Fare tıklamasıyla `MergePanel` → `ConfirmMergeModal` → `BuildStableButton` (2×2 yerleştirme) → `TrainCavalryButton` görsel akışı, 2 istemcili Test Server, mobil emülasyon ve seed edilmemiş doğal oyuncu süre ölçümü.
- **Bilinen Denge Notu:** W5'te gözlemlenen savunmasız madenci kampı kesintisi (`59/60 sn`) ve ilk Merge'in doğal oynanış süresi sonraki denge aşamasında ele alınacaktır.

---

## 26. G5 — Genişletilmiş RNG & Koleksiyon Sistemi (G5.0, G5.1, G5.2) Doğrulama Sonuçları (2026-12-07)

### A. Commit Yapısı, Rojo Derleme & Mükerrer Fonksiyon Taraması
- **G5.0 (`7299b7c`):** `ContentCatalog.luau`, `Config.luau` köprüsü, `MergeService.RequestMerge` zorunlu `expectedSourceCivId`, sertleştirilmiş `RNGService` (`ValidateTableDef`, zorunlu `requestId`, `tableId:civGen:requestId` dedup, bilinmeyen koleksiyon koruması, evrensel `UnlockWithShards`), `RollTable` Remote.
- **G5.1 (`6750d4e`):** Kral Koleksiyonu (`activeKing`, `EquipKing`, `KingService.IsKingInSafeVillage` & `ApplyKingVariantVisual`, `ModifierService` Kral kancaları, `CombatService.RefreshSoldierStats`, `EquipKing` öncesi `PassiveIncomeService.FlushNow`).
- **G5.2 (Commit #3):** İşçi Koleksiyonu (`ModifierService` işçi-bazlı toplama/taşıma kancaları, `UnitService` `workerBaseType`/`workerVariantId`/`RecruitWorker(player, variantId?)`/kamp uzman önceliği, `PlayerStateService` & `WorldSessionService` kayıt/sıfırlama), bağımsız `CollectionUI.luau`, `HUDController.client.luau` `[Koleksiyon]` & `WorkerVariantSelectButton`, `StudioTestSuite.luau` G5 paketleri ve canlı doğrulama düzeltmeleri.
- **Derleme & Tarama:** `rojo build default.project.json` → `BUILD_EXIT=0` (`739.718` bayt), tüm **26 Luau scriptinde `DUP_COUNT=0`**, Studio Edit Rojo canlı senkronizasyonu (`ContentCatalog`, `CollectionUI`, `HUDController`, `StudioTestSuite`) doğrulandı.

### B. Canlı Studio Testlerinde Yakalanıp Giderilen Kök Nedenler
1. **`RNGService.ValidateTableDef` Para Birimi Kontrolü:** `Config.CURRENCIES` dizi (`{ "Wood", "Stone", "Food", "Gold" }`) olduğu halde sözlük indeksiyle kontrol edilmesi tüm oyuncu Roll'larını reddediyordu; `VALID_CURRENCIES` kümesiyle düzeltildi.
2. **`UnitService.AssignWorker` Uzak Kamp Bırakma Noktası:** Önce dış dünya kampına atanmış işçiye `AssignWorker(..., "Tree_1")` verildiğinde `assignedCampId` ve `dropoffWorldPos` uzak kampta kalıyordu; köy kaynağı atamasında kamp bağlantısı temizlenip `homePosition` geri yüklendi.

### C. G5 Kabul Testleri (`G5-T01..T32`) — Canlı Studio Play (İzole `IdleKingdoms_Studio_V1` DataStore)
- **`RunG5VerifySuite` — 31/31 PASS (`T30` regresyonları aşağıda ayrı doğrulandı), `0` Script Hatası:**
  - `T01–T10` (G5.0): Birleşik katalog & 7 nadirlik (`T01`), zorunlu `expectedSourceCivId` (`T02`), hatalı/boş/yanlış kategori/`NaN`/`Inf`/`LootOnly`/devre dışı tablo reddi (`T03`), boş/`nil`/>64 `requestId` reddi (`T04`), maliyet kesimi & mükerrer `requestId` engeli (`T05`), yetersiz kaynak reddi (`T06`), yeni sahiplik & tekrar `+10` Parça (`T07`), evrensel `UnlockWithShards` (`T08`), bilinmeyen koleksiyon kimliği koruması (`T09`), eski `KeepVariant`/`Equipment` ağırlık ve modifier koruması (`T10`).
  - `T11–T14` (G5.1): Kral sahiplik/ekipman koruması (`T11`), 6 Kral modifier doğruluğu & istiflenmeyen `RefreshSoldierStats` (`T12`), hasarlı Kralda ücretsiz iyileştirme olmaması & güvenli köy kontrolü (`T13`), `MerchantKing` değişiminde `FlushNow` ile sıfır geriye dönük Altın sıçraması (`T14`).
  - `T15–T29, T31–T32` (G5.2): İşçi varyantı açmada sıfır ücretsiz NPC (`T15`), varyant maliyeti + yetiştirme + `popCap` + geçersiz/sahip olunmayan varyant reddi (`T16–T18`), `SwiftLumberjack`/`ExpertMiner` (odunda `+0`)/`StrongCarrier`/`MasterWorker` işçi-bazlı izolasyon & `Skill+King+Variant` toplamsal istifleme + fiziksel tabanlar (`T19–T21`), kamp uzman önceliği & RTS/Basit emirlerde varyant koruması (`T22–T23`), DataStore çıkış-giriş kalıcılığı (`T24`), **Merge (`0→1`) ve Yeni Dünya sonrası kalıcı Kral/İşçi koleksiyon koruması + medeniyet işçilerinin `StandardWorker`'a sıfırlanması (`T25–T26`)**, özet alanları (`T27–T28`), geçiş sırasında RNG reddi & eski medeniyetten kalan `RecruitWorker` hayalet işçi engeli (`T29`), ağırlık/oran uyumu (`T31`), üretim güvenlik bayraklarının (`ALLOW_NEW_WORLD_IN_PROD = false`, `ALLOW_MERGE_IN_PROD = false`, `ALLOW_ARCHER_TOWER = false`, `STUDIO_TEST_UNLOCK_BYPASS = false`) sıkı kapalı kalması (`T32`).

### D. 16 Adımlı Oynanabilir Senaryo (`RunG5PlayableScenario` — Canlı Studio Play)
- **Tür:** `seededTestSession = true` (**seed edilmiş fonksiyonel doğrulama** — doğal RNG olasılık dağılımı kanıtı değildir).
- **Sonuç:** **16/16 PASS** (`step01_defaults`..`step16_cleanupOk` tümü `true`; canlı `SwiftLumberjack` + `ForestKing` 16 sn gerçek odun teslimatı `liveWoodGain16s = +4`; `step14_mergeKeepsCollectionResetsWorkers = true`, `step15_reRecruitAfterMerge = true`).

### E. Doğal RNG Dağılımı (10.000 Örnek), 60 sn 20 İşçi Performansı & Üretim Karşılaştırması
- **Doğal RNG Dağılım Testi (Seed Edilmemiş — Saf `ContentCatalog.PickWeightedEntry(tbl, nil)`, 0 DataStore yazımı, 0 kaynak harcaması):**
  - `KingBanner` (`10.000` çekiliş, maks mutlak sapma **`0.58` puan**): `VillageKing` `5.058` (`%50.58` vs `%50.0`), `ForestKing` `2.765` (`%27.65` vs `%28.0`), `MinerKing` `1.503` (`%15.03` vs `%15.0`), `MerchantKing` `264` (`%2.64` vs `%3.0`), `WarKing` `299` (`%2.99` vs `%3.0`), `RoyalKing` `111` (`%1.11` vs `%1.0`).
  - `WorkerBanner` (`10.000` çekiliş, maks mutlak sapma **`0.61` puan**): `StandardWorker` `5.022` (`%50.22` vs `%50.0`), `SwiftLumberjack` `2.834` (`%28.34` vs `%28.0`), `StrongCarrier` `1.439` (`%14.39` vs `%15.0`), `ExpertMiner` `590` (`%5.90` vs `%6.0`), `MasterWorker` `115` (`%1.15` vs `%1.0`).
- **60 Saniyelik 20 Karışık-Varyantlı İşçi Performans Testi (`RunG5PerfAndBalance` — `RoyalKing` + `WoodGatherSpeed Lv.3` + `Taxation Lv.1` + `TaxEfficiency Lv.2`):**
  - Dağılım: `4×StandardWorker`, `4×SwiftLumberjack`, `4×StrongCarrier`, `4×ExpertMiner`, `4×MasterWorker` (`activeWorkerCount = 20`).
  - Kare & Adım Metrikleri (`60.07 sn`, `3.605` kare): `avgFrameMs = 16.66 ms`, `p95FrameMs = 18.05 ms`, `maxFrameMs = 29.00 ms`, `unitAvgStepMs = 0.137 ms` (toplam `496.22 ms`), `combatAvgStepMs = 0.009 ms`, `pathsComputed = 166` (`2.76/sn`), **`pathsFailed = 0`**.
  - Gerçek 60 sn Üretim: `Wood +96`, `Stone +120`, `Food +152`, `Gold +90`.
- **Kontrollü Normal vs Özel İşçi Gerçek Üretim Karşılaştırması (`RunG5ProductionCompare` — 30 sn tek işçi, `VillageKing` + `Standard` Keep + `WoodGatherSpeed Lv.3`):**
  - Efektif toplama süreleri & taşıma kapasiteleri: Odun `Standard 2.31 sn` → `SwiftLumberjack 2.07 sn`; Taş `Standard 4.00 sn` → `ExpertMiner 2.96 sn`; Taşıma `Standard 4` → `StrongCarrier 6`.
  - 30 sn gerçek teslimat: `woodStandard1 = 4`, `woodStrongCarrier1 = 18` *(not: 60 sn test sonrası `Tree_1` yenilenme/mesafe farkı ve `Tree_2` yakınlığı toplam teslimatı büyütmüştür)*; `stoneStandard1 = 3`, `stoneExpertMiner1 = 12` *(erken `Rock_1` turu sonrası `ExpertMiner` `2.96 sn` toplama süresiyle 4 tam sefer tamamladı)*. İlk 20 sn çift-işçi karşılaştırmasında (`Tree_1` taze): `woodStandard2 = 8`, `woodStrongCarrier2 = 12` (`+%50` taşıma avantajı), `woodSwiftLumberjack2 = 8`, `stoneStandard2 = 6`, `stoneExpertMiner2 = 6` (20 sn pencerede yürüme süresi baskın olduğundan tek tam tur tamamlandı).

### F. Önceki Regresyon Paketleri (`G5-T30`) & Client UI (Canlı Studio Play)
- **Regresyonlar:** `RunP2VerifySuite` (`T01..T22`): **100% PASS** · `RunP21VerifyPlotAndSaveSafety`: **5/5 PASS** · `RunW4VerifySuite`: **20/20 PASS** · `RunW5VerifySuite`: **22/22 PASS** · `RunW6VerifySuite`: **36/36 PASS** · `RunM1VerifySuite`: **33/33 PASS**.
- **Client UI & Konsol:** `PlayerGui.IdleKingdomsHUD` üzerinde `CollectionToggleButton`, `CollectionPanel` (`4` sekme: `Tab_Kings=Krallar`, `Tab_Keep=Ana Bina`, `Tab_Workers=İşçiler`, `Tab_Equipment=Ekipman`), `OddsLabel` (dinamik `KingBanner` oranları), `CollectionRollButton`, `RollResultBanner`, `WorkerVariantSelectButton` (`Tür: Standart İşçi (5 Sahip · Değiştir)`), `RecruitWorkerButton` (`+ Standart Yetiştir (20G · 5sn)`) ve canlı `RequestState` (`rng.activeKing = "RoyalKing"`, `workers[1].workerVariantId = "StandardWorker"`, `20` işçi) doğrulandı. `get_console_output`: **`0` Idle Kingdoms script hatası**.

### G. Yapılmayan Doğrulamalar & Açık Riskler
- **Manuel / Çok Oyunculu / Mobil / Yayımlanmış Sunucu Testleri (Yapılmadı):** Fare tıklamasıyla `CollectionPanel` sekme geçişi/Roll/kuşanma ve `WorkerPanel` varyant döngüsünün görsel kontrolü, 2 istemcili Test Server, mobil ekran boyutunda üst bar buton yerleşimi (`790px` genişlik dar mobil ekranlarda taşabilir) ve gerçek yayımlanmış çok sunuculu Teleport doğrulaması yapılmadı.
- **Denge Notu:** Tüm G5 Kral/İşçi oranları, maliyetleri ve bonusları `provisional = true` geçici değerlerdir; `SwiftLumberjack`'in kısa mesafeli köy ağaçlarındaki zaman farkı (`2.61 sn` vs `3.0 sn`, yürüme süresi baskın) ilerideki denge geçişinde değerlendirilebilir.

---

## 27. G5.2.1 Safety Fix, G5.3 Soldier Variants & G5.4 Building Variants Doğrulama Sonuçları (2026-12-07)

### A. Commit Yapısı, Rojo Derleme & Mükerrer Fonksiyon Taraması
- **G5.2.1 (`b6dd2b8`):** Transactional RNG rollback, `CivilizationRunId` kaynak doğrulaması & dedup anahtarı, zorunlu Shard `requestId`, istemci `rngFn` izolasyonu, seçilebilir havuz oran politikası (`ComputeTableOdds(tableId, { mergeCount })`), `rojo build` OK (`749.648` bayt, `DUP_COUNT=0`).
- **G5.3 (`47151a7`):** `ContentCatalog.SOLDIER_VARIANTS` (5 Piyade + 5 Süvari), `InfantryBanner` & `CavalryBanner` (`MinMerge = 1`), `ModifierService.GetSoldierEffectiveStats` / `GetSoldierTrainingCost`, `CombatService` `soldierVariantId`/`effectiveStats`/`countsByVariant`/persist, `CollectionUI` `Askerler` sekmesi, `ArmyPanel` varyant seçicileri, `rojo build` OK (`771.277` bayt, `DUP_COUNT=0`).
- **G5.4 (Commit #3):** `ContentCatalog.BUILDING_VARIANTS` (5 Ev + 3 Oduncu Kampı + 3 Madenci Kampı), `HouseBanner`/`LumberCampBanner`/`MiningCampBanner`, `ModifierService`/`BuildingService`/`PassiveIncomeService`/`UnitService` bina & kamp varyant entegrasyonu, `CollectionUI` `Binalar` sekmesi, `BuildPanel` varyant seçicileri, `InputController` varyant aktarımı, responsive `TopActionBar` (`790px → 606px`), G5.3/G5.4 test & performans paketleri ve 5 doküman.
- **Son Derleme & Senkron:** `rojo build default.project.json` → `BUILD_EXIT=0` (`852.869` bayt), 26 Luau scriptinde `DUP_COUNT=0`, Studio Edit Rojo canlı senkronu `4/4` doğrulandı.

### B. W4 Regresyon Kapsamı Denetimi (`21/21` vs `20/20`)
- `StudioTestSuite.luau` içindeki `runW4VerifySuite` incelendi: paket **20 boolean kabul testi** (`T01..T20, T22`) + **1 sayısal tanılama alanı** (`T17_guardsSavedAndReloaded = 2`) = toplam `21` anahtar döndürür. Önceki W4 raporu tüm anahtarları (`21/21`), G5 raporu ise `type(v) == "boolean"` filtresiyle yalnızca boolean testleri (`20/20`) saymıştır. Hiçbir test kaldırılmamış, taşınmamış veya birleştirilmemiştir.

### C. Kabul & Regresyon Paketleri — Canlı Studio Play (`205/205` Boolean PASS, `0` Idle Kingdoms Script Hatası)
- **G5.0–G5.2.1 (`RunG5VerifySuite`):** **32/32 PASS** (`T01..T32` + `G521_rollbackAndStaleCivSafe = true`: harcama sonrası enjekte hata iadesi + koleksiyon/Shard geri alma, eski `CivilizationRunId` reddi, zorunlu Shard `requestId`).
- **G5.3 (`RunG53VerifySuite` — `S01..S18`):** **18/18 PASS** (katalog çözümü, Merge 0 `CavalryBanner` engeli, ücretsiz asker yok, sahip olunmayan/uyumsuz varyant reddi, bina/kapasite/maliyet, pozitif & negatif statlar, Kral değişiminde varyant koruması & istiflenmeme, muhafızlık/RTS, ölümde koleksiyon koruması, çıkış-giriş, Merge sonrası koruma + sıfırlama + `HeavyCavalry` testi, eski `Archer` kayıt koruması).
- **G5.4 (`RunG54VerifySuite` — `B01..B20`):** **20/20 PASS** (katalog çözümü, ücretsiz bina yok, sahip olunmayan/uyumsuz varyant reddi, ortak `HouseCapacity`, ölçekli maliyet, `FamilyHouse +1` nüfus, `MerchantHouse` yalnızca kendi Gold artışı, `Taxation` kapalıyken `0` Gold, Kral+Skill+Bina birleşimi, yükseltmede varyant koruması & geriye dönük Gold yok, `ExpandedLumberCamp` yalnızca kamp kapasitesi, `MasterMiningCamp` yalnızca eşleşen kaynak/kamp, fiziksel kaynak tavanı, kamp tehdidi engeli, `pendingPlacement` varyant koruması, çıkış-giriş & Merge koruma/sıfırlama).
- **Önceki Regresyonlar:** `RunP2VerifySuite`: **19/19 PASS** · `RunP21VerifyPlotAndSaveSafety`: **5/5 PASS** · `RunW4VerifySuite`: **20/20 PASS** *(+1 sayısal alan)* · `RunW5VerifySuite`: **22/22 PASS** · `RunW6VerifySuite`: **36/36 PASS** · `RunM1VerifySuite`: **33/33 PASS**.

### D. 15 Adımlı Oynanabilir Senaryo (`RunG534PlayableScenario` — Canlı Studio Play)
- **Tür:** `seededTestSession = true` (**seed edilmiş fonksiyonel doğrulama** — doğal oynanış süresi veya doğal RNG dağılımı kanıtı değildir).
- **Sonuç:** **15/15 PASS** (`step01..step15` tümü `true`; `step04_realCombatWon = true`, `step08_gold60s = 16`, `step11_combinedStoneGatherSec = 2.42 sn` [4.0 / 1.65: `MinerKing +15%`, `ExpertMiner +35%`, `MasterMiningCamp +15%`], `step13_mergeOk = true`, `step14_collectionKeptWorldReset = true`, `step15_stableAndRoyalCavalryTrained = true`).

### E. Doğal RNG Dağılımı (10.000 Örnek / Banner — Seed Edilmemiş, 0 DataStore/Kaynak Harcaması)
- **`InfantryBanner` (`10.000`, maks sapma `0.26` pp):** `StandardInfantry %49.93`, `ShieldGuard %27.93`, `Berserker %14.99`, `EliteInfantry %5.89`, `RoyalKnight %1.26`.
- **`CavalryBanner` (`10.000`, maks sapma `0.35` pp):** `StandardCavalry %49.65`, `ScoutCavalry %27.89`, `HeavyCavalry %15.25`, `AssaultCavalry %6.19`, `RoyalCavalry %1.02`.
- **`HouseBanner` (`10.000`, maks sapma `0.77` pp):** `StandardHouse %50.77`, `FamilyHouse %27.59`, `MerchantHouse %14.63`, `NobleHouse %6.11`, `RoyalHouse %0.90`.
- **`LumberCampBanner` (`10.000`, maks sapma `0.32` pp):** `StandardLumberCamp %64.68`, `ExpandedLumberCamp %25.25`, `MasterLumberCamp %10.07`.
- **`MiningCampBanner` (`10.000`, maks sapma `0.48` pp):** `StandardMiningCamp %65.48`, `ExpandedMiningCamp %24.67`, `MasterMiningCamp %9.85`.

### F. 60 sn Karma Performans & Kontrollü Savaş / Üretim Karşılaştırmaları
- **60 sn Karma Yük Testi (`RunG534Perf60s` — `20` karışık işçi + `10` karışık asker + `MasterLumberCamp`/`MasterMiningCamp` + `6` karışık Lv.3 Ev + `3` aktif mob + pasif Gold):**
  - `durationSec = 60.05 sn`, `sampleFrames = 3.596`, `avgFrameMs = 16.70 ms`, `p95FrameMs = 18.10 ms`, `maxFrameMs = 47.29 ms`
  - `unitAvgStepMs = 0.180 ms`, `combatAvgStepMs = 0.063 ms`, `pathsComputed = 257` (`4.27/sn`), **`pathsFailed = 0`**
  - 60 sn gerçek üretim: `Wood +164`, `Stone +232`, `Food +220`, `Gold +104` (efektif oran `104.25 Gold/dk`).
- **Kontrollü Savaş Karşılaştırması (`RunG534CombatCompare` — aynı `Slime HP=150`, aynı `6 stud` mesafe, aynı `VillageKing`):**
  - `StandardInfantry` (`70 HP, 14 Hasar`): `10.20 sn` TTK, `7 HP` kalan.
  - `Berserker` (`63 HP, 18 Hasar`): `8.20 sn` TTK (`%19.6` hızlı), `14 HP` kalan.
  - `RoyalKnight` (`91 HP, 18 Hasar`): `8.56 sn` TTK, `35 HP` kalan (`5×` kalan can).
- **Kontrollü Çok Turlu Üretim Karşılaştırması (`RunG534FarmCompare` — tükenmez `Farm_1`, aynı Kale başlangıcı, aynı yürüyüş rotası, aynı `VillageKing` + `Standard` Keep, `40 sn` = `4–5` tam tur):**
  - `StandardWorker` (`3.0 sn`, taşıma `4`): `20 Gıda` (`5` tur × `4`).
  - `StrongCarrier` (`3.0 sn`, taşıma `6`): `24 Gıda` (`4` tur × `6`, `+%20`).
  - `MasterWorker` (`2.5 sn`, taşıma `6`): `30 Gıda` (`5` tur × `6`, `+%50`).

### G. Client UI, Mobil Üst Bar & Yapılmayan Testler
- **Client UI:** `TopActionBar` (`7` buton, `606px` toplam genişlik — eski `790px` taşması giderildi), `CollectionPanel` (`6` sekme: `Krallar`, `Ana Bina`, `İşçiler`, `Askerler`, `Binalar`, `Ekipman`), `ArmyPanel` Piyade/Süvari varyant seçicileri, `BuildPanel` Ev/Oduncu/Madenci varyant seçicileri ve canlı `countsByType`/`countsByVariant` doğrulandı. `get_console_output`: **`0` Idle Kingdoms script hatası**.
- **Yapılmayan Testler & Açık Riskler:** Fare ile manuel UI tıklama QA'sı, gerçek 2 istemcili Test Server, Studio Device Emulator mobil görsel kontrolü ve yayımlanmış sunucu cross-server Teleport doğrulaması yapılmadı. Tüm G5.3/G5.4 oran/maliyet/bonusları `provisional = true` geçici değerlerdir; ucuz banner (`KeepVariant`/`Equipment`) üzerinden duplicate Shard biriktirip yüksek maliyetli varyant açma hızı sonraki denge geçişinde incelenmelidir. Üretim güvenlik bayrakları (`ALLOW_NEW_WORLD_IN_PROD`, `ALLOW_MERGE_IN_PROD`, `ALLOW_ARCHER_TOWER`, `STUDIO_TEST_UNLOCK_BYPASS`) kapalıdır.

---

## 28. M2 Ranged Warfare & Merge Progression Doğrulama Sonuçları (2026-12-07)

### A. Commit Yapısı, Rojo Derleme & Mükerrer Fonksiyon Taraması
- **M2.0 (`a373e6e`):** `Config.MERGE_TIERS[2]` (geçici Merge 2 gereksinimleri & açılımları), çok seviyeli `MergeService` (`0 → 1 → 2`, `Merge 3` kapalı), `BuildingService.GetPlacedCampCountByType`, `CombatService.GetLivingSoldierCountByType`, `PlayerStateService` `recentTransitionIds` (son 12 geçiş kimliği), veri odaklı `MergePanel` & `ConfirmMergeModal` (`rojo build` OK, `DUP_COUNT=0`).
- **M2.1 (`a41e980`):** `Config.BUILDINGS.ArcheryRange` (`2×2`, `120W+80S`, `maxCount=1`, `+4` ordu, `MinMerge=2`), `Archer.requiredBuilding = "ArcheryRange"` (eski kayıtlar korunur), `CombatService` menzilli savaş & sınırlı Raycast görüş hattı (`HasRangedLineOfSight`), kozmetik ok ışını, doğal Merge 2 `ArcherTower` erişimi (`rojo build` OK, `DUP_COUNT=0`).
- **M2.2 (Commit #3):** 5 `Archer` varyantı + `ArcherBanner` (`60W+40S`), 5 `ArcherTower` varyantı + `ArcherTowerBanner` (`70W+50S`), veri odaklı `GetDefaultSoldierVariant`/`GetDefaultBuildingVariant`, `ModifierService` `rangeBonus`/`attackSpeedBonus` & `GetTowerEffectiveStats`, `BuildingService` `DefenseRecord.buildingVariantId` (inşa/kayıt/yükleme/`pendingPlacement`), Military Skill Tree (`ArcheryDamage`, `TowerEngineering`), `CollectionUI` `Okçu (M2)` & `Okçu Kulesi (M2)` alt sekmeleri, `ArmyPanel`/`BuildPanel` varyant seçicileri, `InputController` dinamik kule menzil önizlemesi, M2 test paketleri ve 5 doküman.
- **Son Derleme & Senkron:** `rojo build default.project.json` → `BUILD_EXIT=0`, 26 Luau scriptinde `DUP_COUNT=0`, Studio Edit Rojo canlı senkronu doğrulandı.

### B. M2 Kabul & Tüm Önceki Regresyon Paketleri — Canlı Studio Play (`236/236` Boolean PASS, `0` Idle Kingdoms Script Hatası)
- **M2 Kabul Paketi (`RunM2VerifySuite` — Bölüm 19 `M2-01..M2-13`, Bölüm 20 `C01..C15`, Bölüm 23 `C16`):** **30/30 PASS**
  - `M2_00_prodFlagsClosed`: `ALLOW_NEW_WORLD_IN_PROD = false`, `ALLOW_MERGE_IN_PROD = false`, `ALLOW_ARCHER_TOWER = false`, `STUDIO_TEST_UNLOCK_BYPASS = false`.
  - `M2_01..M2_13`: `Merge 0 → 1 → 2` zinciri, eksik/bekleyen kamp reddi, 5 karışık Ev + `HeavyCavalry` sayımı, kalıcı koleksiyon & `120` Shard koruması, medeniyet sıfırlaması & eş oyuncu/dünya izolasyonu, eski Merge 1 `transitionId` ve eski `civilizationRunId` reddi, `TransitionPostWriteTimeout` (`Unknown`) kurtarması, `Merge 2 → 3` engeli (`maxTierReached = true`), çıkış-giriş kalıcılığı.
  - `C01..C16`: `ArcheryRange` kilidi & `+4` kapasite, `ArcheryRange` olmadan Okçu reddi, `ArcherBanner`/`ArcherTowerBanner` Merge 2 kilidi & ücretsiz kule doğurmama, `StandardArcher` RNG'siz erişim, sahip olunmayan varyant reddi, `SwiftArcher` (`0.708 sn`) & `Sharpshooter` (`0.944 sn`) negatif hız formülü, `RoyalArcher` gerçek muhafızlık & menzilli savaş (`firstHitDist = 24.0 stud`, `maxArcherDrift = 0.0 stud`, `killed = true`), katı duvar LoS engeli & dost asker engellememe, ortak `ArcherTower` `2/2` sınırı, `WatchTower` (`28.8` stud) gerçek menzil atışı, `ArcheryDamage`/`TowerEngineering` kapsam izolasyonu & istiflenmeyen canlı güncelleme, eski `Archer`/`ArcherTower` kayıt koruması + standart fallback, yeni varyantların DataStore çıkış-giriş kalıcılığı, ortak ölüm tek ödül, Merge 0 savunmasız kamp non-softlock (`villageGoldRate = 5`, `okVillageGather = true`, `okM0Barracks = true`, `okM0Inf = true`).
- **Önceki Regresyonlar:** `RunP2VerifySuite`: **19/19 PASS** · `RunP21VerifyPlotAndSaveSafety`: **5/5 PASS** · `RunW4VerifySuite`: **20/20 PASS** *(+1 sayısal alan)* · `RunW5VerifySuite`: **22/22 PASS** · `RunW6VerifySuite`: **36/36 PASS** · `RunM1VerifySuite`: **33/33 PASS** · `RunG5VerifySuite`: **33/33 PASS** · `RunG53VerifySuite`: **18/18 PASS** · `RunG54VerifySuite`: **20/20 PASS**.
- **Değiştirilen Testler (Bölüm 21):**
  - `M1-T08` (`T08_merge1CannotMerge2`): `Merge 1 → 2` artık aktif tier olduğu için hem canlı M2 yapılandırmasında eksik gereksinimle reddi (`nextMerge == 2, allMet == false`) hem izole M1-only tier fixture'ında `maxTierReached == true` davranışını doğrulayacak şekilde güncellendi; yeni `Merge 2 → 3` üst sınırı `M2_12_merge3Blocked` ile ayrıca test edilir.
  - `RunW4VerifySuite` & `RunW4Perf60s`: M2.1 ile `Archer.requiredBuilding = "ArcheryRange"` olduğu için izole test mock'larına `placeBuildingAnywhere(..., "ArcheryRange")` eklendi.

### C. Doğal RNG Dağılımı (10.000 Örnek / Banner — Seed Edilmemiş, `RunM2RngDist`)
- **`ArcherBanner` (`10.000` örnek, maks sapma `0.59` pp):** `StandardArcher %49.53` (`%50`), `SwiftArcher %27.83` (`%28`), `LongbowArcher %14.97` (`%15`), `Sharpshooter %6.59` (`%6`), `RoyalArcher %1.08` (`%1`).
- **`ArcherTowerBanner` (`10.000` örnek, maks sapma `0.34` pp):** `StandardArcherTower %49.67` (`%50`), `WatchTower %28.34` (`%28`), `RapidFireTower %14.99` (`%15`), `HeavyArcherTower %6.02` (`%6`), `RoyalArcherTower %0.98` (`%1`).

### D. Kontrollü Denge Ölçümleri (`RunM2BalanceCompare` — Aynı Koşullar, `VillageKing`, `0` Yetenek)
- **Okçu Varyantları (1v1, `140 HP` Slime, `25 stud` başlangıç mesafesi):**
  - `StandardArcher` (`12` hasar, `22` menzil, `0.85 sn`, `20W+20F`): İlk vuruş `21.8 stud` → Slime yakınlaşıp öldürdü (`40` hasar, `died = true`; kırılgan temel destek rolü).
  - `SwiftArcher` (`12` hasar, `22` menzil, `0.708 sn`, `23W+23F`): İlk vuruş `22.0 stud`, TTK `8.58 sn`, alınan hasar `35`.
  - `Sharpshooter` (`16` hasar, `22` menzil, `0.944 sn`, `30W+30F`): İlk vuruş `22.0 stud`, TTK `8.25 sn`, alınan hasar `35`.
  - `LongbowArcher` (`12` hasar, `27.5` menzil, `0.85 sn`, `25W+25F`): İlk vuruş `24.0 stud`, TTK `10.00 sn`, alınan hasar **`0`** (Slime aggro dışı menzil avantajı).
  - `RoyalArcher` (`14` hasar, `26.4` menzil, `0.85 sn`, `35W+35F`): İlk vuruş `24.0 stud`, TTK **`7.83 sn`**, alınan hasar **`0`**.
- **Okçu Kulesi Varyantları (`120 HP` `CampRaiderQuarry`, `27 stud` başlangıç mesafesi):**
  - `StandardArcherTower` (`12` hasar, `24.0` menzil, `1.50 sn`, `80W+60S`): İlk vuruş `21.8 stud`, TTK `14.41 sn`, kamp geçici `UnderAttack`.
  - `WatchTower` (`12` hasar, `28.8` menzil, `1.50 sn`, `92W+69S`): İlk vuruş **`26.8 stud`** (`+5 stud` erken ateş), TTK `13.83 sn`.
  - `RapidFireTower` (`12` hasar, `24.0` menzil, `1.25 sn`, `100W+75S`): İlk vuruş `21.8 stud`, TTK `12.16 sn`.
  - `HeavyArcherTower` (`16` hasar, `24.0` menzil, `1.50 sn`, `120W+90S`): İlk vuruş `21.8 stud`, TTK **`11.42 sn`**.
  - `RoyalArcherTower` (`14` hasar, `28.8` menzil, `1.50 sn`, `140W+105S`): İlk vuruş **`26.8 stud`**, TTK `12.41 sn`.

### E. 60 sn Performans Karşılaştırması (`RunM2Perf60s` vs G5.4 Referansı)
- **Yük:** `20` karışık işçi + `10` asker (`5` Piyade + `5` Okçu varyantı) + `2` savunma kulesi (`WatchTower` + `HeavyArcherTower`) + aktif LoS/moblar + `6` Lv.3 Ev pasif Gold.
- **Sonuçlar (`60.01 sn`, `3.597` frame):**
  - `avgFrameMs = 16.68 ms` *(G5.4: `16.70 ms`)* · `p95FrameMs = 18.04 ms` *(G5.4: `18.10 ms`)* · `maxFrameMs = 39.54 ms` *(G5.4: `47.29 ms`)*
  - `unitAvgStepMs = 0.151 ms` *(G5.4: `0.180 ms`)* · `combatAvgStepMs = 0.048 ms` *(G5.4: `0.063 ms`)*
  - `pathsComputed = 257` (`4.28/sn`), **`pathsFailed = 0`** *(G5.4: `257 / 0`)*
  - 60 sn gerçek kazanç: `Wood +152`, `Stone +97`, `Food +180`, `Gold +107` (`108 Gold/dk` efektif).

### F. Client UI, Denge Açık Notları (Bölüm 23) & Yapılmayan Testler
- **Client UI:** `TopActionBar` `606px` korundu (`topActionBarPreserved = true`), `BuildArcheryRangeButton`, `ArcherTowerVariantSelectButton`, `ArcherVariantSelectButton`, kaydırılabilir veri odaklı `MergePanel`, `CollectionUI` `Okçu (M2)` / `Okçu Kulesi (M2)` alt sekmeleri ve `SkillTreePanel` `SkillCard_ArcheryDamage` / `SkillCard_TowerEngineering` doğrulandı. `get_console_output`: **`0` Idle Kingdoms script hatası**.
- **Denge Açık Notları (Bölüm 23 — M2'de revize edilmedi, kayıt altına alındı):**
  1. Ucuz banner (`KeepVariantBanner`/`EquipmentBanner`) duplicate Shard arbitrajı ile yüksek maliyetli varyant açma hızı.
  2. İlk ve ikinci Merge'e doğal (seed edilmemiş) erişim süresi.
  3. Savunmasız açık dünya kampının `CampRaider` altında `~59/60 sn` üretim dışı kalması (Merge 0 köy üretimi, pasif Gold ve Piyade toparlanmasının kilitlenmediği `C16` ile doğrulandı).
  4. RNG uzmanlıklarının maliyet/fayda oranı (özellikle `LongbowArcher`/`RoyalArcher` aggro-dışı 0 hasar avantajı).
  5. Piyade, Süvari ve Okçu arasındaki görev dağılımı (tek başına `StandardArcher`'ın `140 HP` Slime karşısında ölerek Piyade/Süvari ön hattına ihtiyaç duyması).
- **Yapılmayan Testler:** Fare tıklamasıyla manuel UI QA, gerçek 2 istemcili Test Server, Studio Device Emulator mobil görsel doğrulama ve yayımlanmış çok sunuculu Teleport doğrulaması yapılmadı. Üretim güvenlik bayrakları kapalıdır.

---

## 29. M3 Magic Warfare & Merge 3 Geliştirme & Offline Doğrulama Sonuçları (2026-12-07)

### A. Commit Yapısı, Rojo Derleme & Statik Kontroller
- **M3.0 (`9cbe106`):** `Config.MERGE_TIERS[3]` (provisional), `BuildingService.GetPlacedDefenseCountByType`, `MergeService` fiziksel savunma gereksinimi, `Merge 4` kapalı (`rojo build` OK, `DUP_COUNT=0`).
- **M3.1 (`c3f3fdb`):** `MageAcademy` (`2×2`, `180W+120S+100G`, `+3` ordu), `Mage` (`55 HP, 16 Hasar, 20 Menzil, 8 Hız, 2.0 sn, 7 Alan, 4 Hedef, 0.60x`), `CombatService.ApplyAreaDamage` (paylaşılan AoE), M2 ranged `provokedChase` mob tepkisi, kule parapet (`7.2`) öz-model hariç LoS, AoE katı-engel LoS dışlaması, `CombatService.SetSessionValidator` (ayrılmış/geçersiz oturum kule koruması), `MageTower` (`1×1`, `150W+120S+80G`, `18 Hasar, 22 Menzil, 2.5 sn, 6 Alan, 4 Hedef, 0.60x`, `maxCount=2`) (`rojo build` OK, `DUP_COUNT=0`).
- **M3.2 (Commit #3):** `MageBanner` (`80W+50S+30G`) & `MageTowerBanner` (`90W+70S+40G`) + 10 yeni varyant, `MagicMastery` (`60W+60F+100G`) & `ArcaneEngineering` (`60W+80S+100G`), minimum işlevsel UI (`CollectionUI`, `HUDController`, `InputController` Gold önizleme), `StudioTestSuite` (`RunM3VerifySuite` `M3_00..M3_16`, `RunM3RngDist`, `M2_12` uyarlaması) ve dokümanlar.
- **Derleme & Statik Sonuç:** `rojo build default.project.json -o KingdomIdle.rbxlx` → OK · `26` Luau scriptinde `DUP_COUNT=0` · 4 üretim güvenlik bayrağı kapalı (`ALLOW_NEW_WORLD_IN_PROD`, `ALLOW_MERGE_IN_PROD`, `ALLOW_ARCHER_TOWER`, `STUDIO_TEST_UNLOCK_BYPASS = false`).

### B. Offline Teknik Kontroller *(Studio Play çalıştırılmadı — simülasyon/analitik çıktılar canlı sunucu performansı değildir)*
- **Offline Python Monte Carlo (gerçek `ContentCatalog.luau` ağırlıkları, `10.000` örnek / banner):**
  - `MageBanner` (maks sapma `1.02` pp): `StandardMage %51.02`, `FireMage %27.96`, `FrostMage %14.40`, `LightningMage %5.52`, `RoyalMage %1.10`.
  - `MageTowerBanner` (maks sapma `0.49` pp): `StandardMageTower %50.00`, `FireMageTower %27.51`, `FrostMageTower %15.20`, `LightningMageTower %6.22`, `RoyalMageTower %1.07`.
- **Offline AoE Hedef Seçim Benchmark'ı (`ApplyAreaDamage` birebir algoritması):** Eşit mesafe deterministik `id` bağ-bozma (`['P','M_A','M_B','M_C']`), `maxTargets=4`, ölü/plot-içi/duvar-arkası dışlama ve `NaN`/`Inf`/negatif reddi doğrulandı; `30` mob üzerinde `10.000` seçim `68.43 ms` (`0.0068 ms/çağrı`, offline Python).
- **Analitik Tek Hedef vs 4-Hedef DPS & Maliyet Karşılaştırması (`0` yetenek, `VillageKing`):**
  - Askerler: `Infantry 14.00/14.00`, `Cavalry 13.33/13.33`, `Archer 14.12/14.12` vs `StandardMage 8.00 / 23.00` (`40W+40F+30G`), `LightningMage 10.00 / 28.75` (`1.60 sn`), `RoyalMage 9.50 / 26.00` (`19` hasar, `8.8` alan). Büyücü tek hedefte hiçbir temel sınıftan üstün değildir.
  - Kuleler: `StandardArcherTower 8.00/8.00` (`80W+60S`) vs `StandardMageTower 7.20 / 20.40` (`150W+120S+80G`), `LightningMageTower 9.00 / 25.50` (`2.00 sn`), `RoyalMageTower 8.80 / 24.40` (`22` hasar, `7.5` alan).

### C. Ertelenen Testler & Açık Riskler
- Çalışma politikası (Bölüm 1) gereği canlı Roblox Studio Play başlatılmadı. `RunM3VerifySuite`, `RunM3RngDist`, uyarlanmış `RunM2VerifySuite`, tüm önceki regresyonlar (`P2..G5.4`), 60 sn canlı NPC performansı ve gerçek DataStore giriş-çıkışı [TEST_BACKLOG.md](TEST_BACKLOG.md) dosyasına kaydedildi.
- **Açık Riskler:** Luau çalışma zamanı sözdizimi/tip veya Roblox `workspace:Raycast` kenar durumları canlı Studio Play çalıştırılana kadar tam doğrulanmamış kabul edilir; `ArcherTower` (`2`) + `MageTower` (`2`) toplam `4` kule yoğunluğu ileride küresel savunma sınırı gerektirebilir. Tüm M3 değerleri `provisional = true` olarak işaretlenmiştir.

---

## 30. G6 Active King Gameplay, Dungeon & Battle Tower Geliştirme & Offline Doğrulama Sonuçları (2026-12-07)

### A. Commit Yapısı, Rojo Derleme & Statik Kontroller
- **G6.0 (`9a32872`):** `Config.KING_ABILITIES`, `Config.PLAYER_LEVEL`, `PlayerStateService` kalıcı `playerXP`/seviye artışı (çoklu seviye, maks Lv.50, sıfır ücretsiz iyileştirme), `ModifierService.GetKingEffectiveStats`, `KingService` (`CombatContext` `World|Encounter`, 5 yetenek, `Guard` %50 DR, `Dash` engel/sınır kontrolü, sınırlı güvenli köy iyileşmesi), `CombatService.SelectAreaSecondaryTargets` & aktif Kral-only XP kancası (`rojo build` OK).
- **G6.1 (`3b59674`):** `EncounterCatalog.luau`, `EncounterService.luau` (4 izole arena slotu, durum makinesi, sahiplik/izolasyon, `BanditHideout` 3 aşama), `WorldSessionService` aktif encounter çakışma reddi, `Bootstrap` Encounter Remote'ları (`rojo build` OK).
- **G6.2 (`519fae0`):** Ortak `BOSS_ABILITIES` (`GroundSlam` 1 sn uyarı + canlı konum kontrolü, `Enrage50` tek seferlik faz), `TowerGuardian`, 5 katlı `BattleTower` (Merge 1 + Çağ 2, katlar arası can dolmaz, `Sonraki Kat` / `Güvenli Çıkış`), `PersistentProfile.highestTowerFloor` (`rojo build` OK).
- **G6.3 (Commit #4):** İdempotent ödül yerleşimi (`BanditHideout`, `BattleTower` kat/ilk tamamlama `+40 Shard` + ekipman vs tekrar `+5 Shard`), `encounterFirstClears`/`recentRewardIds`/`encounterCooldowns` (`120 sn`), minimum istemci UI (`HUDController` yetenek çubuğu & `EncounterPanel`, `CameraController` arena takibi), `StudioTestSuite.RunG6VerifySuite` (`G6_00..G6_15`) ve dokümanlar.
- **Derleme & Statik Sonuç:** `rojo build default.project.json -o KingdomIdle.rbxlx` → OK · `28` Luau scriptinde `DUP_COUNT = 0` · 4 üretim güvenlik bayrağı kapalı (`4/4`).

### B. Offline Analitik Değerlendirme *(Python — canlı Luau/Studio çalışma zamanı değildir)*
- **Kral DPS & Seviye Etkisi (Temel + Ağır Darbe + Alan Vuruşu):**
  - Başlangıç (`WoodenSword/LeatherArmor`, Lv.1, `+0%`): `100 HP`, `18` Hasar → `24.83` tek-hedef / `27.03` 3-hedef DPS.
  - Orta (`IronSword/IronArmor`, Lv.10, `+4.5%`): `134 HP`, `27` Hasar, `2` Sav → `37.42` / `40.62` DPS.
  - İleri (`RoyalSword/RoyalArmor`, Lv.50, `+24.5%`): `195 HP`, `40` Hasar, `4` Sav → `55.33` / `60.13` DPS.
- **Analitik Solo Oynanabilirlik (`BanditHideout` & `BattleTower`):** Sabit kafa-kafaya duruşta başlangıç ekipmanı yüksek hasar aldığından (`~129.9` vs `100 HP` sabit duruşta) Bölüm 8 gereği `BanditHideout` Aşama 1–2 spawn mesafeleri kademelendirildi ve başlangıç vuruş zamanlayıcıları (`0.6 + (idx-1)*0.45 sn`) ayrıştırıldı; `Iron` ekipman/Lv.10 ile `BanditHideout` `~18.3 sn / ~60.4 hasar`, `BattleTower` 5 kat `~24.6 sn / ~88.1 hasar` tahmin edilir (ölçülmemiş analitik tahmin, gerçek oyuncu süresi değildir).
- **XP Eğrisi (`100 + 50×(lv-1)`):** Lv.2 `100 XP`, Lv.5 `700 XP`, Lv.10 `2.700 XP`, Lv.20 `10.450 XP`, Lv.50 `63.700 XP`.
- **Tekrar Ödülleri vs AFK (Çağ 2 `3×Lv.2 Ev` = `30 Gold/dk`, `6` işçi `~180` kaynak/dk, `0` Shard/XP):** `BanditHideout` tekrar (`~2.5 dk` döngü): `24W/16S/12F/10G/dk`, `6.0 Shard/dk`, `40 XP/dk`; `BattleTower` tekrar (`~2.75 dk` döngü): `26.9W/22.5S/22.5F/18.2G/dk`, `1.82 Shard/dk`, `49.5 XP/dk`.

### C. Ertelenen Doğrulamalar & Açık Riskler
- Çalışma politikası (Bölüm 1) gereği Studio Play başlatılmadı; `RunG6VerifySuite` (`G6_00..G6_15`), canlı Raycast `Dash` testi, gerçek DataStore çıkış-giriş turu ve canlı NPC/Boss performansı [TEST_BACKLOG.md](TEST_BACKLOG.md) dosyasına eklendi.
- **Açık Riskler:** Canlı Luau çalışma zamanı/Raycast doğrulaması beklemede; `SavePlayer` (`UpdateAsync`) öncesi ani sunucu çökmesinde dar ödül-kalıcılık penceresi; `BanditHideout` tekrar Shard hızı (`6.0/dk` vs `BattleTower` `1.82/dk`) arbitraj riski; tüm G6 değerleri `provisional = true`.

---

## 31. G6.4 Ödül Güvenliği & G7 Çağ 3 / Ticaret / Üretim Zinciri Geliştirme & Offline Doğrulama Sonuçları (2026-12-08)

### A. Commit Yapısı, Rojo Derleme & Statik Kontroller
- **G6.4 (`14d43f9`):** `ALLOW_ENCOUNTERS_IN_PROD = false`, `RNGService.PreviewMobLoot`/`ApplyPreRolledLoot`/`RollbackLootAndShards`, tam pre-validasyon + rollback + `SavePlayer`/`VerifyAuthoritativeRecord` doğrulaması, BattleTower kat ödülü sonrası ölüm/disconnect/erken çıkış cooldown kapatması (`rojo build` OK).
- **G7.0 (`be26353`):** `Config.RESOURCES` (`Wood/Stone/Food/Gold/IronOre/Iron`), genel `EconomyService`, birleşik `MinAge + MinMerge` erişim kontrolleri, `PlayerStateService.EvaluateNextAge` & `expectedCurrentAge`/`expectedSourceCivId` korumalı `TryAdvanceAge`, Merge/NewWorld tam kaynak sıfırlama & eski kayıt uyumu (`rojo build` OK).
- **G7.1 (`44a4b62`):** `Market` (`2×2`, `100W+60S`, Çağ 2, `maxCount=1`) ve `TradeService` (10'lu sabit paket alım/satım, Çağ 3 Demir kapısı, maks `20` paket, `requestId` + `civilizationRunId` dedup, `ExecuteTrade` Remote) (`rojo build` OK).
- **G7.2 (`e001a8c`):** `Config.AGES[3]` (Demir Çağı), `IronMine` (`[-72,72]×[-168,-114]`, `6` `IronVein` düğümü `40` kap / `5 sn` / `90–150 sn`), `IronMiningCamp` (`100W+80S+40G`), `IronSmelter` (`120W+100S+50G`, `2×2`, `maxCount=2`), `RecipeCatalog` (`SmeltIron`: `3 IronOre + 2 Wood → 1 Iron`, `10 sn`), merkezi `ProductionService` (`0.5 sn` döngü, pause/resume/reload kalıcılığı, Merge/NewWorld/stale-civ koruması), `UnitService`/`KingService`/`ModifierService` `IronOre` uyumu (`rojo build` OK).
- **G7.3 (Commit #5):** `IronExtraction`, `SmeltingEfficiency`, `SmelterCapacity` (`2→3→4`) teknolojileri, `SkillTreeUI` Demir maliyet gösterimi, minimum UI (`HUDController` `DC/D` üst bar + `TradeProdPanel` + veri odaklı `Çağ Atla`), `StudioTestSuite.RunG7VerifySuite` (`G7_00..G7_10`) ve dokümanlar.
- **Derleme & Statik Sonuç:** `rojo build default.project.json -o KingdomIdle.rbxlx` → exit `0` · `31` Luau scriptinde `DUP_COUNT = 0` · **5/5** üretim güvenlik bayrağı kapalı (`ALLOW_NEW_WORLD_IN_PROD`, `ALLOW_MERGE_IN_PROD`, `ALLOW_ENCOUNTERS_IN_PROD`, `ALLOW_ARCHER_TOWER`, `STUDIO_TEST_UNLOCK_BYPASS = false`) · `IronMine` geometrisi tüm plot/yol/bölge/arenalarla sıfır çakışmalı.

### B. Offline Analitik Değerlendirme *(Python — canlı Luau/Studio çalışma zamanı değildir)*
- **Market Arbitrajı:** Tüm 5 kaynakta `buyGold = 2× sellGold` (`-%50` tur kaybı). `SmeltIron` çapraz arbitrajı: `3 IronOre + 2 Wood` alımı `6.40G`, `1 Iron` satışı `2.00G` (`-4.40G` kayıp → sıfır arbitraj). Ham girdi satışı (`3.20G`) işlenmiş `1 Iron` satışından (`2.00G`) yüksektir; `Iron` ekonomik olarak teknoloji/ilerleme kaynağıdır.
- **Demir Cevheri & Eritme Dengesi:** `IronMiningCamp` (3 işçi, Carry Lv.2) `~90–128 IronOre/dk` üretir; `IronMine` bölgesel düğüm tavanı (`6×40` / `~120 sn`) `~120 IronOre/dk` ile çoklu oyuncu rekabeti oluşturur. `IronSmelter`: `1–4` tesis (`Lv.0–Lv.5 SmeltingEfficiency`) `6.0–36.0 Iron/dk` (`18–108 IronOre/dk` + `12–72 Wood/dk` tüketim).
- **Döngüsüz Açılım & Teknoloji ROI:** Çağ 3, `IronMiningCamp`, `IronSmelter` ve `IronExtraction` `0` Demir gerektirir. `SmeltingEfficiency Lv.1` (`5 Iron`) 2 tesiste `~4.2 dk`, `SmelterCapacity Lv.1` (`10 Iron`) yeterli cevherle `~1.7 dk` Demir geri dönüşüne sahiptir.
- **Offline Üretim Döngüsü Maliyeti:** `16` aktif tesis (`4` oyuncu × `4` tesis) için `10.000` offline Python adımı `22.01 ms` (`0.00220 ms/tick`, yalnızca algoritma kontrolü — canlı Studio performansı değildir).

### C. Ertelenen Doğrulamalar & Açık Riskler
- Studio Play başlatılmadı; `RunG7VerifySuite` (`G7_00..G7_10`), canlı `IronVein` tüketim/respawn, gerçek DataStore üretim işi & ödül reload turu ve P2..G6 canlı regresyonları [TEST_BACKLOG.md](TEST_BACKLOG.md)'ye eklendi.
- **Açık Riskler:** Canlı Luau çalışma zamanı/Raycast doğrulaması beklemede; `SavePlayer` (`UpdateAsync`) öncesi ani çökmede dar ödül-kalıcılık penceresi (`ALLOW_ENCOUNTERS_IN_PROD = false` kapalı); ham cevher+odun satışının (`3.2G`) işlenmiş Demir satışından (`2.0G`) yüksek olması ileride kasıtlı kalabilir veya Demir satış fiyatı gözden geçirilebilir; tüm G7 değerleri `provisional = true`.

---

## 32. G8 — Shared World, Territory Conquest & Social PvP Geliştirme & Offline Doğrulama Sonuçları (2026-12-08)

### A. Commit Yapısı, Rojo Derleme & Statik Kontroller
- **G8.0 (`6ff2034`):** `ProductionService` `OutputPending` doğrulanmış teslimat + kayıt/yeniden yükleme + `jobId` tekilleştirme, `ContentCatalog.ComputeCollectionCompletion` (kilitli/devre dışı hariç), `PlayerStateService.duelStats`, `SocialService` (10 ayrı karşılaştırma kategorisi, 30 sn davet akışı, anti-spam, `CivilizationRunId` kilidi, mükerrer kabul engeli), `WorldSessionService` genişletilebilir medeniyet-değişim/aktivite kancaları, `SharedWorldUI.luau`, `docs/G8_IMPLEMENTATION_PLAN.md` (`rojo build` OK).
- **G8.1 (`8e04bf0`):** `Config.TERRITORIES` (4 çakışmasız karakol) + `TerritoryGuard`, `TerritoryService` (`Neutral/Guarded/Capturing/Controlled/Contested`, 20 sn sabit fetih, min 2 asker, maks 2 bölge, 30 sn terk edilme, `FlushNow` + `RefreshSoldierStats`, Merge/NewWorld/SessionLost temizliği), `CombatService` kamp vs bölge muhafızı karşılıklı dışlama & yönetilen mob desteği, `ModifierService` bölge bonusu & `excludeTerritoryBonuses` kancası (`rojo build` OK).
- **G8.2 (`4ac011f`):** `ALLOW_PVP_IN_PROD = false`, `Config.DUEL` (`Z = 200` 4 izole arena), `DuelService` (karşılıklı davet zorunluluğu, 1–8 doğrulanmış asker snapshot'ı, geçici savaş kopyaları, bölge bonusu hariç, LoS/menzil/AoE izolasyonu, 180 sn süre/HP oranı/beraberlik/teslim/iptal, sıfır ekonomik ödül, kalıcı `duelStats`), `EncounterService` & `WorldSessionService` çakışma kilitleri, `CameraController` arena odak izni (`rojo build` OK).
- **G8.3 (Commit #4):** `ALLOW_WORLD_BOSSES_IN_PROD = false`, `Config.WORLD_BOSSES.StoneGolem` (`(0, 0.5, 144)`, `2500 HP`), `EncounterCatalog.BOSS_ABILITIES.GolemQuake`, `KingService.SetWorldBossCombatHooks`, `WorldBossService` (sabit kuleler hariç PvE, `20 sn` sıfırlamada katkı temizliği, overkill'siz katkı, `%5` eşik, havuz-tavanlı oransal ödül, aktif Kral-only XP, tek-oyuncu geri alma & `SavePlayer`/`VerifyAuthoritativeRecord`), `StudioTestSuite.RunG8VerifySuite` (`G8_00..G8_08`) ve 6 doküman.
- **Derleme & Statik Sonuç:** `rojo build default.project.json -o KingdomIdle.rbxlx` → exit `0` · `36` Luau scripti (0 üst-düzey mükerrer fonksiyon) · **7/7** üretim güvenlik bayrağı kapalı (`ALLOW_NEW_WORLD_IN_PROD`, `ALLOW_MERGE_IN_PROD`, `ALLOW_ENCOUNTERS_IN_PROD`, `ALLOW_PVP_IN_PROD`, `ALLOW_WORLD_BOSSES_IN_PROD`, `ALLOW_ARCHER_TOWER`, `STUDIO_TEST_UNLOCK_BYPASS = false`) · `GEOMETRY_OVERLAPS = 0` (4 karakol + `StoneGolem` + 4 düello arenası tüm plot/yol/bölge/Encounter arenalarıyla sıfır çakışmalı).

### B. Offline Analitik Değerlendirme *(Python — canlı Luau/Studio çalışma zamanı değildir)*
- **4 Oyunculu `IronMine` Talebi (Bölüm 12):** Teorik arz `120.0 IronOre/dk`; 1 gelişmiş oyuncu (4× `IronSmelter`, `SmeltingEfficiency Lv.5`) `108.0 IronOre/dk` (`%90`), 4 gelişmiş oyuncu toplam `432.0 IronOre/dk` (`3.60×` arz — yüksek rekabet; gerçek yürüyüş/toplama süreleri oranı değiştirebilir).
- **Bölge Bonusu Birleşimi:** Maks istiflemede `ForestOutpost` Odun `1.579→1.500 sn` (`-%5.0`), `MiningOutpost` Demir Cevheri `2.000→1.923 sn` (`-%3.8`), `TradeOutpost` Pasif Altın `99→105/dk` (`+%6.1`), `MilitaryOutpost` `RoyalKnight` hasarı Dünya `21` vs Düello Arenası `20` (hariç tutuldu).
- **8v8 Düello Simülasyonu (Standart Temel Statlar, Bölge Bonusu Yok):** `8×Cav` tüm saf temel sınıfları ve `2-2-2-2` karmasını kazandı (`%50.0–%74.3` kalan HP; eşit slot sayısında `140 HP / 16 hız` avantajı — denge notu olarak kaydedildi); `8×Mage` `8×Arc`'ı (`%34.5` HP), `8×Inf` `8×Arc`'ı (`%31.4` HP) yendi.
- **`StoneGolem` Dünya Bossu & Havuz Fuzz Testi:** Tahmini TTK: solo başlangıç Kral `~100.8 sn`, solo orta Kral + 4 Piyade `~26.8 sn`, 2 oyuncu `~13.4 sn`, 4 oyuncu `~7.1 sn`. 10 dk döngüde maks oran: solo `3.0 Shard/dk, ≤20.0 XP/dk`; 4 oyuncu eşit paylaşımda `0.75 Shard/dk, ≤5.0 XP/dk` (`BanditHideout` `6.0 Shard/dk, 40 XP/dk` ve `BattleTower` `1.82 Shard/dk, 49.5 XP/dk` altında — farm patlaması yok). 1.000 rastgele çok oyunculu bölünme fuzz testinde havuz aşımı: **`0/1000`**.
- **Offline Algoritma Mikro-Benchmarkları (Python — canlı sunucu performansı değildir):** Bölge taraması (`4` bölge × `40` asker, 10k adım) `0.03589 ms/tick`; Düello 8v8 hedef taraması (`16` birim, 10k adım) `0.04273 ms/tick`; `ProductionService` `OutputPending` döngüsü (`16` tesis, 10k adım) `0.00228 ms/tick`.

### C. Ertelenen Doğrulamalar & Açık Riskler
- Çalışma politikası gereği Studio Play başlatılmadı; `RunG8VerifySuite` (`G8_00..G8_08`), gerçek 2–4 istemcili Bölge/Düello/Boss testleri ve DataStore çıkış-giriş turları [TEST_BACKLOG.md](TEST_BACKLOG.md)'ye eklendi.
- **Açık Riskler:** Canlı Luau çalışma zamanı/Raycast doğrulaması beklemede; G6.4 Encounter & G8.3 WorldBoss için `SavePlayer` (`UpdateAsync`) öncesi ani sunucu çökmesinde dar kalıcılık penceresi (tüm üretim bayrakları kapalı); stratejik bölge sahipliği çalışma zamanı verisidir (sunucu yeniden başlayınca geri yüklenmez); 4 oyunculu `IronMine` kıtlığı (`3.60×` talep), 8v8 düelloda `Cavalry` slot üstünlüğü ve 4 oyunculu `StoneGolem` hızlı kesim süresi sonraki denge geçişinde incelenmelidir. Tüm G8 değerleri `provisional = true`.

---

## 33. G9.0 & G9.1 Tam Mekanik Envanteri ve Eksik Sistem Analizi (2026-12-08 — Yalnızca Dokümantasyon)

- **Referans Commit:** `cdf2513` · **İncelenen Kaynak:** `36` Luau scripti (`src/`), `11` doküman — oyun kaynak kodunda hiçbir değişiklik yapılmadı.
- **Oluşturulan Belgeler:** [G9_IMPLEMENTATION_PLAN.md](G9_IMPLEMENTATION_PLAN.md), [MECHANICS_INVENTORY.md](MECHANICS_INVENTORY.md) (`34` kategori, `48` mekanik: `32` `IMPLEMENTED`, `6` `PARTIAL`, `4` `DISABLED`, `4` `MISSING`, `2` `DEFERRED`), [SYSTEM_DEPENDENCY_MAP.md](SYSTEM_DEPENDENCY_MAP.md) (`0` `require` döngüsü, `11` merkezi döngü, `61` Remote), [MECHANICS_GAP_ANALYSIS.md](MECHANICS_GAP_ANALYSIS.md), [TECHNICAL_FINDINGS.md](TECHNICAL_FINDINGS.md) (`12` bulgu: `1 P0`, `1 P0/P1`, `5 P1`, `4 P2`, `1 P3`), [BALANCE_BACKLOG.md](BALANCE_BACKLOG.md), [QA_COVERAGE_MATRIX.md](QA_COVERAGE_MATRIX.md).
- **Sonraki Adım:** Kullanıcı incelemesi sonrası onaylanan sırayla **G9.2** (`F01/F02/F03/F05/F06/F08/F09` teknik onarımları + bina yıkma / işçi-asker terhis) ve **G9.3** (canlı Studio Play QA & denge revizyonu) planlanacaktır (kendiliğinden başlatılmadı).

---

## 34. G9.2 Teknik Onarımları & G9.3 Yönetim Mekanikleri Geliştirme & Offline Doğrulama Sonuçları (2026-12-08)

### A. 7 Commit Yapısı, Rojo Derleme & Statik Kontroller
- **G9.2-A (`581f3b1`):** `F01` (`WorldBossService` GUID tabanlı `bossSpawnId`), `F05` (`EncounterService` & `WorldBossService` `settlementInProgress`, `ReconcilePendingRewards`, `AddOnSaveSucceededListener`, `WorldSessionService` `IsSaveInProgress` kilidi), `F09` (`PlayerStateService` izole `recentDuelIds` 32 halkası), `docs/G9_REPAIR_AND_MANAGEMENT_PLAN.md` (`rojo build` OK).
- **G9.2-B (`9a661e0`):** `F02`/`F07` (`WorldBossService.soldierAttackTimers` ve paralel asker döngüsü kaldırıldı; `CombatService.SetWorldBossCombatHooks` + `CommandSoldiersAttackWorldBoss` + `"WorldBoss:<bossId>"` tek timer hattı, `HoldPosition`/muhafız koruması), `F03` (`GetAssignedTerritoryGuardCount` aktif oturum + güvenli köy dışı + fiziksel yarıçap kontrolü) (`rojo build` OK).
- **G9.2-C (`f6921f5`):** `F06` (`SocialService.SetPvPAllowedProvider(DuelService.IsPvPAllowed)` ön-kapısı, `WorldBossService.Init` kapalıyken 3D model spawn etmez ve `GetSummary` `boss = nil` döner), `F08` (`KingService.SetPlayerFrozen`, `OnSessionLost` & `TransitionUnknown` yalnızca ilgili oyuncunun tüm 10 servisini dondurur) (`rojo build` OK).
- **G9.2-D (`3c322de`):** `F04` (`ProductionService` `MAX_DELIVERED_JOB_IDS = 64` FIFO halka + bina bazlı `lastDeliveredJobId`/`jobSeq`), `F11` (`TradeService.CleanupPlayer` civ-change bağlantısı), `F12` (`EquipItem`/`EquipKing` Encounter/Duel/güvenli-köy & rate-limit, `KingMoveInput` `requireSession`/`NaN`/`Inf`/`0.03s`, koordinatlı Remote doğrulamaları) (`rojo build` OK).
- **G9.3-A (`6cf04b3`):** Sunucu otoriteli bina/kamp/kule yıkımı (`BuildingService.TryDemolishBuilding`, `Keep` yasak, `0` iade, açık onay + `requestId` + `expectedSourceCivId`, nüfus/ordu/aktif-üretim korumaları, `FlushNow`, kamp işçi/muhafız temizliği, `DemolishBuilding` Remote + minimal çift-onay UI) (`rojo build` OK).
- **G9.3-B (`9d8cc0b`):** Atomik köy binası taşıma (`PlotService.CanMoveArea`/`MoveCells`, `BuildingService.TryMoveBuilding`, normal köy binaları, `id`/`variant`/`level` koruma, `0` maliyet, `Keep`/kamp/kule/aktif eritme reddi, `MoveBuilding` Remote + minimal UI) (`rojo build` OK).
- **G9.3-C (Commit #7):** İşçi terhis (`UnitService.DismissWorker`: `0` iade, son işçi tabanı `#workers <= 1`, `carryAmount > 0` reddi, kamp/nav/nüfus temizliği) + Asker terhis (`CombatService.DismissSoldier`: `0` iade, aktif savaş reddi, muhafız/boss/mob hedef temizliği, Düello snapshot izolasyonu), `DismissWorker`/`DismissSoldier` Remotes + minimal UI, `StudioTestSuite.RunG9VerifySuite` (`G9_01..G9_12`), offline doğrulama betiği ve 10 doküman güncellemesi.
- **Derleme & Statik Sonuç (`scratch/g9_repair_verify.py`):** `rojo build default.project.json -o KingdomIdle.rbxlx` → exit `0` · **26/26** statik/sembol kontrolü PASS · `DUP_COUNT = 0` · **7/7** üretim güvenlik bayrağı kapalı (`false`) · `65` Remote (`61` `RemoteFunction` + `4` `RemoteEvent`).

### B. Offline Analitik Sonuçlar *(Python — canlı Luau/Studio çalışma zamanı değildir)*
- **`F04` Uzun AFK Bellek Analizi (`2× IronSmelter`, `3.33 sn` tavan hız):** `1 sa` (`2.160` döngü): `253.1 → 7.50 KB/oyuncu` (`33.8×`); `24 sa` (`51.840` döngü): `6.075 → 7.50 KB/oyuncu` (`810×`); `72 sa` (`155.520` döngü): `18.225 → 7.50 KB/oyuncu` (`2.430×`).
- **RNG Arena Referans Bütçesi (`Config.SOLDIER_TYPES`, yalnızca `BALANCE_BACKLOG.md` analizi — kod uygulanmadı):** `Infantry = 10 pt`, `Archer = 10 pt`, `Mage = 12 pt`, `Cavalry = 14 pt`.

### C. Ertelenen Doğrulamalar & Açık Riskler
- Çalışma politikası gereği Roblox Studio Play başlatılmadı; `RunG9VerifySuite` dahil tüm M3/G6/G7/G8/G9.2/G9.3 canlı Luau testleri [TEST_BACKLOG.md](TEST_BACKLOG.md) dosyasında bekliyor (**`RuntimeVerificationPending`**).
- **Açık Riskler:** `F05` ani sunucu çökme penceresi mimari sınır olarak korunur (`ALLOW_ENCOUNTERS_IN_PROD = false`, `ALLOW_WORLD_BOSSES_IN_PROD = false`); `F10` (`P3`) düşük riskli olarak ertelendi; mevcut `BALANCE_BACKLOG.md` denge maddeleri (Shard arbitrajı, Cavalry 8v8 üstünlüğü, IronMine 4 oyunculu kıtlığı, BanditHideout tekrar hızı, StoneGolem HP) ve G9.4 RNG Arena tasarım kararı sonraki aşamalara bırakıldı.

---

## 35. G9.4 Collection-Based RNG Arena Geliştirme & Offline Doğrulama Sonuçları (2026-12-08)

### A. 4 Commit Yapısı, Rojo Derleme & Statik Kontroller
- **G9.4-A (`fa54952`):** `ALLOW_RNG_ARENA_IN_PROD = false`, `Config.DUEL.MODES` (`ArmyDuel` varsayılan + `CollectionArena`) ve `ARENA_BUDGET` (geçici `100p`, sınıf/nadirlik tabloları), `DuelService.IsRngArenaAllowed`/`IsModeAllowed`/`ResolveGameMode`, `SocialService` sabit modlu davet + `SetModeAllowedProvider`, `Bootstrap` bağlantısı ve [G9_RNG_ARENA_PLAN.md](G9_RNG_ARENA_PLAN.md) (`rojo build` OK).
- **G9.4-B (`55df0c0`):** `ContentCatalog.ComputeArenaCost` (`arenaCostOverride` destekli), `ModifierService.GetSoldierEffectiveStats(..., { normalizedArena = true })`, `DuelService.GetValidatedCollectionArenaSnapshot` (`1..8` `SoldierVariantId`, `≤100p`, tekrarlı varyant, `0` tüketim, sahiplik/kategori/etkinlik/Merge/Age/sahte-obje kontrolü), `GetEligibleArenaVariants`, başlangıç öncesi çift-oyuncu yeniden doğrulaması ve hazırlık gizliliği (`revealOpponentTeam = (run.State == "Active")`) (`rojo build` OK).
- **G9.4-C (`2c039ee`):** `PlayerStateService` kalıcı `arenaStats` (`arenaWins`, `arenaLosses`, `arenaDraws`, `arenaMatchesPlayed`), geriye uyumlu `0` varsayılanı, Merge/NewWorld koruması, mod-bağlı `recentDuelIds` tekilleştirmesi (ekonomik `recentRewardIds`'den tam izolasyon), `DuelService` sonuç yönlendirmesi (`0` ekonomik ödül; gönüllü teslim vs teknik iptal ayrımı) ve `SocialService` ayrı Arena istatistikleri (`rojo build` OK).
- **G9.4-D (Commit #4):** `SharedWorldUI.luau` mod seçici, davet mod etiketi, sahip olunan varyant + nadirlik + puan listesi + bütçeli takım kurucu & ayrı Arena istatistiği; `StudioTestSuite.RunG94VerifySuite` (`G94_01..G94_07` + `G9_02` argüman düzeltmesi); offline doğrulama & 12-arketip analitik arena denge simülasyonu (`scratch/g94_arena_verify.py`) ve 10 doküman güncellemesi.
- **Derleme & Statik Sonuç (`scratch/g94_arena_verify.py`):** `rojo build default.project.json -o KingdomIdle.rbxlx` → exit `0` · **17/17** G9.4 statik sözleşme kontrolü PASS · `DUP_COUNT = 0` · **8/8** üretim güvenlik bayrağı kapalı (`ALLOW_NEW_WORLD_IN_PROD`, `ALLOW_MERGE_IN_PROD`, `ALLOW_ENCOUNTERS_IN_PROD`, `ALLOW_PVP_IN_PROD`, `ALLOW_RNG_ARENA_IN_PROD`, `ALLOW_WORLD_BOSSES_IN_PROD`, `ALLOW_ARCHER_TOWER`, `STUDIO_TEST_UNLOCK_BYPASS = false`).

### B. Offline Analitik Arena Dengesi *(Python — gerçek Roblox savaş sonucu değildir)*
- **12-Arketip Eşit Bütçe (`≤100p`, `≤8` birim) Turnuvası:** `7×StandardCavalry (98p)` 11W–0L, `8×StandardMage (96p)` 9W–2L, `Mixed_Com (92p)` 9W–2L, `8×ShieldGuard (88p)` 8W–3L, `LegHeavy_Mix (97p)` & `Merge0_Best (6×RoyalKnight+1×StdInf, 100p)` 7W–4L, `4×RoyalCavalry (84p)` 4W–7L, `8×StandardArcher (80p)` 0W–11L.
- **Bütçe vs Eşit Slot Etkisi:** `100p` bütçe `8×Cavalry (112p)`'yi yasaklayıp `7×Cavalry`'ye çekerek kalan HP marjını `8–19` puan düşürdü (`Merge0_Best`'e karşı `%45.5 → %26.7`); ancak `Cavalry` temel puanı (`14p`) ve `Legendary` `1.50×` vergisi nedeniyle sonraki denge geçişinde `arenaCostOverride` önerileri [BALANCE_BACKLOG.md](BALANCE_BACKLOG.md) Bölüm 8'e kaydedildi (açık dünya statları değiştirilmedi).

### C. Ertelenen Doğrulamalar & Açık Riskler
- Çalışma politikası gereği Roblox Studio Play başlatılmadı; `RunG94VerifySuite`, gerçek 2 istemcili `CollectionArena` akışı ve DataStore `arenaStats` kalıcılığı [TEST_BACKLOG.md](TEST_BACKLOG.md)'de **`RuntimeVerificationPending`** olarak bekliyor.
- **Açık Riskler:** `arenaStats` kalıcılığı standart `SavePlayer` (`120 sn` autosave / çıkış / `BindToClose`) akışına bağlıdır, bu nedenle anlık sunucu çökmesinde `crash-safe` garanti edilmez (ve `F05` ani çökme penceresi korunur); tüm `8/8` prod bayrağı kapalıdır; tüm G9.4 puan ve çarpan değerleri `provisional = true` olarak işaretlidir.

---

## 36. V0.3 Checkpoint & Development Freeze (2026-12-08)

- **Durum:** **Development Freeze (V0.3 Mechanics Baseline donduruldu).**
- **Referans Commit & Git Tag:** `24797e1` (`origin/main`) → `v0.3-mechanics-baseline` etiketiyle işaretlendi ve GitHub'a gönderildi.
- **Tamamlanan Aşama:** G9.4 Collection-Based RNG Arena kodlama aşaması tamamlandı ve kabul edildi.
- **Ertelenen Aşamalar:** G9.5 ve sonraki tüm V0.3 aşamaları, kapsamlı Studio QA, Arena denge değişiklikleri, yeni mekanikler ile UI/mobil/model/animasyon/VFX çalışmaları ertelendi.
- **Bekleyen Doğrulamalar:** Canlı Roblox Studio Play çalışma zamanı doğrulamaları (`TEST_BACKLOG.md` / `QA_COVERAGE_MATRIX.md`) bekliyor (`RuntimeVerificationPending`).
- **Tasarım Süreci:** V0.4 kapsamlı oyun tasarımı revizyonu kullanıcı tarafından hazırlanıyor; yeni uygulama planı henüz onaylanmadı.
- **Korunan Varlıklar & Güvenlik:** Mevcut oyun kaynak kodu (`src/`), teknik bulgular (`TECHNICAL_FINDINGS.md`), test paketleri (`StudioTestSuite.luau` / `TEST_BACKLOG.md`) ve denge backlog'u (`BALANCE_BACKLOG.md`) değiştirilmeden korundu; tüm üretim güvenlik bayrakları (`8/8` + `ALLOW_DEPLETABLE`) kapalı (`false`) tutuldu.

---

## 37. V0.5 R1 Kapanışı, R2.0 Bootstrap & R2.1 CombatService Modülerleştirmesi (`development/v0.5`, 2026-12-09)

- **Aktif Dal & Referanslar:** `development/v0.5` (`main` = `7212bc7` ve `v0.3-mechanics-baseline` = `24797e1` korunmaktadır).
- **R1 Kapanışı (`20ffe1e`):** V0.5 tasarım doküman paketi (`docs/v0.5/*`, 10 dosya) ve 4 R1 teknik denetim raporu (`docs/R1_*.md`, `docs/R2_R3_IMPLEMENTATION_PLAN.md`) eklendi.
- **R2.0 (`9f30266`):** `Bootstrap.server.luau` (`2.312 → 536` satır) davranış değiştirmeden `RemoteRegistry.luau`, `StatePayloadBuilder.luau`, `RemoteRouter.luau` ve `LegacyStudioTests.luau` modüllerine ayrıldı; `tools/static_audit.py` kuruldu (`0` diff).
- **R2.1 (`CombatService` Modülerleştirmesi):** `CombatService.luau` (`3.260 → 505` satır) tek otoriteli paylaşılan `state` tablosu ve tek `RunService.Heartbeat:Connect(stepCombat)` döngüsü sahibi koordinatör cephesine indirildi; 5 alt modüle bölündü:
  - `Services/Combat/AttackResolver.luau` (`233` satır): Ranged LoS, Raycast dışlama filtresi, deterministik AoE ikincil hedef seçimi (`1e-4` bağ-bozma) ve `ApplyAreaDamage`.
  - `Services/Combat/EnemyAI.luau` (`775` satır): Dünya düşman başlatma, yönetilen/test mobları, `DamageMob`, `FindNearestAliveMob`, `StepMobs`, `StepCampThreats`.
  - `Services/Combat/GuardManager.luau` (`479` satır): Kamp/bölge muhafızı atama, `F03` fiziksel yarıçap + güvenli-plot kontrolü ve karşılıklı dışlama.
  - `Services/Combat/SoldierCombat.luau` (`1.627` satır): Asker yaşam döngüsü, hareket, birleşik WorldBoss `F02`/`F07` tek `attackTimer` adımı, Mob/EnemyCamp savaşı, RTS komutları, `DismissSoldier` (`G9.3-C`) ve `GetValidatedDuelSoldierSnapshot` (`G8.2`/`G9.4`).
  - `Services/Combat/TowerCombat.luau` (`138` satır): `ClearTowerState`, `ClearPlayerTowers`, `StepTowers` (`7.2` parapet LoS, `0.25` boşta geri çekilme).
- **Doğrulama Ayrımı (R2.1):**
  - **Statik Doğrulandı:** `tools/static_audit.py --compare r21_before.json` → `0` fark (`52/52` public API & parametre imzası, `14` dış çağıran / `0` çözülmemiş çağrı, `1` Heartbeat, `0` ters `require`, `0` döngü, `0` alt modül state kopyası, `9/9` savaş sabiti, `9/9` prod güvenlik bayrağı `false`, `65` Remote, `Rojo build exit=0`); `luau-lsp 1.70.1` (`--platform=roblox`, ASCII kopya üzerinden) tüm 6 Combat dosyasında **`0`** gerçek sözdizimi/tip hatası (`460` eksik Roblox global tanım uyarısı hariç).
  - **Gerçek Luau VM ile Çalıştırıldı (`lune 0.10.5`):** `@lune/luau` `luau.compile` tüm `6/6` Combat dosyasında PASS (`43/45` tüm repo; 2 mevcut R2.1-dışı dosya fail — bkz. `R2.1-F04`/`R2.1-F05`); gerçek `AttackResolver`, `GuardManager`, `TowerCombat`, `SoldierCombat`, `EnemyAI` modüllerini yükleyen standalone Lune birim testleri **`64/64` PASS**.
  - **Çalışma Zamanı Doğrulaması Bekliyor (`RuntimeVerificationPending`):** Roblox Studio Play, canlı `workspace:Raycast` LoS, 3D model/pathing, `RunM3VerifySuite`/`RunG8VerifySuite`/`RunG9VerifySuite` ve çok oyunculu testler [TEST_BACKLOG.md](TEST_BACKLOG.md)'de kayıtlıdır.
- **Yeni Gözlemlenen Bulgular (R2.1 sırasında sessizce düzeltilmedi):**
  - `R2.1-F01` (Düşük): `RemoveTestMob` (`EnemyAI.luau`) `mob.model:Destroy()` ve `mobs[mobId] = nil` yaparken `mob.alive = false` atamaz (`RemoveManagedMob` atar).
  - `R2.1-F02` (Düşük): `AttackCamp` (`SoldierCombat.luau`) `frozenUsers` kontrolü yapmaz (Remote yolu `requireSession` ile engellidir; doğrudan sunucu çağrısında açık).
  - `R2.1-F03` (Bilgi): Orijinal `CombatService.luau:1044–1046` yerel `findGuardThreat` sarıcısı hiçbir yerde çağrılmıyordu; `GuardManager.luau` aktarımında ölü yerel kod olarak kaldırıldı (public API değil).
  - `R2.1-F04` (**Kritik — R2.1 dışı mevcut V0.3 kodu**): `WorldBossService.luau:632` noktalı virgülsüz `(rem :: any)[key] -= granted` satırı gerçek Luau derleyicisinde (`@lune/luau`) `Ambiguous syntax` derleme hatası verir.
  - `R2.1-F05` (**Kritik — R2.1 dışı mevcut V0.3 kodu, R2.3 için engelleyici**): `HUDController.client.luau:1680` tek chunk'ta >200 yerel değişken nedeniyle gerçek Luau derleyicisinde `Out of local registers ... exceeded limit 200` hatası verir.
- **Sıradaki Aşama:** Onaylı `R2_R3_IMPLEMENTATION_PLAN.md` sıralamasına göre `R2.2` (`HUDController`) → `R2.3` (`PlayerStateService`) uygulanacaktır.

---

## 38. V0.5 R2.1.1 Kapanışı & R2.2 `HUDController` Modülerleştirmesi (`development/v0.5`, 2026-12-09)

- **R2.1.1 (`98e0980`):**
  - `R2.1-F04` (`WorldBossService.luau:632`) `(rem :: any)[key] -= granted` sözdizimi belirsizliği açık yerel `local remAny: any = rem` ile ödül/oran/yuvarlama mantığı değiştirilmeden giderildi.
  - `tools/compile_all_luau.luau`, `tests/offline/combat_unit_tests.luau` (`64` assertion), `tests/offline/worldboss_reward_tests.luau` (`13` assertion) ve `tests/offline/README.md` sürüm kontrolüne alındı (sabit mutlak Windows yolu yok; gerçek üretim modüllerini yükler).
- **R2.2 (`HUDController` Modülerleştirmesi):**
  - `HUDController.client.luau` (`3.548 → 303` satır) tek yetkili istemci koordinatörü, tek paylaşılan `state` tablosu sahibi, tek Remote/Bindable kayıt noktası ve tek `OnClientEvent` (`PlotAssigned`, `StateUpdated`, `LeaderboardUpdated`, `TowerShot`) bağlayıcısı olarak bırakıldı; 5 alt modüle bölündü:
    - `StarterPlayerScripts/HUD/TopBarModule.luau` (`373` satır)
    - `StarterPlayerScripts/HUD/BuildCampTowerPanels.luau` (`1.019` satır)
    - `StarterPlayerScripts/HUD/WorkerArmyPanels.luau` (`797` satır)
    - `StarterPlayerScripts/HUD/KingEncounterTradePanels.luau` (`705` satır)
    - `StarterPlayerScripts/HUD/MergeWorldRngPanels.luau` (`792` satır)
  - **`R2.1-F05` Çözüldü:** 200 yerel register sınırı hatası (`HUDController.client.luau:1680`) global değişken hilesi olmadan doğal modül/fonksiyon sınırlarıyla çözüldü.
  - **Yeni Gözlem (`R2.2-F01`):** Eski monolitte `local currentState` (`L2345`), `local rngPanel` (`L797`) ve `local compPanel` (`L989`) kendilerini kullanan bazı erken kapanışlardan (`equipBtn`, `rollEquipBtn`, `sellBtn`/`buyBtn`, `prodStartBtn`, `refreshCampPanel`, `dismissSoldierBtn`, `startMergeBtn`) sonra tanımlanmıştı; tek yetkili `ctx.state` ve geç bağlanan `ctx.panels` ile bu ileri-referans hatası mimari olarak ortadan kalktı.
- **Doğrulama Sonuçları:**
  - **Gerçek Luau Bayt-Kod Derlemesi (`lune 0.10.5`, `tools/compile_all_luau.luau`):** **`50 / 50` PASS, `0` FAIL** (tüm repo sıfır derleme hatası).
  - **Gerçek Lune Offline Birim Testleri:** Combat `64/64` PASS · WorldBoss ödül `13/13` PASS · HUD saf yardımcı `11/11` PASS (toplam `88/88` PASS).
  - **Statik Denetim & Rojo (`tools/static_audit.py --compare r22_before.json`):** `Rojo build exit=0`, `50` dosya / `209` require kenarı / `0` döngü, `0` mükerrer fonksiyon, `9/9` güvenlik bayrağı `false`, `HUD remotes=44` (`0` çözülmemiş), `4` `OnClientEvent` (`0` alt modül dinleyicisi), `0` `RenderStepped`/`Heartbeat` döngüsü, `113/113` adlandırılmış öğe, `86` `.Activated`, `8/8` BindableEvent, `0` ters `require`, `0` alt modül state kopyası, **`Baseline comparison diffs=0`**.
  - **Çalışma Zamanı Doğrulaması Bekliyor (`RuntimeVerificationPending`):** Roblox Studio Play, manuel UI, mobil düzen ve çok oyunculu görsel testler [TEST_BACKLOG.md](TEST_BACKLOG.md) dosyasına işlendi.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R2.3 (`PlayerStateService` iç modül ayrımı, Schema v7 değişmeden)**. R2.3, R3, Schema v8, F05 ve R1-F01 henüz başlatılmadı.

---

## 39. V0.5 R2.3 `PlayerStateService` Modülerleştirmesi & Faz R2 Çıkış Kapısı (`development/v0.5`, 2026-12-09)

- **R2.3 (`PlayerStateService` Modülerleştirmesi — `SCHEMA_VERSION = 7` korundu):**
  - `PlayerStateService.luau` (`1.903 → 919` satır) tek yetkili mutable `state` sahibi, `58/58` public API cephesi ve bellek-içi ilerleme/çağ koordinatörü olarak bırakıldı (`EvaluateNextAge`, `TryAdvanceAge`, `AddPlayerXP`, `RecordDuelResult`, `RecordArenaResult`, ödül/düello/encounter yardımcıları atomikliği ve çoklu servis koordinasyonunu korumak için koordinatörde tutuldu).
  - 4 alt modül `src/ServerScriptService/Services/Persistence/` altına ayrıldı (`0` ters `require`, `0` döngü, `0` alt modül state kopyası):
    - `ProfileSanitizer.luau` (`301` satır): varsayılan profil, sanitizasyon, dedup halkaları (`12`/`32`/`32`), `DeepCopy`, payload inşası (`F10` kapsamı değiştirilmeden korundu).
    - `SchemaMigrations.luau` (`135` satır): `SCHEMA_VERSION = 7`, `v1 → v7` migrasyon zinciri ve gelecek sürüm (`v > 7`) reddi.
    - `OfflineCalculator.luau` (`71` satır): `15 sn` alt eşik, `MAX_SECONDS`, `EFFICIENCY`, `ALLOW_DEPLETABLE = false` filtresi, tekrar ödül koruması ve sıfır çevrimdışı Altın.
    - `SessionLockStore.luau` (`691` satır): `IdleKingdoms_Studio_V1` / `IdleKingdoms_V1`, `player_<userId>`, `SESSION_LOCK_TTL = 180`, 5 `UpdateAsync` işlem sınırı (`LoadPlayer`, `ReleaseSessionLockOnly`, `SavePlayer`, `CommitCivilizationTransition`, `VerifyAuthoritativeRecord`), `SyncFromAuthoritativeRecord`, 7 fault-injection kancası ve test oturumu izolasyonu (`R1-F01` kasıtlı olarak düzeltilmedi, R3.0 için korundu).
- **R2.3 Doğrulama Sonuçları:**
  - **Tüm Repo Luau Bayt-Kod Derlemesi (`lune 0.10.5`, `tools/compile_all_luau.luau`):** `src/` **`54/54` PASS** (`DISK_SRC_LUAU_COUNT = 54`, `0` atlanan, `0` hata); `tests/` **`4/4` PASS**.
  - **Offline Regresyon Testleri (`147/147` PASS):** Önceki `88/88` korundu (`combat 64/64`, `worldboss 13/13`, `hud 11/11`) + yeni [persistence_unit_tests.luau](../tests/offline/persistence_unit_tests.luau) **`59/59` PASS** (`3cbf812` diferansiyel karşılaştırma + in-memory DataStore adaptörü + açık `KNOWN_BUG_FIXTURE [R1-F01]` takipçisi; in-memory adaptör gerçek Roblox DataStore garantisi değildir).
  - **Statik Denetim & Rojo (`tools/static_audit.py --compare r23_before.json`):** `Rojo build exit=0`, `54` dosya / `213` require kenarı / `0` döngü, `0` mükerrer fonksiyon, `65` Remote / `61` handler, `9/9` güvenlik bayrağı `false`, `PlayerStateService API=58` (`0` çözülmemiş çağrı), `5` `UpdateAsync`, `7` fault ID, `12/12` persistence değişmezi, **`Baseline comparison diffs=0`**.
- **Faz R2 Toplu Çıkış Kapısı (`R2.0`–`R2.3`):**
  - **Offline / Statik Kapı: PASS** — 4 monolit (`Bootstrap 2.312→536`, `CombatService 3.260→505`, `HUDController 3.548→303`, `PlayerStateService 1.903→919`) davranış koruyucu modülerleştirildi; `54/54` gerçek Luau derlemesi PASS (`R2.1-F04` ve `R2.1-F05` çözüldü); `147/147` kalıcı offline Lune testi PASS; `0` döngü, `0` duplicate, `65` Remote, `SCHEMA_VERSION = 7`, `9/9` güvenlik bayrağı `false`; açık teknik bulgular (`R1-F01`, `F05`, `F10`, `R2.1-F01`, `R2.1-F02`, `R2.2-F01`) kaybolmadan korundu.
  - **Canlı Çalışma Zamanı Kapısı: `RuntimeVerificationPending`** — Roblox Studio Play, gerçek izole DataStore (`IdleKingdoms_Studio_V1`), `workspace:Raycast`, manuel UI/mobil ve çok oyunculu testler [TEST_BACKLOG.md](TEST_BACKLOG.md) dosyasında beklemektedir.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R3.0 (`R1-F01` & `F10` kalıcılık onarımları + tek profil sözleşmesi + v1–v7 fixture kilidi)**. R3.0 ve Schema v8 henüz başlatılmadı.

---

## 40. V0.5 R3.0 Profil Güvenliği, `R1-F01` / `F10` Onarımı ve Schema v1–v7 Fixture Kilidi (`development/v0.5`, 2026-12-09)

- **Kapsam & Korunan Sınırlar:** `SCHEMA_VERSION = 7` korundu; Schema v8, yeni V0.5 oyun mekanikleri (Merge/Age/IronOre/Keep→Irk/4-çağ koleksiyon), `F05` kalıcı ödül defteri/`ProcessReceipt`, cross-server fencing, `R2.1-F01`/`R2.1-F02` ve üretim güvenlik bayrakları (`9/9 false`) değiştirilmedi.
- **Tek Otoriteli `PersistentProfile` Sözleşmesi & `R1-F01` Kök Onarımı:**
  - `ProfileSanitizer.luau` (`301 → 393` satır) üzerinde tek kaynaklı `BuildDefaultPersistentProfile`, `CloneAndSanitizePersistentProfile`, `BuildPersistentProfilePayload`, `EnsureProfileDefaults`, `GetStarterCollection`, `DefaultRNGData` ve `SanitizeRNGData` sözleşmesi kuruldu.
  - `SessionLockStore.luau` (`691 → 641` satır: `LoadPlayer` `Loaded`/`NewPlayer` dalları, `CommitCivilizationTransition`, `SyncFromAuthoritativeRecord`) ve `PlayerStateService.luau` (`919 → 876` satır: `AddPlayerXP`, `GetPersistentProfile`, `SnapshotPersistentProfile`, `RestorePersistentProfileSnapshot`, `buildPersistentProfilePayload`) içindeki tüm mükerrer el yazımı profil kopyalama/varsayılan blokları kaldırılarak tek sözleşmeye bağlandı.
  - **`R1-F01` Onarıldı (Offline / In-Memory Doğrulandı · Canlı Studio/DataStore `RuntimeVerificationPending`):** `CommitCivilizationTransition` sonrası RAM projeksiyonu artık `duelStats`, `arenaStats` ve `recentDuelIds` dahil 11 RAM profil alanının tamamını DataStore `profPayload` ile birebir ve paylaşımsız derin kopya olarak korur (`Merge`/`NewWorld` sonrası sonraki `SavePlayer` veya reload ile `0`'lama ortadan kalktı). `RNGService` canlı çalışma zamanı RNG sahibi olarak korundu.
- **`F10` Başlangıç Koleksiyonu Tek Kaynak Onarımı (Offline Doğrulandı · Canlı Studio `RuntimeVerificationPending`):**
  - `ContentCatalog.GetStarterCollection()` eklendi (tam 14 başlangıç öğesi: 5 temel + 4 `SOLDIER_VARIANTS` `isDefault` + 5 `BUILDING_VARIANTS` `isDefault`; `StandardArcher`, `StandardMage`, `StandardArcherTower`, `StandardMageTower` dahil).
  - `RNGService.InitPlayer`, `ProfileSanitizer.DefaultRNGData` ve `ProfileSanitizer.SanitizeRNGData`/`EnsureProfileDefaults` aynı 14 öğelik kaynağa birleştirildi; başlangıç dışı Common açmaz, nadir/eski/bilinmeyen ID'leri silmez, geçerli sahip olunan aktif seçimleri & shard'ları korur ve idempotent çalışır.
- **Schema v1–v7 Sentetik Fixture Kilit Kütüphanesi:**
  - [schema_v1_v7_fixtures.luau](../tests/offline/fixtures/schema_v1_v7_fixtures.luau) (13 sentetik v1–v7, G9.4 Arena, tam RNG, Age 3 `IronOre`/`IronSmelter`/`OutputPending`, eksik F10, bozuk/eksik alan ve `v99` gelecek sürüm fixture'ı) ve [schema_v1_v7_fixture_tests.luau](../tests/offline/schema_v1_v7_fixture_tests.luau) (`111/111` PASS) eklendi.
- **R3.0 Doğrulama Sonuçları:**
  - **Tüm Repo Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`54/54` PASS** (`0` hata), `tests/` **`6/6` PASS** (`0` hata).
  - **Kalıcı Offline Lune Regresyon Testleri (`411/411` PASS — `0` `KNOWN_BUG_TRACKER`):** `combat_unit_tests` `64/64` + `worldboss_reward_tests` `13/13` + `hud_helpers_tests` `11/11` + `persistence_unit_tests` `212/212` (`R1-F01` 10 senaryo + `F10` 9 senaryo + gerçek `RNGService` eşliği) + `schema_v1_v7_fixture_tests` `111/111`.
  - **Statik Denetim & Rojo (`tools/static_audit.py --compare r23_after.json`):** `Rojo build exit=0`, `54` dosya / `213` require kenarı / `0` döngü, `0` mükerrer fonksiyon, `65` Remote / `61` handler, `58` PlayerStateService API (`0` çözülmemiş), `5` `UpdateAsync`, `7` fault ID, `9/9` güvenlik bayrağı `false`, **`Baseline comparison diffs=0`**.
  - **Canlı Çalışma Zamanı Kapısı (`RuntimeVerificationPending`):** Gerçek Roblox Studio Play, izole gerçek DataStore (`IdleKingdoms_Studio_V1`) üzerinde `R1-F01`/`F10`/v1–v7 reload ve önceki tüm canlı testler [TEST_BACKLOG.md](TEST_BACKLOG.md) dosyasında beklemektedir.
- **Sıradaki Aşama:** **R3.1 (Schema v8 veri sözleşmesi)** için `U02` (eski kayıt dönüşümü: Age→Kale, Age 3 legacy demir entitlement, IronOre/IronSmelter/productionJobs/skill iadesi, `Standard`/`Economy`/`Military` Keep→Irk eşlemesi, BattleTower), `U03` (Merge davranışı: bekleyen ödül/iksir/eğitim-inşaat kuyruğu/görev önceliği) ve `U05` (bekleyen ödül kotası, süre aşımı yok, kısmi teslim, ayrı ücretli kanal) kararları kullanıcı onayı için beklendi.

---

## 41. V0.5 R3.1 `Schema v8` Veri Sözleşmesi ve Onaylanan `U02/U03/U05` Politikaları (`development/v0.5`, 2026-12-13)

- **Aktif Şema İzolasyonu (Kritik Kapı):** `SchemaMigrations.SCHEMA_VERSION = 7` **aktif kayıt formatı olarak korundu**; `SchemaV8.luau` (`SCHEMA_VERSION = 8`) yalnızca saf sözleşme/doğrulama/normalizasyon/boyut modülü olarak eklendi ve `src/` içindeki hiçbir çalışma zamanı servisi tarafından `require` edilmez. v7 `MigrateSave` bir v8 kaydını (`v8 > v7`) reddeder ve üzerine yazmaz; `9/9` güvenlik bayrağı `false` kalır.
- **Onaylanan 13 `U02/U03/U05` Politikası:** [MIGRATION_POLICY.md](v0.5/MIGRATION_POLICY.md), [SCHEMA_V8_SPECIFICATION.md](v0.5/SCHEMA_V8_SPECIFICATION.md), [DATA_MIGRATION_PLAN.md](v0.5/DATA_MIGRATION_PLAN.md), [DESIGN_DECISIONS.md](v0.5/DESIGN_DECISIONS.md) ve [DEFERRED_FEATURES.md](v0.5/DEFERRED_FEATURES.md) dosyalarına işlendi (gerçek V0.3 Keep kimlikleri: `Standard → İnsan`, `Economy → Cüce`, `Military → Ork`, stage 1). Onaylanmayan sayısal denge parametreleri (`U01`, `U04`, `U06–U27`) açık tutulmaya devam eder.
- **Yeni İzole Modül & `R3.1-H` Teknik Borç Kapanışı:**
  - [SchemaV8.luau](../src/ServerScriptService/Services/Persistence/SchemaV8.luau): 4 bölümlü (`profile`, `kingdom`, `operations`, `legacyMeta`), bekleyen ödül 4-kategori / 50-kota / ayrı-paid-kanal / karışık-`SplitOnMerge` sözleşmesi, `CreateDefaultRecord`, `ValidateRecord`, `NormalizeRecord` (kayıplı sanitizasyon öncesi karantina, idempotent, rastgele ID üretmez, bozuk kaydı sıfırlamaz, geçerli yüksek legacy değerlerini kırpmaz), `CloneRecord`, `GetSchemaVersion`, `ClassifyRecordVersion`, `EstimateSerializedSize`.
  - **`R3.1-H`:** `Config.RNG.GetStarterCollection = ContentCatalog.GetStarterCollection` eklendi; `ProfileSanitizer.luau` içindeki mükerrer `BASE_STARTER_IDS` / `FALLBACK_DEFAULT_VARIANT_IDS` kaldırıldı; `SchemaV8.luau` üçüncü sabit liste oluşturmaz.
- **R3.1 Doğrulama Sonuçları:**
  - **Tüm Repo Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`55/55` PASS** (`0` hata), `tests/` **`7/7` PASS** (`0` hata).
  - **Kalıcı Offline Lune Testleri (`546/546` PASS):** Önceki **`411/411`** korundu (`combat 64`, `worldboss 13`, `hud 11`, `persistence 212`, `v1–v7 fixtures 111`) + yeni [schema_v8_contract_tests.luau](../tests/offline/schema_v8_contract_tests.luau) (25 senaryo / **`135/135` PASS** — sözleşme testidir; uygulanmamış V0.5 mekaniklerini sertifikalamaz).
  - **Ölçülen JSON-Eşdeğeri Boyutlar:** Varsayılan yeni oyuncu `2.341 B` · Orta ilerleme `7.672 B` · Yoğun (50 normal + 6 paid + 50 receipt + 2 KiB karantina) `29.394 B` (uyarı `256 KiB`, DataStore tavanı `4 MiB`).
  - **Statik Denetim & Rojo (`tools/static_audit.py --compare r30_after.json`):** `Rojo build exit=0`, `55` dosya / `213` require kenarı / `0` döngü, `0` duplicate, `65` Remote / `61` handler, `58` PlayerStateService API, `5` `UpdateAsync`, `7` fault ID, `9/9` güvenlik bayrağı `false`, `Schema v8 isolation=True` (`active_v7=True`, `runtime_importers=0`, `datastore_calls=0`, `starter_dups_removed=True`), **`Baseline comparison diffs=0`**.
  - **Canlı Çalışma Zamanı Kapısı (`RuntimeVerificationPending`):** Gerçek Roblox Studio Play ve gerçek DataStore testleri çalıştırılmadı.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R3.2 (`v1..v7 → v8` deterministik & idempotent migrasyon motoru + dry-run manifestosu)**.

---

## 42. V0.5 R3.1.1 Güvenlik Kapanışı (`R3.1-F01..F04`) & R3.2 Deterministik Migrasyon Motoru (`development/v0.5`, 2026-12-13)

- **R3.1.1 Güvenlik Kapanışı (Commit #1: `9130e40`):**
  - **`R3.1-F01`:** `SchemaV8.quarantineField` karantina taşmasında artık sessiz kesme yapmaz (`QuarantineLimitExceeded` + `diag.blockedFields`, orijinal kayıt değişmez); farklı içerikli anahtar çakışması reddedilir (`QuarantineKeyCollision`); `truncated = true` kayıtlar kayıpsız olarak doğrulanamaz (`QUARANTINE_PREVIOUSLY_TRUNCATED`).
  - **`R3.1-F02`:** `SchemaV8.NormalizeRecord` eksik zorunlu bölüm veya kritik alanlarda fail-closed döner (`MissingMandatorySection` / `MissingCriticalField` / `CorruptField`); bozuk kayıt sıfır oyuncuya çevrilmez.
  - **`R3.1-F03`:** 17 iç içe alt tabloda bilinmeyen anahtarlar yeniden kurulum öncesinde kayıpsız karantinaya alınır (`captureUnknownSubkeys`).
  - **`R3.1-F04`:** `validatePendingRewardEntry` `remaining` içinde `items`'ta bulunmayan hakları (`REMAINING_UNDECLARED_GRANT`), `collectionIds`/`entitlements` aşımını, `normal`/`paid` çapraz mükerrer `rewardId`'yi (`DUPLICATE_REWARD_ID`) ve uyumsuz `deliveryState`'i reddeder; `ProtectedMigrationCompensation` 50 normal özel ödül kotasından muaftır.
  - `schema_v8_contract_tests.luau`: `135 → 165` assertion (**`165/165` PASS**; hatalı `23_quarantine_soft_limit_truncates_safely` beklentisi fail-closed beklentisine dönüştürüldü).
- **R3.2 Deterministik `v1..v7 → v8` Migrasyon Motoru (Commit #2 — Aktif Şema Hâlâ v7):**
  - [SchemaV8Migration.luau](../src/ServerScriptService/Services/Persistence/SchemaV8Migration.luau): `MigrateToV8`, `BuildMigrationManifest`, `ValidateMigrationResult`, `ComputeCanonicalChecksum` (sıfır `require`, sıfır DataStore, sıfır `os.time`/`GenerateGUID`, sıfır girdi mutasyonu).
  - Tüm onaylı `U02/U03/U05` dönüşümleri uygulandı: `Age 1→1 / 2→3 / 3→5` + Age 3 `ironAccessFromAge3` (`mergeCount` artmaz), `IronOre` `ceil(n/3)` (`0` Odun kesintisi), `IronSmelter` `120W/100S/50G` iade, `ProductionService` array + fixture map üretimleri (`WaitingForInputs`/`Processing`/`Paused`/`OutputPending`/`Completed` + aynı `jobId` farklı `jobSeq` + önceden teslim edilmiş çıktı reddi), `SmeltingEfficiency Lv.1..5` (`750S+75I+600G`) ve `SmelterCapacity Lv.1..2` (`300W+300S+30I`) gerçek `SkillService.GetCost` eşleşmesi, `Standard→İnsan / Economy→Cüce / Military→Ork` stage 1 migrasyon hakkı (`activeRaceId = nil`), BattleTower 1:1 hedef (`equivalenceVerifiedInR16 = false`), NPC/bina/şablon koruma & dış hedef `SuspendedExternal`, gerçek hesaplanan `unaccountedLossCount`.
  - **Offline Dry-Run (`tools/migrate_v8_dryrun.luau`):** `total=13`, `migrated_ok=10` (tümünde `loss=0`, `idem=PASS`), `expected_rejected=3` (`corrupt_non_table`, `v7_corrupt_and_missing_fields`, `v99_unsupported_future`), `unexpected_failures=0`.
  - **Doğrulama Sonuçları:** `src/` **`56/56` PASS**, `tests/` **`8/8` PASS**, `tools/` **`2/2` PASS** · Kalıcı offline Lune testleri **`690/690` PASS** (`combat 64`, `worldboss 13`, `hud 11`, `persistence 212`, `v1–v7 fixtures 111`, `schema_v8_contract 165`, `schema_v8_migration 114`) · `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, `Schema v8 + Migration isolation=True` (`active_v7=True`, `runtime_importers=0`, `datastore_calls=0`, `nondet_mig=0`), **`Baseline comparison diffs=0`**.
- **R3.2.1 Migrasyon Güvenilirliği Kapanışı (`R3.2-F01..F04`, 2026-12-13):**
  - **`R3.2-F01`:** Özyinelemeli yaprak-yol muhasebesi (`collectAllLeafPaths`), çakışmasız kaçışlı yol kodlaması (`%25`/`%2E`/`%5B`/`%5D`) ve bütün alt ağaç `deepEquals` kanıtı eklendi.
  - **`R3.2-F02`:** Asker `autoEnabled` (`true`/`false`) ve işçi `targetResourceId` korundu; geçersiz bina/asker tanımları (`InvalidBuildingDefinition`/`InvalidSoldierType`) ve seyrek/karışık diziler (`validateDenseArray`) fail-closed reddedildi; bina/işçi/asker bilinmeyen alt alanları kayıpsız karantinaya alındı.
  - **`R3.2-F03`:** Geçerli `ProfileOnlyV7` (`SessionLockStore` NewPlayer) ile eksik/bozuk v7 kayıt (`MissingMandatoryProfile`/`IncompleteOrCorruptProfile`/`MissingCriticalResources`) ayrıldı; bilinmeyen tarif ve belirsiz/çakışan üretim işleri (`UnknownProductionRecipe`, `AmbiguousConsumedInputs`, `AmbiguousProductionDelivery`, `ConflictingProductionJobId`) migrasyonu bloke eder.
  - **`R3.2-F04`:** `ValidateMigrationResult` kaynak ve hedef kayıt üzerinden 12 kritik değişmezi bağımsız doğrular (hedef değiştirilip checksum yeniden hesaplansa dahi yakalar; FNV-1a checksum kriptografik garanti değildir).
  - **Doğrulama:** `713/713` offline Lune assertion PASS (`schema_v8_migration_tests` `137/137`), `56/56` src + `8/8` tests + `2/2` tools derleme PASS, dry-run `10/13` migrated + `3/13` rejected, `Rojo build exit=0`, `Baseline comparison diffs=0`, `9/9` güvenlik bayrağı `false`, aktif şema hâlâ v7.

---

## 43. V0.5 R3.3 İzole `DurableSettlement` Çekirdeği & Dayanıklı İşlem Güvenliği (`development/v0.5`, 2026-12-13)

- **Aktif Şema İzolasyonu & `R3.3-F01` Koruması:** `SchemaMigrations.SCHEMA_VERSION = 7` **aktif kayıt formatı olarak korundu**; `DurableSettlement.luau` aktif v7 runtime servisleri tarafından `require` edilmez (`runtime_importers = 0`, `MarketplaceService.ProcessReceipt` bağlantısı `0`). Ek olarak v7 `SessionLockStore.SavePlayer` ve `ReleaseSessionLockOnly` fonksiyonlarına `oldData.schemaVersion > SCHEMA_VERSION` gelecek-şema ezme koruması (`R3.3-F01`) eklendi (`5/5` aktif v7 `UpdateAsync` korunur, v8 yazımı yapılmaz).
- **Yeni İzole Modül & Sözleşme:**
  - [DurableSettlement.luau](../src/ServerScriptService/Services/Persistence/DurableSettlement.luau): Global kilitsiz per-player `MutationCoordinator` (11+ işlem türü, re-entrancy koruması, `Unknown` dondurma kapısı, `pcall`/disconnect/`SessionLost` temizliği, test oturumu izolasyonu), tek atomik `UpdateAsync` (`CommitIntent`, `CommitDurableReward`, `CommitDuelResult`, `CommitArenaResult`, `CommitPurchaseReceipt` [yalnızca offline çekirdek], `ClaimPendingReward`, `ReconcileOperation`, `RecoverPendingIntents`, `CompactReceipts`, `CoordinateSaveSnapshot`, `CoordinateMergeTransition`, `ApplyMergePendingRewardPolicy`, Encounter/WorldBoss/Duel-Arena outcome oluşturucuları & çok oyunculu kısmi başarı `SettleMultiPlayerWorldBoss`).
  - [SchemaV8.luau](../src/ServerScriptService/Services/Persistence/SchemaV8.luau): `operations.pendingIntents` ve `operations.receiptRetention` (`200/200/500` cap, epoch arşivleme) eklendi (`R3.1-F03` alt anahtar karantinası ile).
  - [DURABLE_SETTLEMENT_SPECIFICATION.md](v0.5/DURABLE_SETTLEMENT_SPECIFICATION.md): F05 `W1–W6` pencereleri, sonuç sözleşmesi, receipt defteri ve dürüstlük sınırı belgelendi.
- **R3.3 Doğrulama Sonuçları (Offline / In-Memory — Canlı DataStore Değildir):**
  - **Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`57/57` PASS**, `tests/` **`9/9` PASS**, `tools/` **`2/2` PASS**.
  - **Kalıcı Offline Lune Testleri (`798/798` PASS):** Önceki **`713/713`** korundu + yeni [durable_settlement_tests.luau](../tests/offline/durable_settlement_tests.luau) (32 senaryo / **`85/85` PASS**; ağır defter benchmark: `350` commit [`200` reward + `100` duel + `50` purchase] = `76.075 B`, `256 KiB` uyarı eşiğinin altında, `SchemaV8.ValidateRecord` PASS).
  - **Statik Denetim & Rojo (`tools/static_audit.py --compare r30_after.json`):** `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, izole v8 `ds_defined=True`, `ds_update_async=1`, `ds_forbidden=0`, `runtime_importers=0`, **`Baseline comparison diffs=0`**.
  - **Açık Sınır:** `F05` W6 (olay tamamlama → ilk DataStore yazımı öncesi ani çökme) tek-anahtarlı DataStore sınırı nedeniyle açık kalır; gerçek Roblox Studio & izole DataStore doğrulaması `RuntimeVerificationPending` olarak [TEST_BACKLOG.md](TEST_BACKLOG.md) dosyasında bekler.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R3.4 (Cross-Server Session Fence, 5 dk Rejoin kontratı ve R3 kabul paketi)**. R3.4 ve R4 henüz başlatılmadı.

---

## 44. V0.5 R3.3.1 `DurableSettlement` Güvenlik Kapanışı (`development/v0.5`, 2026-12-13)

- **Kapsam (A–E Güvenlik Sertleştirmeleri):**
  - **A (Intent & Çapraz Defter Güvenliği):** `CommitIntent` yalnızca kurtarılabilir 4 türü (`DurableReward`, `DuelResult`, `ArenaResult`, `PurchaseReceipt`) doğrulanmış `immutableOutcome` ile kabul eder; tüm `Commit*` yolları çapraz defter `operationId` çakışmasını (`OperationIdLedgerCollision`), mevcut intent eşleşmesini (`IntentContentMismatch`, intent'i silmeden reddeder) ve intent kapasite rezervasyonunu zorlar.
  - **B (Sıkıştırma Devre Dışı & Epoch Koruması):** `CompactReceipts` güvenli harici arşiv olmadan devre dışı bırakıldı (`ReceiptCompactionDisabled`, `0` silme, `0` epoch ilerlemesi); aktif arşiv sınırı bulunan kayıtlarda `epoch == nil` (`EpochRequiredWhenArchiveActive`) ve `epoch <= archivedEpoch` reddedilir. Uzun vadeli receipt retention `R3.3.1-TD01` olarak teknik borç kaydedildi.
  - **C (`Unknown` & Önbellek Atlayan Uzlaştırma + RAM Kapısı):** Kelime bazlı hata düşürme kaldırıldı (belirsiz tüm adaptör hataları fail-closed `Unknown`). `ReconcileOperation` ve `RecoverPendingIntents` salt-okunur `UpdateAsync` (`return nil`) ile önbellek atlayan okuma yapar; stale/eksik okumada ve `applyRamSync` başarısız/eksikken `Unknown` kapısı kilitli kalır (`CompleteRamReconciliation` kapısı eklendi).
  - **D (Zorunlu Fencing & Snapshot İzin Listesi):** Tüm yetkili mutasyonlarda `expectedSessionId`, tam-eşit `expectedRevision` (eski ve gelecek revision reddi + çakışma metadatası), `expectedGeneration` ve `now <= sessionLockExpiresAt` zorunlu hale getirildi. `CoordinateSaveSnapshot` açık alan izin listesine (`ALLOWED_SNAPSHOT_KINGDOM_KEYS`) ve `operations.lastSaveOperationId` kaydına geçirildi.
  - **E (PendingReward & Merge Güvenliği):** `SchemaV8.ClassifyPendingReward` eşliği eklendi; karma ödüller otomatik `SplitOnMerge` alır, Merge'de orijinal `items` korunarak yalnız `remaining.resources` sıfırlanır (`partialDelivery.mergeResetResources`), çözülmemiş `pendingIntents` varken Merge engellenir (`PendingIntentsMustBeSettledBeforeMerge`), `ClaimPendingReward` `storageCaps` destekler ve ledger doluyken önceden kazanılmış hakları bloke etmez.
- **Doğrulama Sonuçları (Offline / In-Memory — Canlı DataStore Değildir):**
  - **Derleme:** `src/` **`57/57`**, `tests/` **`9/9`**, `tools/` **`2/2`** PASS.
  - **Offline Lune Testleri:** **`843/843` PASS** (önceki `798` + `45` yeni R3.3.1 assertion; `durable_settlement_tests` `85 → 130/130` PASS).
  - **Dry-Run & Statik Denetim:** `migrate_v8_dryrun` `10/13` migrated + `3/13` expected rejected (`0` unexpected); `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, izole v8 `runtime_importers=0`, `ds_forbidden=0`, **`Baseline comparison diffs=0`**.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R3.4** (Cross-Server Session Fence, 5 dk Rejoin kontratı ve `RunR3VerifySuite`). R3.4 ve R4 henüz başlatılmadı.

---

## 45. V0.5 R3.4 Session Fencing, 5 Dk Rejoin & R3 Kapanışı (`development/v0.5`, 2026-12-13)

- **R3.3.1 Kalan 3 Güvenlik Kusuru Kapatıldı (Offline):**
  - **A1:** `countGrantReceiptsInRewardLedger` ile `PendingRewardClaim` makbuzları `rewardReceiptCap` yeni-grant hesabından ayrıldı; eşleşen kabul edilmiş intent yerleşimi yeni-grant kapısıyla bloke edilmez; `ClaimPendingReward` `pendingIntents[opId]` çakışmasını (`IntentOperationIdCollision`) reddeder.
  - **A2:** `ReconcileOperation` `SavePlayer`/`ExitSave` için `curRev >= expectedPostCommitRevision` kısayolu kaldırıldı; yalnızca `lastSaveOperationId == opId` (`Committed`) veya `curRev == minExpectedRevision` (`NotCommitted`) kabul edilir, aksi halde `SaveOutcomeIndeterminate` ile `Unknown` korunur.
  - **A3:** `ReconcileOperation` `operationKind` zorunlu kılar ve `(userId, opId, sessionId, generation, revision)` bağlamlı tek-kullanımlık `proofToken` üretir; `CompleteRamReconciliation` kanıtsız, uyuşmaz bağlamlı veya tekrarlı çağrıları reddeder.
- **Yeni İzole Modüller & Kabul Paketi:**
  - [SessionFenceRejoin.luau](../src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau): 180sn DataStore oturum kilidi (`AcquireSession`, `RenewSessionLock`, `ReleaseSession`, `ValidateSessionAuthority`, `HandleSessionLost`), 300sn yerel rejoin rezerv defteri (`CreateRejoinRegistry` — `hasWriteAuthority = false`, ≤300sn tekil reattach, >300sn süre aşımı, farklı sunucuda `CrossServerTakeoverInvalidated`) ve uçtan uca izole runtime harness (`CreateIsolatedRuntimeHarness`).
  - [R3StudioVerifySuite.luau](../src/ServerScriptService/Services/R3StudioVerifySuite.luau) + `StudioTestSuite.Run` (`RunR3VerifySuite`): `A02`, `A03`, `A04`, `R1-F01`, `R3.3-F01`, `R3.3.1`, `M11/A29` doğrulamaları (yalnız Studio; izole adaptörle live v7 DataStore'a v8 yazmaz).
  - [SESSION_FENCING_AND_REJOIN_SPEC.md](v0.5/SESSION_FENCING_AND_REJOIN_SPEC.md): Teknik sözleşme belgelendi.
- **R3 Çıkış Kapısı & Doğrulama:**
  - **Derleme:** `src/` **`59/59`**, `tests/` **`10/10`**, `tools/` **`2/2`** PASS.
  - **Offline Lune Testleri:** **`882/882` PASS** (önceki `843` + `14` A1–A3 assertion + `25` `session_fence_rejoin_tests` assertion).
  - **Statik Denetim & Rojo:** `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, `runtime_importers=0`, `studio_only_guarded=True`, `isolated=True`.
  - **A01–A04 Durumu:** `OfflineVerified` · **`RuntimeVerificationPending`** · **`ProductionActivationBlocked`** (`F05 W6`, canlı DataStore doğrulaması, `R3.3.1-TD01`).
- **Sıradaki Aşama:** Kullanıcı onayıyla **R4 (Kale ve Merge sistemi)**. R4 henüz başlatılmadı.

---

## 46. V0.5 R4 Kale İlerlemesi ve Kalıcı Krallık Merge Sistemi (`development/v0.5`, 2026-12-13)

- **Aktif Şema & Güvenlik İzolasyonu:** `SchemaMigrations.SCHEMA_VERSION = 7` **aktif kayıt formatı olarak korundu**; hiçbir aktif v7 servisi veya HUD modülü değiştirilmedi (`runtime_importers = 0`, `9/9` üretim güvenlik bayrağı `false`). Tüm R4 sayısal denge değerleri `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false` olarak işaretlendi (`U01`).
- **Yeni İzole R4 Modülleri & `R3.4-F01` Kapanışı:**
  - [ProgressionConfigV05.luau](../src/ReplicatedStorage/Shared/ProgressionConfigV05.luau): `CONFIG_VERSION = "V0.5-R4-PROVISIONAL-U01"`, `MAX_MERGE = 3` (Merge 4 yok), `MERGE_PROTECTION_SECONDS = 600`, `POST_MERGE_STARTER_WORKERS = 2`, `POST_MERGE_SOLDIERS = 0`, `ASSIGNMENT_REFILL_PRIORITY = { "Food", "Wood", "Stone", "Iron", "OtherSaved" }`, M0–M3 katmanları, Kale Lv.1–20 geçici tablosu, Age'siz `CONTENT_ACCESS` ve 24 dosyalık eski v7 Age bağımlılık haritası.
  - [ProgressionResolver.luau](../src/ServerScriptService/Services/Progression/ProgressionResolver.luau): Eski `age`/`v03Age`/`minAge`/istemci alanlarını yok sayan ortak erişim ve kapasite çözümleyici; M0–M3 sınıf sırası (`Infantry`/`Cavalry`/`Archer`/`Mage`), Merge 1 Demir + `U02 #2` legacy Age 3 Demir hakkı, bina/sur `<= keepLevel`, Kale değiştirilemezliği ve R6-hazır `BuildKeepUpgradeJobRequest`.
  - [KingdomMergeService.luau](../src/ServerScriptService/Services/Progression/KingdomMergeService.luau): R3 `DurableSettlement`/fencing/coordinator üzerinde atomik `StartKeepUpgrade`, `CompleteKeepUpgradeJob`, ortak `BuildMergePreview` & `CommitPersistentMerge` (5 kaynak `0`, 2 başlangıç işçisi / 0 asker, `trainingJobs` iadesiz temizlik, 20 kalıcı bölüm & `U03 #9` bekleyen ödül politikası korunumu, `U03 #12` şablon doldurma, stale NPC generation engeli, R7 `AssignNewlyTrainedNpc` kancası, aynı sunucu dış sahiplik adaptörü, 600sn kalıcı `mergeProtectionUntil`, non-rollback post-commit rebuild ve `BuildProgressionHudSnapshot`).
  - [ProgressionV05PanelHelper.luau](../src/StarterPlayer/StarterPlayerScripts/HUD/ProgressionV05PanelHelper.luau): Sunucu-yetkili snapshot'tan saf istemci biçimlendirme (`0` RemoteEvent, `0` döngü).
  - [SessionFenceRejoin.luau](../src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau): `R3.4-F01` onarıldı (`LoadAndMigratePlayer` intent kurtarma `Unknown`/hata veya RAM sync hatasında fail-closed döner).
  - [R4_KEEP_AND_MERGE_SPEC.md](v0.5/R4_KEEP_AND_MERGE_SPEC.md): Görev A–G sözleşmeleri, U01 karar tablosu ve `A05–A08` kabul matrisi belgelendi.
- **R4 Doğrulama Sonuçları (Offline / Statik — Canlı Studio/DataStore Değildir):**
  - **Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`63/63`**, `tests/` **`11/11`**, `tools/` **`2/2`** PASS.
  - **Kalıcı Offline Lune Testleri (`965/965` PASS):** Önceki **`882/882`** korundu + yeni [r4_progression_merge_tests.luau](../tests/offline/r4_progression_merge_tests.luau) (**`83/83` PASS** — `A05–A08`, Görev G ve `R3.4-F01`).
  - **Dry-Run & Statik Denetim:** `migrate_v8_dryrun` `10/13` migrated + `3/13` expected rejected (`0` unexpected); `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, `r4_defined=True`, `runtime_importers=0`, `isolated=True`, `Baseline comparison diffs=0`.
  - **A05–A08 Durumu:** `OfflineVerified` · **`RuntimeVerificationPending`** · **`ProductionActivationBlocked`** (`U01` onayı, `F05 W6`, `R3.3.1-TD01`, `R3.4-F02`, canlı Studio/DataStore testleri bekliyor).
- **Sıradaki Aşama:** Kullanıcı onayıyla **R5** (Köy Alanı, İnşaat & Yerleşim Genişlemesi) ve `U01` denge kararlarının onaylanması. R5 henüz başlatılmadı.

---

## 47. V0.5 R5 Kaynaklar, Depo ve Ekonomi Sistemi (`development/v0.5`, 2026-12-13)

- **Aktif Şema & Güvenlik İzolasyonu:** `SchemaMigrations.SCHEMA_VERSION = 7` **aktif kayıt formatı olarak korundu**; aktif v7 servisleri veya HUD modülleri değiştirilmedi (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`). Tüm U04/U06 parametreleri `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false` olarak işaretlendi.
- **Yeni İzole R5 Modülleri & Genişletmeler:**
  - [EconomyConfigV05.luau](../src/ReplicatedStorage/Shared/EconomyConfigV05.luau): 6 kaynak (`Wood/Stone/Food/Gold/Iron` + `Shard`), `IronOre` yasaklama, geçici U04 6-kaynak depo eğrileri, kapasite düşüşü politikası (`PreserveExistingBlockNewOverflow`), 4s/%50→8s/%75 offline ve gıda `0.75x` sabitleri.
  - [EconomyLedgerService.luau](../src/ServerScriptService/Services/Economy/EconomyLedgerService.luau): Tek otoriteli ekonomi API'si (`GetBalance`, `GetCapacity`, `CanAfford`, `TrySpend`, `CommitAtomicSpend`, `CommitAtomicExchange`, `GrantProduction`, `GrantReward`, `ClaimPending`, `ComputeOfflineProduction`, `CommitOfflineProduction`, `EvaluateFoodWorkSpeed`, `BuildEconomyHudSnapshot`).
  - [EconomyV05PanelHelper.luau](../src/StarterPlayer/StarterPlayerScripts/HUD/EconomyV05PanelHelper.luau): Sunucu-yetkili ekonomi HUD biçimlendiricisi (`0` RemoteEvent, `0` döngü).
  - [DurableSettlement.luau](../src/ServerScriptService/Services/Persistence/DurableSettlement.luau): `CommitDurableReward` içine atomik 6-kaynak kapasiteli direct/overflow bölümü; `ClaimPendingReward` içine `Shard` kapasite zorunluluğu ve canlı `storageCapResolver` eklendi (144/144 mevcut test korundu).
  - [KingdomMergeService.luau](../src/ServerScriptService/Services/Progression/KingdomMergeService.luau): R4 güvenlik onarımları (`G1` çapraz defter/parmak izi/ortak ledger, `G2` post-commit rebuild hatasında `Unknown` kilidi ve `activeConflictChecker` koordinasyonu, `G3` R6 üretim kapısı) uygulandı (83/83 R4 testi korundu).
  - [R5_ECONOMY_AND_STORAGE_SPEC.md](v0.5/R5_ECONOMY_AND_STORAGE_SPEC.md): A–I sözleşmeleri, U01/U04/U06 birleşik karar tablosu ve Task H simülasyon ölçümleri belgelendi.
- **R5 Doğrulama Sonuçları (Offline / Statik — Canlı Studio/DataStore Değildir):**
  - **Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`66/66`**, `tests/` **`12/12`**, `tools/` **`2/2`** PASS.
  - **Kalıcı Offline Lune Testleri (`1020/1020` PASS):** Önceki **`965/965`** korundu + yeni [r5_economy_offline_tests.luau](../tests/offline/r5_economy_offline_tests.luau) (**`55/55` PASS** — `A09–A13`, `G1–G3`, Task H simülasyonu, Task I).
  - **Dry-Run & Statik Denetim:** `migrate_v8_dryrun` `10/13` migrated + `3/13` expected rejected (`0` unexpected); `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, `r5_defined=True`, `runtime_importers=0`, `isolated=True`, `Baseline comparison diffs=0`.
  - **A09–A13 Durumu:** `OfflineVerified` · **`RuntimeVerificationPending`** · **`ProductionActivationBlocked`** (`U01/U04/U06` onayı, `F05 W6`, `R3.3.1-TD01`, `R3.4-F02`, canlı Studio/DataStore testleri bekliyor).
- **Sıradaki Aşama:** Kullanıcı onayıyla **R6** (Süreli İnşaat Kuyruğu ve İşçi Hızlandırma Motoru). R6 henüz başlatılmadı.

---

## 48. V0.5 R6 Süreli İnşaat, İşçi Hızlandırma ve Offline Tamamlama (`development/v0.5`, 2026-12-13)

- **Aktif Şema & Güvenlik İzolasyonu:** `SchemaMigrations.SCHEMA_VERSION = 7` **aktif kayıt formatı olarak korundu**; aktif v7 servisleri veya HUD modülleri değiştirilmedi (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`). Tüm U06/U07 parametreleri `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false` olarak işaretlendi.
- **Yeni İzole R6 Modülleri & Entegrasyonlar:**
  - [ConstructionConfigV05.luau](../src/ReplicatedStorage/Shared/ConstructionConfigV05.luau): Ortak iş durumları/türleri, geçici U06/U07 hız/işçi azalan getiri/slot/iade parametreleri, bina ayak izleri, maliyet/süre eğrileri ve korunan ana yol hücreleri.
  - [ConstructionService.luau](../src/ServerScriptService/Services/Construction/ConstructionService.luau): Tek atomik `StartConstruction` (harcama + slot + alan rezervasyonu), `AssignWorkersToJob`/`UnassignWorkerFromJob` (çift görev & eşzamanlı toplama engeli, parçalı `remainingWork`, R5 gıda hızı), yetkili `CompleteConstruction` (gerçek `remainingWork <= 0` + `completionId` + Keep senkronu + non-rollback spawn hatası kilidi), saf `SimulateOfflineConstruction`, `PreserveConstructionOnMerge`, atomik `CancelConstruction` (idempotent iade), `CanMoveOrDemolishBuilding` ve `BuildConstructionHudSnapshot`.
  - [ConstructionV05PanelHelper.luau](../src/StarterPlayer/StarterPlayerScripts/HUD/ConstructionV05PanelHelper.luau): Sunucu-yetkili inşaat HUD biçimlendiricisi (`0` RemoteEvent, `0` döngü).
  - [EconomyLedgerService.luau](../src/ServerScriptService/Services/Economy/EconomyLedgerService.luau) & [DurableSettlement.luau](../src/ServerScriptService/Services/Persistence/DurableSettlement.luau): Offline inşaat hook hata yutma/yan etki onarımı (başarısızlıkta `lastAccountedAt` ilerlemez) + `CommitRewardIntent` / `RecoverPendingIntents` serileştirilebilir `overflowPolicy` ve `storageCapResolver` kapanışı.
  - [KingdomMergeService.luau](../src/ServerScriptService/Services/Progression/KingdomMergeService.luau): Gerçek `remainingWork`/`completionId` Kale tamamlama doğrulaması (tek başına boolean reddi) ve Merge sırasında `constructionJobs` korunması.
  - [R6_CONSTRUCTION_SPEC.md](v0.5/R6_CONSTRUCTION_SPEC.md): A–J sözleşmeleri ve U06/U07 geçici parametre tablosu belgelendi.
- **R6 Doğrulama Sonuçları (Offline / Statik — Canlı Studio/DataStore Değildir):**
  - **Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`69/69`**, `tests/` **`13/13`**, `tools/` **`2/2`** PASS.
  - **Kalıcı Offline Lune Testleri (`1051/1051` PASS):** Önceki **`1020/1020`** korundu + yeni [r6_construction_tests.luau](../tests/offline/r6_construction_tests.luau) (**`31/31` PASS** — `A14–A15`, Görev F/G/H/I/J).
  - **Dry-Run & Statik Denetim:** `migrate_v8_dryrun` `10/13` migrated + `3/13` expected rejected (`0` unexpected); `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, `r6_defined=True`, `runtime_importers=0`, `isolated=True`, `Baseline comparison diffs=0`.
  - **A14–A15 Durumu:** `OfflineVerified` · **`RuntimeVerificationPending`** · **`ProductionActivationBlocked`**.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R7** (Köy Genişleme, Bina Yerleşimi ve NPC Kapasite/Görev Yönetimi). R7 henüz başlatılmadı.

---

## 49. V0.5 R7 Köy Genişletme, Bina Yönetimi ve NPC Görev Sistemi (`development/v0.5`, 2026-12-13)

- **Aktif Şema & Güvenlik İzolasyonu:** `SchemaMigrations.SCHEMA_VERSION = 7` **aktif kayıt formatı olarak korundu**; aktif v7 servisleri veya HUD modülleri değiştirilmedi (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`). Tüm U08/U14 parametreleri `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false` olarak işaretlendi.
- **Yeni İzole R7 Modülleri & R6 Güvenlik Kapanışları:**
  - [VillageConfigV05.luau](../src/ReplicatedStorage/Shared/VillageConfigV05.luau): 12×12→20×20 genişleme kademeleri, 20×20 başlangıç rezervi, geçici U08/U14 işçi/sınıf/üretim kapasiteleri, eğitim maliyet/süreleri ve işçi durumları.
  - [VillageNpcService.luau](../src/ServerScriptService/Services/Village/VillageNpcService.luau): R10 20×20 dünya tahsis adaptörü, R13 sur sınır geometrisi, atomik `ExpandVillagePlot`, `ResolveNpcCapacities`, `StartTraining`/`CompleteTraining`, kalıcı görev şablonları (`ValidateAssignmentTemplate`, `ReconcileTemplatesOnWorldJoin`, `CanRestoreWorkerToTemplate`), `DeliverWorkerLoad`, `HandleWorkerPathFailure`, G9.3 `MoveBuilding`/`DemolishBuilding`/`DismissNpc` ve `BuildVillageHudSnapshot`.
  - [VillageV05PanelHelper.luau](../src/StarterPlayer/StarterPlayerScripts/HUD/VillageV05PanelHelper.luau): Sunucu-yetkili köy/NPC/kapasite/overcap HUD biçimlendiricisi (`0` RemoteEvent, `0` döngü).
  - [ConstructionService.luau](../src/ServerScriptService/Services/Construction/ConstructionService.luau): R6 `J1` (monoton `lastProgressAt`), `J2` (ortak offline tamamlama doğrulaması) ve `J3` (inşaat sonrası geçerli görev geri yükleme) onarımları uygulandı.
  - [R7_VILLAGE_AND_NPC_SPEC.md](v0.5/R7_VILLAGE_AND_NPC_SPEC.md): A–L sözleşmeleri ve birleşik U01/U04/U06/U07/U08/U14 karar tablosu belgelendi.
- **R7 Doğrulama Sonuçları (Offline / Statik — Canlı Studio/DataStore Değildir):**
  - **Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`72/72`**, `tests/` **`14/14`**, `tools/` **`2/2`** PASS.
  - **Kalıcı Offline Lune Testleri (`1083/1083` PASS):** Önceki **`1051/1051`** korundu + yeni [r7_village_npc_tests.luau](../tests/offline/r7_village_npc_tests.luau) (**`32/32` PASS** — `A16–A19`, `J1–J3`, Task K R4–R7 bütünleşik Tycoon simülasyonu, Task L).
  - **Dry-Run & Statik Denetim:** `migrate_v8_dryrun` `10/13` migrated + `3/13` expected rejected (`0` unexpected); `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, `r7_defined=True`, `runtime_importers=0`, `isolated=True`, `Baseline comparison diffs=0`.
  - **A16–A19 Durumu:** `OfflineVerified` · **`RuntimeVerificationPending`** · **`ProductionActivationBlocked`**.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R8** (6 Nadirlik, 4 Çağ Koleksiyon, Irk Birleştirmesi ve Shard Yükseltmeleri). R8 henüz başlatılmadı.

---

## 50. V0.5 PART 2 — R8–R12 Birleşik Mekanik Paketi (`development/v0.5`, 2026-12-13)

- **Aktif Şema & Güvenlik İzolasyonu:** `SchemaMigrations.SCHEMA_VERSION = 7` **aktif kayıt formatı olarak korundu**; aktif v7 servisleri veya HUD modülleri değiştirilmedi (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`). Tüm U09–U15 yapılandırmaları `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false` olarak işaretlendi.
- **Aşama Commitleri (`development/v0.5`):**
  - **R8 + R7 Güvenlik Onarımları (`P2-F01..F03`):** `e015606` — `CollectionCatalogV05.luau`, `CollectionService.luau`, `CollectionV05PanelHelper.luau` + `ConstructionService`/`VillageNpcService`/`KingdomMergeService` onarımları.
  - **R9 Merkezi Bonus Sistemi:** `466eae5` — `ModifierConfigV05.luau`, `ModifierServiceV05.luau`.
  - **R10 Dinamik Dünya & Navigasyon:** `e53fb06` — `WorldConfigV05.luau`, `DynamicWorldService.luau`.
  - **R11 Toprak Fetihleri & Dış Yapılar:** `4c9496a` — `TerritoryConfigV05.luau`, `TerritoryConquestService.luau`.
  - **R12 Ordu, Formasyon & Savaş:** `0b331fe` — `CombatConfigV05.luau`, `ArmyCombatServiceV05.luau`, `WorldArmyV05PanelHelper.luau`.
  - **Entegrasyon, Testler & Dokümantasyon:** [PART2_R8_R12_SPEC.md](v0.5/PART2_R8_R12_SPEC.md), [r8_r12_part2_tests.luau](../tests/offline/r8_r12_part2_tests.luau), `tools/static_audit.py`.
- **PART 2 Doğrulama Sonuçları (Offline / Statik — Canlı Studio/DataStore Değildir):**
  - **Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`84/84`**, `tests/` **`15/15`**, `tools/` **`2/2`** PASS.
  - **Kalıcı Offline Lune Testleri (`1197/1197` PASS):** Önceki **`1083/1083`** korundu + yeni [r8_r12_part2_tests.luau](../tests/offline/r8_r12_part2_tests.luau) (**`114/114` PASS** — `P2-F01..F03`, `A20–A32`, 20 adımlı bütünleşik R4–R12 E2E senaryosu, offline Lua VM mikro-ölçümleri).
  - **Dry-Run & Statik Denetim:** `migrate_v8_dryrun` `10/13` migrated + `3/13` expected rejected (`0` unexpected); `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, `r8_r12_defined=True`, `runtime_importers=0`, `ds_forbidden=0`, `isolated=True`, `Baseline comparison diffs=0`.
  - **A20–A32 Durumu:** `OfflineVerified` · **`RuntimeVerificationPending`** · **`ProductionActivationBlocked`**.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R13** (Surlar, Kapılar ve Köy Savunması). R13 başlatılmadı; `main` (`7212bc7`) ve `v0.3-mechanics-baseline` (`24797e1`) korundu.

---

## 51. V0.5 PART 3 — P3-G0 ve R13–R19 Birleşik Mekanik Paketi (`development/v0.5`, 2026-12-13)

- **Aktif Şema & Güvenlik İzolasyonu:** `SchemaMigrations.SCHEMA_VERSION = 7` **aktif kayıt formatı olarak korundu**; aktif v7 servisleri veya HUD modülleri değiştirilmedi (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`, canlı `OrderedDataStore` / `MarketplaceService.ProcessReceipt` KAPALI). Tüm `U16–U26` yapılandırmaları `PROVISIONAL_UNAPPROVED = true`, `ENABLED_IN_PRODUCTION = false` işaretlidir.
- **Aşama Commitleri (`development/v0.5`):**
  - **P3-G0 (PART 2 Kritik Kapanış):** `3a646b1` — Yetkili savaş kaydı, ProgressionResolver toprak kapasitesi, süreli dış yapı inşaatı, R3 `SessionFenceRejoin` tabanlı rejoin köprüsü, dayanıklı asker ölümü + gerçek R7 otomatik yenileme, A20–A32 numaralandırma düzeltmesi.
  - **R13 (Savunma & Raid):** `882c77f` — `DefenseConfigV05.luau`, `DefenseRaidService.luau`.
  - **R14 (Kral & GS):** `c0398eb` — `KingConfigV05.luau`, `KingServiceV05.luau`.
  - **R15 (Dünya Bossları & Hisar):** `d82ba94` — `WorldEventsConfigV05.luau`, `WorldEventsService.luau`.
  - **R16 (Dungeon & Sweep):** `6d1558d` — `DungeonConfigV05.luau`, `DungeonService.luau`.
  - **R17 (Pazar, Çarklar, Pity, Özel Bina & İksirler):** `94894cc` — `MarketWheelConfigV05.luau`, `MarketWheelBuffService.luau`.
  - **R18 (Anıt, Başarım, Günlük & Sıralamalar):** `82bd72b` — `ProgressionMetaConfigV05.luau`, `ProgressionMetaService.luau`.
  - **R19 (Arena, Düello & PART 3 HUD):** `ffc433b` — `ArenaConfigV05.luau`, `ArenaDuelServiceV05.luau`, `Part3V05PanelHelper.luau`.
  - **Bütünleşik Doğrulama & Dokümantasyon:** [PART3_R13_R19_SPEC.md](v0.5/PART3_R13_R19_SPEC.md), [r13_r19_part3_tests.luau](../tests/offline/r13_r19_part3_tests.luau), `tools/static_audit.py`.
- **PART 3 Doğrulama Sonuçları (Offline / Statik — Canlı Studio/DataStore Değildir):**
  - **Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`99/99`**, `tests/` **`16/16`**, `tools/` **`2/2`** PASS.
  - **Kalıcı Offline Lune Testleri (`1275/1275` PASS):** Önceki 14 paket (`1199/1199`, `r8_r12_part2_tests` P3-G0 ile `116/116`) + yeni [r13_r19_part3_tests.luau](../tests/offline/r13_r19_part3_tests.luau) (**`76/76` PASS** — gerçek public API R4–R19 E2E + `CommitPersistentMerge` + mock adapter yeniden yükleme + `SchemaV8.ValidateRecord` & `NormalizeRecord` PASS).
  - **Dry-Run & Statik Denetim:** `migrate_v8_dryrun` `10/13` migrated + `3/13` expected rejected (`0` unexpected); `Rojo build exit=0`, `0` döngü, `0` duplicate, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, `r13_r19_defined=True`, `runtime_importers=0`, `ds_forbidden=0`, `isolated=True`, `Baseline comparison diffs=0`.
  - **A33–A53 Durumu:** `OfflineVerified` · **`RuntimeVerificationPending`** · **`ProductionActivationBlocked`**.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R20** (Bütünleşik Canlı QA ve Denge Doğrulaması). **R20 başlatılmadı**; `main` (`7212bc7`) ve `v0.3-mechanics-baseline` (`24797e1`) korundu.

---

## 52. V0.5 R20-A Teknik Entegrasyon, Güvenlik Kapanışı ve Test Ortamı (`development/v0.5`, 2026-12-14)

- **Aktif Şema & Güvenlik İzolasyonu:** `default.project.json` ve `SchemaMigrations.SCHEMA_VERSION = 7` **dokunulmadan korundu** (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`, `Baseline comparison diffs = 0`). İzole Studio test ortamı ayrı `v05_test.project.json` + `v05_test_src/` (`IdleKingdoms_V05_IsolatedTest_V1`, `RunService:IsStudio()` korumalı) altında oluşturuldu.
- **R20-A Commitleri (`development/v0.5`):**
  - `8c5ceb9` — `fix(r20a): close PART 3 security gaps B1-B6` (`MutationGuardV05.luau`, B1 çark pending taşma + pre-UpdateAsync deterministik roll + kapalı paid spin engeli, B2 Dungeon gerçek yetkili savaş + sunucu süresi, B4 Özel Bina R6 süreli inşaat + tamamlanmadan 0 üretim, B5 Arena 180 sn 1:1 sim + katılımcı forfeit + iki oyunculu kısmi retry, B6 ortak mutasyon güvenliği).
  - `cebff50` — `fix(persistence): close R3.4-F02, TD01 epoch rollover, and P2-R01 external recovery` (`R3.4-F02` zorunlu `expectedContext`, `TD01` monoton `RolloverArchivedEpoch` + `EvaluateReceiptRetentionStatus`, `P2-R01` kalıcı `ExternalConstructionIntent` + `RecoverExternalConstructionIntent`).
  - `8f1028d` — `feat(runtime): compose unified isolated V0.5 server runtime` (`V05GameRuntime.luau`: 16 prototip akışı, tek yetkili koordinatör/dünya/savaş/ekonomi kompozisyonu, telemetri).
  - `2674445` — `feat(test-env): add isolated V0.5 Studio test project and prototype harness` (`v05_test.project.json`, `V05TestBootstrap.server.luau`, `V05PrototypeHUD.client.luau`).
  - Son commit — `test(r20a): add unified R20-A verification, SchemaV8 deep round-trip, and docs` ([r20a_runtime_integration_tests.luau](../tests/offline/r20a_runtime_integration_tests.luau), [R20A_INTEGRATION_AND_TEST_ENV.md](v0.5/R20A_INTEGRATION_AND_TEST_ENV.md), `tools/static_audit.py`).
- **R20-A Doğrulama Sonuçları (Offline / Statik — Canlı Studio/DataStore Değildir):**
  - **Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`101/101`**, `tests/` **`17/17`**, `tools/` **`2/2`**, `v05_test_src/` **`2/2`** PASS.
  - **Kalıcı Offline Lune Testleri (`1310/1310` PASS):** Önceki 15 paket (`1278/1278` — `durable_settlement` `145`, `r13_r19` `78`) + yeni [r20a_runtime_integration_tests.luau](../tests/offline/r20a_runtime_integration_tests.luau) (**`32/32` PASS** — 15 senaryo + derin `SchemaV8.NormalizeRecord` & JSON round-trip alan eşitliği).
  - **Rojo & Statik Denetim:** `default.project.json` `Rojo exit=0` + `v05_test.project.json` `Rojo exit=0`, `cycles=0`, `duplicates=0`, `9/9` güvenlik bayrağı `false`, aktif v7 `update_async=5`, `r20a_defined=True`, `runtime_importers=0`, `ds_forbidden=0`, `isolated=True`, `Baseline comparison diffs=0`.
- **Sıradaki Aşama:** Kullanıcı onayıyla **R20-B** (İzole Studio Canlı Play & Çok Oyunculu Doğrulama). **R20-B başlatılmadı.**

---

## 53. V0.5 R20 FINAL — Oynanabilir Prototip, Denge, Performans ve Bütünleşik Kabul (`development/v0.5`, 2026-12-14)

- **Aktif Şema & Güvenlik İzolasyonu:** `default.project.json` ve `SchemaMigrations.SCHEMA_VERSION = 7` **dokunulmadan korundu** (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`, `Baseline comparison diffs = 0`). Açık bulut v7 Roblox Studio oturumuna (`placeId: 87777069132474`) dokunulmadı; yerel gitignored `IdleKingdoms_V05_MemoryTest.rbxlx` kullanıcı için üretildi.
- **R20 FINAL Commitleri (`development/v0.5`):**
  - `831004b` — `fix(runtime): close remaining gameplay integration gaps` (12 §3 güvenlik & entegrasyon sertleştirmesi: node bazlı `GatherResource`, gerçek `AssignWorker`, adım kapılı `ExploreMove`, sunucu otoriteli RNG/epoch/dayKey/raid/safeVillage, transient flush, `JoinOrRejoinPlayer` + 60 sn TTL yenileme, restart-safe `operationId`, otomatik sunucu zamanlayıcıları, otomatik iki oyunculu Arena kaydı, sanitize + dirty-throttled snapshot, izole debug kapısı).
  - `9131bdc` — `feat(prototype): implement playable isolated studio world` (`V05WorkspaceBuilder.luau`, `V05CameraController.client.luau`, `MemoryTest` vs fail-closed opt-in `IsolatedDataStoreTest` `V05TestBootstrap.server.luau`, 5 sekmeli 16 akışlı `V05PrototypeHUD.client.luau`).
  - `cdcdf74` — `fix(gameplay): resolve studio and multiplayer regressions` (Raid `Warn`/`Start`, `BuildExternal Complete`, `Dungeon Complete` yabancı oyuncu reddi; `ExpandPlot`/`ClaimPendingReward` bağlantısı; HUD aksiyon/snapshot hizalama; 600 sn RAM temizliği).
  - `8fb3b42` — `perf(balance): measure and optimize gameplay systems` (`tools/r20c_balance_and_perf_sim.luau`: Kale/Merge temposu, 10.000 çevirme RNG Monte Carlo, 1P–8P offline tick/dirty-snapshot ölçümü, 100× A* `0.197 ms`, `TD01` 180-receipt `14,725 -> 2,164 bayt` %85.3 azalma).
  - `bb00b01` — `fix(qa): close verified persistence and gameplay blockers` (`V05GameRuntime` `migrationHook` → `MigrateToV8`, `DisconnectPlayer` `ReleaseSession` sıralaması, RAM temizliği `.state` onarımı + [r20_final_acceptance_tests.luau](../tests/offline/r20_final_acceptance_tests.luau) `45/45` PASS).
  - Son commit — `chore(r20): finalize integrated acceptance and documentation` ([R20_FINAL_ACCEPTANCE_REPORT.md](v0.5/R20_FINAL_ACCEPTANCE_REPORT.md), `ACCEPTANCE_CRITERIA.md`, `PROJECT_STATUS.md`, `TECHNICAL_FINDINGS.md`, `TEST_BACKLOG.md`, `tests/offline/README.md`).
- **R20 FINAL Doğrulama Sonuçları (Offline / Statik — Canlı Studio/DataStore Değildir):**
  - **Luau Bayt-Kod Derlemesi (`lune 0.10.5`):** `src/` **`101/101`**, `tests/` **`18/18`**, `tools/` **`3/3`**, `v05_test_src/` **`4/4`** PASS.
  - **Kalıcı Offline Lune Testleri (`1355/1355` PASS):** Önceki 16 paket (`1310/1310`) + yeni [r20_final_acceptance_tests.luau](../tests/offline/r20_final_acceptance_tests.luau) (**`45/45` PASS**).
  - **Dry-Run, Simülasyon, Rojo & Statik Denetim:** `migrate_v8_dryrun` `10/13` migrated + `3/13` expected rejected (`0` unexpected); `r20c_balance_and_perf_sim` exit=0; `default.project.json` + `v05_test.project.json` (`IdleKingdoms_V05_MemoryTest.rbxlx`) `Rojo exit=0`; `cycles=0`, `duplicates=0`, `9/9` bayrak `false`, aktif v7 `update_async=5`, `runtime_importers=0`, `ds_forbidden=0`, `isolated=True`, **`Baseline comparison diffs=0`**.
- **Sıradaki Aşama:** Kullanıcının `IdleKingdoms_V05_MemoryTest.rbxlx` üzerinde canlı Studio Play (tekli & 2P/8P) ve onaylı `IsolatedDataStoreTest` doğrulamaları + `U01/U04/U06–U26` denge onayı. **R21 başlatılmadı**; `main` (`7212bc7`) ve `v0.3-mechanics-baseline` (`24797e1`) korundu.

---

## 54. V0.5 R21 Özgün, Katmanlı Crownwood Roblox GUI Tasarım Paketi (`development/v0.5`, 2026-12-14)

- **Aktif Şema & Güvenlik İzolasyonu:** `default.project.json`, aktif v7 `HUD/` ve `SchemaMigrations.SCHEMA_VERSION = 7` **dokunulmadan korundu** (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`, `Baseline comparison diffs = 0`). Açık bulut v7 Studio oturumuna (`placeId: 87777069132474`) dokunulmadı.
- **Seçilen Sanat Yönü:** 3 özgün konsept (`concept_a_crownwood.png`, `concept_b_royal_cartography.png`, `concept_c_artisan_kingdom.png`) + `hud_mockup_crownwood_1080p.png` karşılaştırılarak **Crownwood — Krallık El İşçiliği** seçildi.
- **Katmanlı Görsel Varlıklar (`assets/ui/`):** 7 el boyaması sprite sayfası (`Nano Banana`) + `tools/process_ui_assets.py` ile **85 şeffaf RGBA PNG** (paneller, butonlar, 6 nadirlik çerçevesi, 4 çağ arması, 6 kaynak, 16 bina, 16 asker/komut/formasyon, 16 sistem/iksir, 3 çark, 6 portre/ırk arması) + 2 R22 2D stil referans sayfası üretildi ve `assets/ui/manifest.json` ile kaydedildi (`0` uydurma `rbxassetid://`, `LocalSourceReady_NotUploadedToRoblox`).
- **Crownwood GUI Uygulaması (`v05_test_src/Client/CrownwoodUI/`):** `DesignTokens`, `Theme`, `AssetRegistry`, `Components`, `ScreenStateController`, `CrownwoodApp` ve 8 ekran modülü (`MainHudView`, `VillageAndBuildScreens`, `KeepMergeSkillScreens`, `ArmyAndKingScreens`, `CollectionBookScreen`, `MarketWheelBuffScreens`, `WorldRaidBossDungeonScreens`, `MetaArenaSettingsScreens`) gerçek `V05GameRuntime:BuildClientSnapshot` + `V05TestRemotes` hattına bağlandı.
- **Doğrulama Sonuçları (Offline / Statik):**
  - `src/` `101/101`, `tests/` `19/19`, `tools/` `3/3`, `v05_test_src/` `18/18` Luau derlemesi PASS; **18 offline Lune test paketi `1397/1397` PASS** (yeni `r21_gui_system_tests.luau` `42/42` PASS); `IdleKingdoms_V05_MemoryTest.rbxlx` Rojo build `exit=0`; `tools/static_audit.py --compare r20_final_after.json` **`Baseline comparison diffs=0`**.
  - Canlı Studio ekran görüntüleri, canlı çözünürlük görsel QA (`1366×768`..`2560×1440`) ve Roblox Asset Manager Bulk Import `NotRun` / `RuntimeVerificationPending` olarak kaydedildi.
- **Sıradaki Aşama:** Kullanıcı onayıyla canlı Studio görsel inceleme & asset yükleme sonrası **R22** (3D modelleme). **R22, mobil deneyim ve R23 başlatılmadı.**

---

## 55. V0.5 R21.1 & R21.2 — Virality Skills Araştırması ve Crownwood GUI Kalite İyileştirmesi (`development/v0.5`, 2026-12-14)

- **R21.1 Araştırma (`c544258`):** [R21_1_VIRALITY_SKILLS_RESEARCH.md](research/R21_1_VIRALITY_SKILLS_RESEARCH.md) ve [VIRALITY_SKILLS_USAGE_GUIDE.md](research/VIRALITY_SKILLS_USAGE_GUIDE.md) ile `Intelfy-Co/virality-skills` (çevrimdışı 99 oyun / 920 paket + canlı Intelfy API 19.113 oyun niş analizi) incelendi; harici varlıklar kopyalanmadı, zorunlu bağımlılık yapılmadı.
- **R21.2 Görsel Varlık Onarımları (`b0b1532`):**
  - 85 varlıkta yapılan otomatik kenar kırpılma taramasında **78 varlık temiz**, `sheet_panels_buttons.png` içindeki **7 varlık** (`panel_wood_main`, `panel_parchment_inner`, `panel_iron_dark`, `banner_header_royal`, `tooltip_frame`, `divider_ornate_gold`, `btn_secondary_wood`) sabit `H/4` kesiminden kırpık bulundu.
  - `tools/process_ui_assets.py` boşluk-vadisi projeksiyon kesimi, `--only` hedefli yenileme, SHA-256/`bytes` manifesti, `assets/ui/preview_sheet.jpg` ve `assets/ui/screens/r21_2_before_after_qc.png` ile güncellendi; yalnız kırpık 7 varlık yenilendi (78 temiz varlığa dokunulmadı).
  - `rarity_legendary_gold.png` üst taç filigranı `rarity_legendary_crown_crest.png` (`128×64`, `isNineSlice=false`) olarak ayrıldı ve `Components.CreateRarityCard` içine esnemeyen merkezli katman olarak bağlandı (`86/86` varlık, `0` kırpık, `0` uydurma `rbxassetid://`).
- **R21.2 Ekran İyileştirmeleri (`3fbedda`):** `Components.CreateGrid` eklendi; `VillageAndBuildScreens` (4 KPI kartı + 2 sütunlu İnşa ızgarası + 2 sütunlu işçi kartları), `CollectionBookScreen` (3 sütunlu Kraliyet Koleksiyon Kitabı ızgarası) ve `MetaArenaSettingsScreens` (gerçek `ProgressionMetaConfigV05` verili 7 günlük görsel ödül şeridi) iyileştirildi.
- **Doğrulama:** `src/` `101/101`, `tests/` `19/19`, `tools/` `3/3`, `v05_test_src/` `18/18` derleme PASS; **18 offline Lune test paketi `1401/1401` PASS** (`r21_gui_system_tests` `46/46`); `IdleKingdoms_V05_MemoryTest.rbxlx` Rojo build `exit=0`; `tools/static_audit.py --compare r21_after.json` **`Baseline comparison diffs=0`**. Canlı Studio Bulk Import & ekran görüntüleri `RuntimeVerificationPending` olarak korunur; R22/R23 başlatılmadı.

---

## 56. V0.5 R21.3 — Roblox Studio Asset Integration (`development/v0.5`, 2026-12-14)

- **Aktif Şema & Güvenlik İzolasyonu:** `default.project.json`, aktif v7 `HUD/`, `V05GameRuntime.luau` ve `SchemaMigrations.SCHEMA_VERSION = 7` **dokunulmadan korundu** (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`, `Baseline comparison diffs = 0`). Bulut v7 yerine (`placeId: 87777069132474`) dokunulmadı; `main` (`7212bc7`) ve `v0.3-mechanics-baseline` (`24797e1`) korundu.
- **Yöntem Seçimi & İş Akışı ([R21_3_STUDIO_ASSET_INTEGRATION.md](ui/R21_3_STUDIO_ASSET_INTEGRATION.md)):** 5 resmî Roblox yükleme yöntemi karşılaştırıldı; ilk 86 PNG için **Roblox Studio Asset Manager Bulk Import** birincil, ilerideki tekil güncellemeler için **Open Cloud Assets API v1 (`assetType: "Image"`)** ikincil yöntem olarak belirlendi.
- **Tek Manifest Yaşam Döngüsü & Preflight Aracı (`e836e80`):**
  - `assets/ui/manifest.json` (`version: "R21.3"`, `integrationState: "AssetUploadPending"`) `uploadedSha256`, `ownership`, `lastVerificationStatus`, `lastVerifiedAt` ve `uploadError` alanlarıyla genişletildi; `tools/process_ui_assets.py --manifest-only` PNG baytlarına dokunmadan manifest yeniler.
  - `tools/ui_asset_sync.py` (`verify`, `stage-bulk-import`, `apply-ids`, `status`) oluşturuldu; 86 üretim PNG'si `errors=0` ile doğrulandı ve `assets/ui/.bulk_import_stage/` (`.gitignore` içinde) paketlendi.
- **Çalışma Zamanı Bağlantısı & Güvenli Fallback (`8b58ba3`):**
  - `v05_test_src/Client/CrownwoodUI/UploadedAssetIds.luau` (`{}` — `0` uydurma `rbxassetid://`) eklendi.
  - `AssetRegistry.luau` otomatik `UploadedAssetIds` bağlama, `BindUploadedIds` bozuk/`0`/bilinmeyen/çift ID reddi, tekil `MarkLoadFailed`/`ClearLoadFailure` fallback izolasyonu ve 6 durumlu `ClassifyLifecycleState` ile güçlendirildi; `Components.luau` `applyNineSliceOverlay` `pcall` korumasına alındı.
- **Ayrıştırılmış Durum (Dürüst Raporlama):**
  - **Hazırlık:** **`86 / 86` Hazır (`PASS`)** · **Roblox Yüklemesi:** **`0 / 86` (`AssetUploadPending`)** · **ID Eşleştirme:** **`0 / 86`** · **Canlı Studio Doğrulaması:** **`NotRun` / `RuntimeVerificationPending`** (bağlı Studio oturumu `studios: []` ve `ROBLOX_API_KEY` yok).
- **Doğrulama:** `src/` `101/101`, `tests/` `19/19`, `tools/` `3/3`, `v05_test_src/` `19/19` Luau derlemesi PASS; **18 offline Lune test paketi `1417/1417` PASS** (`r21_gui_system_tests` `62/62`); `IdleKingdoms_V05_MemoryTest.rbxlx` Rojo build `exit=0`; `tools/static_audit.py --compare r21_2_after.json` **`Baseline comparison diffs=0`**. R21.4, R22 ve R23 başlatılmadı.

---

## 57. V0.5 R21.3a — Live Asset Upload & Studio Verification (`development/v0.5`, 2026-12-14)

- **Aktif Şema & Güvenlik İzolasyonu:** `default.project.json`, aktif v7 `HUD/`, `V05GameRuntime.luau` ve `SchemaMigrations.SCHEMA_VERSION = 7` **dokunulmadan korundu** (`runtime_importers = 0`, `9/9` güvenlik bayrağı `false`, `Baseline comparison diffs = 0`). Üretim v7 yerine (`placeId: 87777069132474`) dokunulmadı; `main` (`7212bc7`) ve `v0.3-mechanics-baseline` (`24797e1`) korundu.
- **Canlı Roblox Yüklemesi (`86/86`):** İzole `test` Studio MCP oturumu (`open_cloud_invoke`, `POST /assets/v1/assets`, `assetType: "Image"`, kişisel `userId: 367480623`, **private**, `expectedPrice: 0` / `0 Robux`) ile önce 3 varlıklı pilot (`panel_wood_main`, `btn_primary_gold`, `res_gold` → `3/3 Approved`, `3/3 IsLoaded`), ardından kalan 83 PNG yüklendi: **`86/86` yüklü, `86/86` tekil gerçek `rbxassetid://`, `86/86` `Approved`, `0` başarısız**.
- **ID Eşleştirme & Asenkron Doğrulama:** `tools/ui_asset_sync.py apply-ids` ile `assets/ui/manifest.json` (`integrationState: "Uploaded"`) ve `v05_test_src/Client/CrownwoodUI/UploadedAssetIds.luau` (`86` kayıt) üretildi. `AssetRegistry.luau` içine `EvaluateFetchStatus`, `WatchImageLoad` (`ContentProvider:GetAssetFetchStatus` + `GetAssetFetchStatusChangedSignal` + `ImageLabel.IsLoaded`, geçici `Loading`/`None`/`TimedOut` gecikmelerini kalıcı hata saymadan) ve isteğe bağlı `VerifySubsetAsync` eklendi (`Components.luau` ve `MainHudView.luau`'ya bağlandı).
- **Canlı Studio Doğrulaması & Ekran Görüntüleri (`docs/ui/screenshots/r21_3a/`):** İzole `IdleKingdoms_V05_MemoryTest.rbxlx` Play modunda **`86/86` `ContentProvider:PreloadAsync` → `Success`**, görünür `ImageLabel.IsLoaded` **`68/68`** (`26` HUD + `14` Köy + `20` Koleksiyon + `8` Günlük Ödül), geçersiz ID asenkron fallback testi **PASS** (`badStatus=Failure`, `fallbackTriggered=true`). 5 gerçek Studio ekran görüntüsü kaydedildi; R21.4 görsel QA için `CanvasGroup`+`UIGradient` panel kararması ve buton 9-Slice `ZIndex` çakışması bulguları kayda geçirildi.
- **Doğrulama:** `python tools/ui_asset_sync.py verify` `total=86 errors=0`; `src/` `101/101`, `tests/` `19/19`, `tools/` `3/3`, `v05_test_src/` `19/19` derleme PASS; **18 offline Lune test paketi `1422/1422` PASS** (`r21_gui_system_tests` `67/67`); `IdleKingdoms_V05_MemoryTest.rbxlx` Rojo build `exit=0`; `tools/static_audit.py --compare r21_3_after.json` **`Baseline comparison diffs=0`**. R21.4, R22 ve R23 başlatılmadı.
