# Idle Kingdoms — Eksik Mekanik Analizi ve Karar Matrisi (`MECHANICS_GAP_ANALYSIS.md`)

**Referans Commit:** `cdf2513` · **Karşılaştırılan Tasarımlar:** `Idle_Kingdoms_Proje_Tasarimi_V0.1.md`, `GAME_DESIGN_V0.2.md`, `GAME_DESIGN_V0.3.md` vs güncel `src/` kodu.

---

## 1. RNG Arena İncelemesi
- **Mevcut `DuelService` gerçekten RNG odaklı rekabet sağlıyor mu?**
  - **Hayır (Kısmen).** `DuelService` (`DuelService.luau`) oyuncunun aktif medeniyetinde yetiştirdiği 1–8 gerçek askerin kopyasıyla savaşır. Kalıcı RNG koleksiyonu (`activeKing` ve `SoldierVariant` stat bonusları) bu kopyalara yansır, ancak:
    1. Düello sonucu ağırlıklı olarak **mevcut medeniyetin asker sınıfı erişimine** (özellikle `8×Cavalry` Merge 1 slot üstünlüğüne) ve **medeniyet askeri yetenek seviyelerine** (`ArcheryDamage`, `MagicMastery`) bağlıdır.
    2. Kalıcı koleksiyonda açılmış ancak o anki medeniyette henüz yetiştirilmemiş/eğitim binası kurulmamış nadir varyantlar veya Krallar/Ekipmanlar doğrudan düello arenasında sergilenemez.
    3. Eşit maliyet/puan bütçesi veya saf RNG kadro seçimi bulunmadığından, RNG koleksiyonu derinliği tek başına rekabetin merkezi değildir.
- **RNG koleksiyonları oyuncunun rekabetinde yeterince önemli mi?**
  - Ekonomide (Krallar, İşçiler, Evler, Kamplar) ve uzun vadeli Merge döngülerinde anlamlı fark üretiyor (`MasterWorker` +%50 Gıda, `RoyalKnight` 5× kalan can); ancak sosyal PvP rekabetinde `Cavalry` temel sınıf üstünlüğü nadir Piyade/Okçu varyantlarının etkisini gölgeliyor.
- **Ayrı RNG Arena modu gerekli mi?**
  - **Kullanıcı tasarım kararı gerekli.** İki seçenek vardır:
    - *Seçenek A:* Mevcut `DuelService`'e isteğe bağlı **"Koleksiyon / Bütçeli Düello"** kural seti eklemek (ayrı yeni motor yazmadan).
    - *Seçenek B:* Sahip olunan RNG Kral + Asker varyantlarını puan bütçesiyle çarpıştıran ayrı bir **RNG Arena** modu tasarlamak.
- **Mevcut düello altyapısından yeniden kullanılabilecek parçalar:**
  - `DuelService` arena slot tahsisi (`Z = 200`, `4` duvarlı arena), `DuelUnit` geçici kopya yaşam döngüsü, `executeDuelUnitAttack` (menzil/LoS/`SelectAreaSecondaryTargets` AoE), `180 sn` HP-oranı/beraberlik/teslim çözümleyicisi, `SocialService` 30 sn davet akışı ve `PersistentProfile.duelStats`.

---

## 2. Surlar ve Kapılar İncelemesi
- **Gerçek duvar inşaatı mevcut mu?** **Hayır (`MISSING`).** `Config.BUILDINGS` içinde `Wall` veya `Gate` yoktur (`BuildingService.luau` yalnızca Ev/Kışla'nın kendi görsel duvar parçalarını `Walls` / `ArchGate` olarak oluşturur).
- **Duvarlar navigasyonu etkiliyor mu?** Yalnızca mevcut köy binaları/kampları/kuleleri `NavigationService.SetObstacle` ile navigasyonu etkiler; oyuncu tarafından yerleştirilebilir sur engeli yoktur.
- **Kapılar açılıp kapanabiliyor mu?** **Hayır.**
- **Sahiplik ve dost birim geçişi tanımlı mı?** **Hayır.** (`NavigationService` yalnızca `avoidSafePlots` ile mobların köy plot'larına girmesini engeller.)
- **Surların savaş veya savunma açısından gerçek işlevi var mı?** **Şu an hayır.** Mevcut oyunda güvenli köyler saldırıya tamamen kapalı olduğundan (Köy Baskını kapsam dışı / ertelendi), ana köyde sur örmek yalnızca görsel/yol-tıkama riski yaratır; gerçek savaş işlevi ancak açık dünya karakol/kamp kuşatması veya ilerideki Köy Baskını (V0.1) mekaniğiyle anlam kazanır.

---

## 3. Köy Yönetimi İncelemesi

| Yetenek | Durum | Gerçek Kaynak Kodu Bulgusu |
|---|---|---|
| **Köy konumunu seçme** | `MISSING` | `PlotService.AssignPlot` ilk boş plot'u (`1..4`) otomatik atar; oyuncu seçimi yok. |
| **Plot ataması** | `IMPLEMENTED` | 4 plot, 12×12 grid, 5. oyuncuda güvenli `NoFreePlot` + `ReleaseSessionLockOnly`. |
| **Bina taşıma** | **`IMPLEMENTED` (`G9.3-B`)** | Normal köy binaları atomik `PlotService.MoveCells` + `BuildingService.TryMoveBuilding` ile taşınır (`id`/`variant`/`level` korunur, 0 maliyet, Keep/kamp/kule/aktif eritme engelli). |
| **Bina yıkma** | **`IMPLEMENTED` (`G9.3-A`)** | `BuildingService.TryDemolishBuilding` (köy binaları, kamplar, kuleler; `Keep` yasak; 0 iade; nüfus/ordu/aktif üretim korumaları + kamp işçi/muhafız temizliği; kalıcı koleksiyon korunur). |
| **Bina yükseltme** | `PARTIAL` | Yalnızca `House` (`Lv.1→2→3`) yükseltilebilir; Kışla/Ahır/Eritme/Kuleler `maxLevel = 1`. |
| **Yerleşim alanı genişletme** | `PARTIAL` | `HouseCapacity` ve `SmelterCapacity` bina sayısını artırır; 12×12 fiziksel grid sabittir (mevcut tüm binalar max `54/144` hücre kaplar). |
| **İşçi & ordu kapasitesi yönetimi** | **`IMPLEMENTED` (`G9.3-C`)** | `UnitService.DismissWorker` (0 iade, son işçi tabanı, yük koruması) ve `CombatService.DismissSoldier` (0 iade, aktif savaş koruması, muhafız/boss temizliği) eklendi; yeni RNG varyantları için yer açılabilir. |

---

## 4. Idle Oynanış İncelemesi
- **İşçi otomasyonu (`IMPLEMENTED`):** Atanan işçi sürekli toplar, taşır, teslim eder; `WaitingForDropoff` yol kapandığında yükü korur.
- **Asker otomasyonu (`IMPLEMENTED`):** Kamp ve bölge muhafızları tehditleri otomatik karşılar, takip sınırında geri döner.
- **Otomatik üretim (`IMPLEMENTED`):** `IronSmelter` `AutoRepeat = true`, girdi bekleyip otomatik başlar; `PassiveIncomeService` sürekli Altın üretir.
- **Tehlike sonrası üretime dönüş (`IMPLEMENTED`):** `UnderAttack → Recovering (3 sn) → Safe` sonrasında `camp.active == true` kamplar otomatik devam eder.
- **Kaynak tükendiğinde görev devamlılığı (`PARTIAL`):** Plot'taki ağaç tükenince plot'taki diğer ağaca geçer; ancak plot'taki tüm ağaçlar tükendiğinde işçi `SharedForest`'a otomatik geçmez, yeniden doğuş bekler (`WaitingForResource`).
- **Sürekli manuel müdahale gerektiren noktalar (Tespit Edilen Sürtünmeler):**
  1. Yeni açılan RNG işçi/asker/bina varyantlarını mevcut kapasite doluyken kullanabilmek (yıkma/terhis eksikliği).
  2. `IronSmelter` inşasından sonra ilk üretim işini başlatmak için manuel `StartProductionJob` gerekir (inşa edildiğinde otomatik başlamıyor).
  3. Savunmasız açık dünya kampları `CampRaider` altında sürekli duraksıyor (`59/60 sn`); oyuncu muhafız/kule atayana kadar verim `0`.
  4. Offline kazanç yalnızca `Food` ile sınırlı (`Wood/Stone/Gold/Iron` offline `0`).

---

## 5. Oyuncu İlerlemesi ve Açılım Döngüsü İncelemesi

**İncelenen Akış (`Config.luau` + `ContentCatalog.luau` + `EncounterCatalog.luau`):**
- **İlk giriş → İlk işçi → İlk bina → İlk RNG → İlk asker:** Başlangıç stoğu (`60W, 20S, 40F`, `2/4` nüfus, `1` Ev) ile yeni oyuncu anında 1 Ev (`40W+10S`) veya 2 işçi (`40F`) veya `KeepVariantBanner` (`30W+15S`) yapabilir. Döngüsel kilit yok.
- **Çağ 1 → Çağ 2 (`120W+60S+60F`, 2 Ev):** Temiz ve erişilebilir.
- **Merge 0 → Merge 1 (`Çağ 2`, 3 Ev, `Taxation Lv.1`, 1 Kamp, `EnemyCamp`, `100 Gold`):** Hiçbir nadir RNG zorunlu değil; erişilebilir (`~12–20 dk` tahmini).
- **Merge 1 → Merge 2 (`Çağ 2`, 5 Ev, `1 LumberCamp + 1 MiningCamp`, `Stable`, `1 Cavalry`, `MiningSpeed Lv.2`, `Taxation Lv.1`, `EnemyCamp`, `250 Gold`):** Döngüsel kilit yok (`HouseCapacity Lv.1` ile 5 Ev açılır).
- **Merge 2 → Merge 3 (`Çağ 2`, 8 Ev, `Lumber+MiningCamp`, `Stable`, `ArcheryRange`, `1 ArcherTower`, `2 Archer`, `ArcheryDamage Lv.2`, `TowerEngineering Lv.2`, `EnemyCamp`, `500 Gold`):** Döngüsel kilit yok (`HouseCapacity Lv.2` ile 8 Ev açılır).
- **Çağ 2 → Çağ 3 (`250W+200S+150F+150G`, 3 Ev, `1 Market`, `1 MiningCamp`, `WorkerCarryCapacity Lv.2`, `Taxation Lv.1`):** Merge/RNG/Demir şartı yok; döngüsüz.
- **Dungeon (`BanditHideout`: Çağ 2) & BattleTower (Merge 1 + Çağ 2):** Erişim koşulları döngüsüz (üretimde `ALLOW_ENCOUNTERS_IN_PROD = false` nedeniyle bilinçli kapalı).
- **Saptanan İlerleme Engeli / Rehberlik Eksiği:**
  1. **Sıradaki hedef görünürlüğü zayıf (`MECH-040`):** `MergePanel` ve `TradeProdPanel` gereksinimleri gösteriyor fakat yeni oyuncu için tek bir "Sıradaki Adım / Görev Rehberi" yok.
  2. **Bina yıkma & işçi/asker terhis eksikliği (`MECH-008`, `MECH-046`):** Kapasite doluyken kazanılan RNG varyantları eski medeniyette kullanılamıyor.
  3. **Çağ 3 Demir tüketim döngüsü dar:** `Iron` şu an yalnızca 2 teknolojide (`SmeltingEfficiency`, `SmelterCapacity`) harcanıyor; Demir harcayan bina/birim/ekipman henüz yok (`BALANCE_BACKLOG.md`).

---

## 6. Dünya Devamlılığı (Doküman vs Gerçek Kod)

| Senaryo | Dokümante Edilen Davranış | Gerçek Kod Davranışı (`cdf2513`) | Uyum |
|---|---|---|---|
| **Aynı sunucuya yeniden giriş** | Medeniyet korunur, `JobId` sıfırlamaz | `PlayerStateService.LoadPlayer` v7 kaydını geri yükler; plot + binalar + kamplar + işçiler + askerler + `OutputPending` geri gelir. | **Uyumlu** |
| **Farklı sunucuya giriş** | Medeniyet korunur; `WorldRunId` mantıksal alan | `ActiveCivilization` korunur; ancak **bölge sahipliği** ve **ortak kaynak durumu** yeni sunucunun çalışma zamanından başlar (`F01` nedeniyle `StoneGolem` `G1` ödülü yeni sunucuda yanlışlıkla engellenebilir!). | **Kısmi (`F01` kusuru)** |
| **Sunucu kapanması** | `BindToClose` oyuncuları kaydeder; bölge sahipliği garanti değil | `BindToClose` aktif oyuncuları `SavePlayer(true)` ile kaydeder; bölge sahipliği ve ortak kaynak düğümleri çalışma zamanında kaybolur (dokümante edildi). | **Uyumlu** |
| **Logical `WorldRunId` / `CivilizationRunId`** | Yerel Merge/NW `WorldRunId` korur, `CivilizationRunId` yeniler | `WorldSessionService.luau:L368` `prevMeta.worldRunId` korur, yeni `Civ_<GUID>` üretir. | **Uyumlu** |
| **Fiziksel kamplar & çakışma** | Dolu konumda `pendingPlacement` ile güvenli taşıma | `BuildingService.InitCamps`/`InitDefenses` çakışırsa `pendingPlacement = true` yapar; işçiler/muhafızlar `Idle` korunur. | **Uyumlu** |
| **Kayıtlı NPC görevleri** | İşçi türü/görev/kamp bağlantısı korunur | `UnitService.InitPlayer` `workerVariantId`, `assignedResourceType`, `assignedRegionId`, `assignedCampId` geri yükler. | **Uyumlu** |

---

## 7. Eksik Mekanikler İçin Karar Matrisi (Bölüm 11)

| Eksik / Kısmi Mekanik | Önerilen Karar | Gerekçe |
|---|---|---|
| **Bina Yıkma (`MECH-008`)** | **Tamamlandı (`G9.3-A` — `RuntimeVerificationPending`)** | Sunucu otoriteli yıkım (`0` iade, `Keep` yasağı, nüfus/ordu/üretim korumaları, kamp temizliği) eklendi; canlı Studio Play bekliyor. |
| **İşçi / Asker Terhis (`MECH-046`)** | **Tamamlandı (`G9.3-C` — `RuntimeVerificationPending`)** | `DismissWorker` ve `DismissSoldier` (`0` iade, son işçi/yük/aktif savaş korumaları) eklendi; canlı Studio Play bekliyor. |
| **Aktif Köy Binası Taşıma (`MECH-007`)** | **Tamamlandı (`G9.3-B` — `RuntimeVerificationPending`)** | `PlotService.MoveCells` + `BuildingService.TryMoveBuilding` atomik köy taşıması eklendi; canlı Studio Play bekliyor. |
| **İlk Giriş & Hedef Rehberi (`MECH-040`)** | **UI aşamasına bırakılmalı** *(veri kancası G9.2'de sadeleştirilebilir)* | Sunucu `merge` ve `nextAge` verileri zaten mevcut; anlaşılır yönlendirme esasen UI/UX aşamasının işidir. |
| **RNG Arena (`MECH-047`)** | **Kullanıcı tasarım kararı gerekli** | Ayrı mod mu yoksa `DuelService` içinde bütçeli/koleksiyonlu kural seti mi istendiği netleşmeden kodlanmamalıdır. |
| **Surlar & Kapılar (`MECH-010`)** | **İlk sürüm kapsamı dışında kalmalı** *(veya Köy Baskını ile birlikte)* | Güvenli köylere saldırı olmadığı için sur/kapı şu an gerçek savaş işlevi üretmez; navigasyon karmaşıklığı ekler. |
| **Köy Konumu Seçimi (`PlotService`)** | **Mevcut hali ilk sürüm için yeterli** | 4 simetrik plot otomatik tahsisle sorunsuz çalışıyor; seçim UI'ı düşük önceliklidir. |
| **Plot Alanı Genişletme (`MECH-006`)** | **Mevcut hali ilk sürüm için yeterli** | Mevcut tüm binalar toplamda 54/144 hücre kullanıyor; 12×12 ilk sürüm için yeterli. |
| **Depo Binası (`MECH-045`)** | **İlk sürüm kapsamı dışında kalmalı** | Kaynak tavanı eklemek tüm dengeyi yeniden kurmayı gerektirir; Ana Kale deposu ilk sürüm için sade ve yeterli. |
| **`Luck` Skill Tree Düğümleri (`MECH-043`)** | **QA sonrasında geliştirilebilir** | Mevcut 13 yetenek düğümü aktif; RNG şans/parça yetenekleri denge revizyonuyla birlikte eklenebilir. |
| **Ortak Dünya Kalıcılığı (`MECH-048`)** | **İlk sürüm kapsamı dışında kalmalı** | Cross-server ortak dünya snapshot'ı büyük altyapı gerektirir; mevcut oturum bazlı karakol/kaynak modeli ilk sürüm için yeterlidir. |
| **Köy Baskınları (`MECH-044`)** | **İlk sürüm kapsamı dışında kalmalı** | V0.1'de uzun vadeli olarak işaretli; mevcut güvenli köy + karakol + düello + boss döngüsü zaten zengindir. |
| **Nihai Modeller, Animasyon & VFX** | **Görsel geliştirme aşamasına bırakılmalı** | Mekanikler görsel temsilden bağımsız kuruldu; QA sonrası uygulanmalıdır. |
