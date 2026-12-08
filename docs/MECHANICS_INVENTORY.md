# Idle Kingdoms — Tam Mekanik Envanteri (`MECHANICS_INVENTORY.md`)

**Son Güncelleme:** 2026-12-08 (G9.4 Collection-Based RNG Arena eklendi; `MECH-047` `IMPLEMENTED` / Üretimde Kapalı / `RuntimeVerificationPending` olarak güncellendi).  
**İncelenen Kaynak:** `36` Luau scripti (`src/`), `13` doküman  
**Önemli Kural:** Uygulama durumu, üretim erişimi ve doğrulama durumu ayrıdır. `Rojo build` tek başına mekanik doğrulaması değildir; `M3`, `G6`, `G7`, `G8`, `G9.2`, `G9.3` ve `G9.4` mekanikleri henüz canlı Roblox Studio Play / Luau çalışma zamanında doğrulanmamıştır.

## 1. Özet İstatistikler (Üç Ayrı Eksen — Toplam `48` Mekanik)

### A. Uygulama Durumu (`48` Mekanik)
| Metrik | Adet | Kapsam |
|---|---|---|
| Toplam Kategori | **34** | — |
| Toplam Kayıtlı Mekanik (`MECH-001`..`MECH-048`) | **48** | — |
| `IMPLEMENTED` (Kodda tam uygulanmış) | **40** | Eski `32` + prod-kapılı `4` + G9.3 `3` (`MECH-007/008/046`) + G9.4 `1` (`MECH-047`) |
| `PARTIAL` (Kısmen uygulanmış / eksikli) | **5** | `MECH-006`, `MECH-040`, `MECH-043`, `MECH-045` *(+ `MECH-004` sadece Ev yükseltmesi)* |
| `MISSING` (Tasarımda var, kodda yok) | **1** | `MECH-010` (Surlar & Kapılar) |
| `DEFERRED` (Bilinçli ertelenmiş) | **2** | `MECH-044` (Köy Baskınları), `MECH-048` (Ortak Dünya Kalıcılığı) |

### B. Üretim Erişimi (`Prod Access` — `8/8` Güvenlik Bayrağı `false`)
| Üretim Durumu | Adet | İlgili Mekanikler |
|---|---|---|
| Üretimde Açık (`IMPLEMENTED`) | **32** | Çekirdek köy, ekonomi, işçi, ordu, RNG, Çağ 1–3, Ticaret, Üretim, Sosyal/Bölge, G9.3 yönetim |
| Üretimde Kapalı (`Prod Flag = false`, Studio'da Açık) | **8** | `MECH-020` (`ALLOW_MERGE_IN_PROD`), `MECH-031`/`MECH-032` (`ALLOW_ENCOUNTERS_IN_PROD`), `MECH-036` (`ALLOW_PVP_IN_PROD`), `MECH-037` (`ALLOW_WORLD_BOSSES_IN_PROD`), `MECH-038`/`MECH-041` (`ALLOW_NEW_WORLD_IN_PROD`), **`MECH-047`** (`ALLOW_RNG_ARENA_IN_PROD` + `ALLOW_PVP_IN_PROD`) *(ayrıca `ALLOW_ARCHER_TOWER = false`, `STUDIO_TEST_UNLOCK_BYPASS = false`)* |
| Uygulanmamış / Kısmi / Ertelenmiş | **8** | `5 PARTIAL` + `1 MISSING` + `2 DEFERRED` |

### C. Canlı Doğrulama Durumu (`Runtime Verification`)
| Doğrulama Durumu | Adet | Not |
|---|---|---|
| Canlı Studio Play Doğrulandı (`P2..M2` tabanı) | **24** | Önceki Studio Play oturumlarında doğrulandı |
| `RuntimeVerificationPending` (Kod/Rojo OK — Studio Play Bekliyor) | **21** | `M3`, `G6/G6.4`, `G7`, `G8`, `G9.2`, `G9.3`, **`G9.4`** (`RunG94VerifySuite` dahil) |
| Uygulanmamış / Ertelenmiş (`MISSING` / `DEFERRED`) | **3** | `MECH-010`, `MECH-044`, `MECH-048` |

---

## 2. Kategori Bazlı Mekanik Envanteri

Her mekanik aşağıdaki 15 şablon alanını kapsar:
1. `MechanicId` · 2. `Mekanik Adı` · 3. `Oyuncu Amacı` · 4. `Beklenen Davranış` · 5. `Uygulama Durumu` · 6. `İlgili Servisler` · 7. `Dosya & Fonksiyonlar` · 8. `Config/Catalog` · 9. `Remote & İstemci` · 10. `Bağımlılıklar` · 11. `Veri Sahipliği` · 12. `Merge/NewWorld Davranışı` · 13. `Bilinen Riskler` · 14. `Mevcut Testler` · 15. `Doğrulama Durumu`.

### Kategori 1 — Oyuncu Profili ve Oturum Yönetimi

#### `MECH-001` — Kalıcı Profil & Oturum Kilidi Yönetimi
- **Oyuncu Amacı:** Çıkış-girişlerde ilerlemeyi kaybetmemek, çift oturum çakışmasından korunmak.
- **Beklenen Davranış:** `UpdateAsync` ile 180 sn lease kilidi, `saveRevision` tek-yönlü artışı, `Schema v7` (`persistentProfile` + `activeCivilization`), başarısız yüklemede boş kayıtla ezmeme, `SessionLost` kilidi.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `PlayerStateService`, `Bootstrap`, `EconomyService`
- **Dosya & Fonksiyonlar:** `PlayerStateService.luau` (`LoadPlayer`, `SavePlayer`, `ReleaseSessionLockOnly`, `MarkInitialized`, `SetOnSessionLost`, `VerifyAuthoritativeRecord`), `Bootstrap.server.luau` (`onPlayerAdded`, `onPlayerRemoving`, `BindToClose`, `requireSession`)
- **Config/Catalog:** `PlayerStateService` (`SCHEMA_VERSION = 7`, `SESSION_LOCK_TTL = 180`, Studio izolasyonu `IdleKingdoms_Studio_V1`)
- **Remote & İstemci:** `RequestPlotInfo`, `RequestState`, `StateUpdated`, `HUDController.client.luau` (sessionBlocked ekranı)
- **Bağımlılıklar:** `PlotService`, `EconomyService`
- **Veri Sahipliği:** Kalıcı DataStore (`player_<userId>`) + sunucu çalışma zamanı `sessionIds`/`sessionRevisions`
- **Merge/NewWorld Davranışı:** `PersistentProfile` korunur, `saveRevision` artar, `ActiveCivilization` yenilenir.
- **Bilinen Riskler:** `F08` (`OnSessionLost` `UnitService`/`CombatService` freeze etmiyor); `F09` (`recentRewardIds` 32 sınırı Düello + Encounter + WorldBoss arasında paylaşılıyor).
- **Mevcut Testler:** `RunP21VerifyPlotAndSaveSafety`, `RunW6VerifySuite` (`W6-T01..T26`, `F01..F10`), `RunM1VerifySuite` (`T16`, `T17`, `T20`)
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı (P2.1/W6/M1/G5)** — G6/G7/G8 yeni profil alanları (`playerXP`, `duelStats`, `recentRewardIds`) canlı DataStore çıkış-girişte henüz doğrulanmadı.

### Kategori 2 — Dünya, Harita ve Plot Sistemi

#### `MECH-002` — 4 Plot Tahsisi, 12×12 Grid ve İzometrik Kamera
- **Oyuncu Amacı:** Kendi güvenli köy arazisinde diğer oyunculardan izole çalışmak ve haritayı izometrik kontrol etmek.
- **Beklenen Davranış:** 4 sabit plot (`±58, ±58`, `72×72`), 12×12 yerel grid (`CELL_SIZE = 6`), boş plot yoksa kaydı bozmadan `NoFreePlot` reddi, `CharacterAutoLoads = false`, dar FOV `Scriptable` kamera.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `PlotService`, `NavigationService`
- **Dosya & Fonksiyonlar:** `PlotService.luau` (`Init`, `AssignPlot`, `ReleasePlot`, `IsAreaFree`, `OccupyCells`, `ApplyKeepAgeVisual`), `GridMath.luau`, `CameraController.client.luau`
- **Config/Catalog:** `Config.GRID_SIZE`, `Config.CELL_SIZE`, `Config.PLOT_ORIGINS`, `Config.WORLD_BOUNDS`, `Config.CAMERA`, `Config.PROTECTED_ROADS`
- **Remote & İstemci:** `PlotAssigned`, `RequestPlotInfo`, `CameraController.client.luau` (`WASD`/pan/zoom/`H`/Köy ziyareti/Arena odak)
- **Bağımlılıklar:** `NavigationService`
- **Veri Sahipliği:** Oturum bazlı plot ataması; binalar yerel `(gx, gz)` ile kalıcı.
- **Merge/NewWorld Davranışı:** Plot serbest bırakılıp yeniden atanır, Kale Çağ 1 görseline döner.
- **Bilinen Riskler:** Sunucu başına maks 4 oyuncu kapasitesi; oyuncu köy konumu seçemiyor (otomatik sıradaki boş plot).
- **Mevcut Testler:** `T01`, `T02`, `RunP21VerifyPlotAndSaveSafety` (5. oyuncu `NoFreePlot`)
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı (Tek istemci)** — gerçek 2–4 istemcili Test Server ve mobil dokunmatik doğrulaması ertelendi.

### Kategori 3 — Köy İnşaatı

#### `MECH-003` — Ana Köy Grid İnşaatı & Bina Sınırları
- **Oyuncu Amacı:** Ev, Kışla, Ahır, Okçu Merkezi, Büyücü Akademisi, Market ve Demir Eritme Tesisi inşa etmek.
- **Beklenen Davranış:** Sunucu otoriteli plot/sınır/çakışma/maliyet/`MinAge+MinMerge`/bina limiti kontrolü; atomik harcama; `NavigationService` engel güncellemesi.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `BuildingService`, `PlotService`, `EconomyService`, `ModifierService`, `NavigationService`
- **Dosya & Fonksiyonlar:** `BuildingService.luau` (`TryPlaceBuilding`, `CheckUnlockAccess`, `GetBuildingLimit`, `GetPopulationCapacity`, `GetArmyCapacity`)
- **Config/Catalog:** `Config.BUILDINGS` (`Keep`, `House`, `Barracks`, `Stable`, `ArcheryRange`, `MageAcademy`, `Market`, `IronSmelter`)
- **Remote & İstemci:** `PlaceBuilding`, `InputController.client.luau` (grid önizleme), `HUDController.client.luau` (`BuildPanel`, `TradeProdPanel`)
- **Bağımlılıklar:** `MECH-002`, `MECH-014`, `MECH-019`, `MECH-020`
- **Veri Sahipliği:** `ActiveCivilization.buildings`
- **Merge/NewWorld Davranışı:** Tek başlangıç `StandardHouse` (Lv.1) olarak sıfırlanır.
- **Bilinen Riskler:** 2×2 yerleşimde döndürme yok; `Depo` binası (V0.1) hiç eklenmedi (Ana Kale sabit depo).
- **Mevcut Testler:** `T05`, `T06`, `RunM1VerifySuite`, `RunG54VerifySuite`, `RunM2VerifySuite`, `RunM3VerifySuite`, `RunG7VerifySuite`
- **Doğrulama Durumu:** `House/Barracks/Stable/ArcheryRange` **Canlı Studio Doğrulandı**; `MageAcademy/Market/IronSmelter` **Yalnızca Rojo/Offline (Studio Play Bekliyor)**.

### Kategori 4 — Bina Yükseltme, Taşıma ve Yıkma

#### `MECH-004` — Ev Yükseltme (`Lv.1 → Lv.2 → Lv.3`)
- **Oyuncu Amacı:** Yeni grid hücresi harcamadan nüfus ve pasif altın gelirini artırmak.
- **Beklenen Davranış:** `PassiveIncomeService.FlushNow` sonrası maliyet kesimi, seviye artışı, varyant koruması, çatı görsel güncellemesi, maks Lv.3 reddi.
- **Uygulama Durumu:** `IMPLEMENTED` *(yalnızca `House` için; diğer binalarda `maxLevel = 1`)*
- **İlgili Servisler:** `BuildingService`, `PassiveIncomeService`, `EconomyService`, `ModifierService`
- **Dosya & Fonksiyonlar:** `BuildingService.luau` (`TryUpgradeBuilding`, `GetBuildingDetails`)
- **Config/Catalog:** `Config.BUILDINGS.House.upgradeCosts`, `maxLevel = 3`
- **Remote & İstemci:** `UpgradeBuilding`, `HUDController.client.luau` (`UpgradeHouseButton`)
- **Bağımlılıklar:** `MECH-003`, `MECH-015`
- **Veri Sahipliği:** `ActiveCivilization.buildings[].level`
- **Merge/NewWorld Davranışı:** Sıfırlanır.
- **Bilinen Riskler:** Kışla/Ahır/Eritme vb. binalarda yükseltme bulunmuyor.
- **Mevcut Testler:** `RunP2VerifySuite` (`P2-T07`, `P2-T14`), `RunG54VerifySuite`
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı**.

#### `MECH-005` — Bekleyen Kamp/Kule Yeniden Yerleşimi (`pendingPlacement`)
- **Oyuncu Amacı:** Başka oyuncunun işgal ettiği dış dünya konumundaki kamp/kulesini kaybetmeden yeni konuma taşımak.
- **Beklenen Davranış:** Yeniden yüklemede çakışan kamp/kule ücretsiz `pendingPlacement = true` olarak bekler; `TryRelocatePendingCamp`/`TryRelocatePendingDefense` ücretsiz taşır.
- **Uygulama Durumu:** `IMPLEMENTED` *(yalnızca `pendingPlacement` açık dünya yapıları için)*
- **İlgili Servisler:** `BuildingService`, `CombatService`
- **Dosya & Fonksiyonlar:** `BuildingService.luau` (`TryRelocatePendingCamp`, `TryRelocatePendingDefense`)
- **Config/Catalog:** `Config.BUILDINGS` (kamplar & kuleler)
- **Remote & İstemci:** `RelocatePendingCamp`, `RelocatePendingDefense`, `InputController.client.luau`
- **Bağımlılıklar:** `MECH-013`, `MECH-009`
- **Veri Sahipliği:** `ActiveCivilization.camps` / `defenses`
- **Merge/NewWorld Davranışı:** Sıfırlanır.
- **Bilinen Riskler:** Aktif yerleşmiş köy binası veya aktif kamp için genel taşıma yoktur (`MECH-007`).
- **Mevcut Testler:** `RunW4VerifySuite`, `RunW5VerifySuite`, `RunG54VerifySuite`
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı (P1.1/W5/G5.4)**.

#### `MECH-006` — Yerleşim Alanı / Plot Genişletme
- **Oyuncu Amacı:** Daha fazla bina sığdırabilmek için 12×12 köy sınırlarını büyütmek.
- **Beklenen Davranış:** Tasarımda belirtilen ileride genişletilebilir yerleşim alanı; mevcut kodda 12×12 sabittir.
- **Uygulama Durumu:** `PARTIAL` *(bina limiti `HouseCapacity`/`SmelterCapacity` ile artıyor, ancak fiziksel grid 12×12 sabit)*
- **İlgili Servisler:** `PlotService`, `ModifierService`
- **Dosya & Fonksiyonlar:** `Config.luau` (`GRID_SIZE = 12`), `PlotService.luau`
- **Config/Catalog:** `Config.GRID_SIZE = 12`, `Config.SKILLS.HouseCapacity` (maks 12 Ev), `SmelterCapacity` (maks 4)
- **Remote & İstemci:** Yok
- **Bağımlılıklar:** `MECH-002`, `MECH-003`
- **Veri Sahipliği:** Statik konfigürasyon
- **Merge/NewWorld Davranışı:** Sabit 12×12.
- **Bilinen Riskler:** 12×12 (144 hücre) içinde 1 Kale(4)+5 Kaynak(5)+12 Ev(12)+Kışla(1)+Ahır(4)+Okçu(4)+Büyücü(4)+Market(4)+4 Eritme(16) = 54 hücre doluyor; şu an sığıyor fakat ileride ek binalar/surlar gelirse sıkışır.
- **Mevcut Testler:** Yok
- **Doğrulama Durumu:** **Doğrulanmadı (Sabit 12×12)**.

#### `MECH-007` — Bina Taşıma (Aktif Köy Binaları — `G9.3-B`)
- **Oyuncu Amacı:** Köy düzenini yeniden planlamak için mevcut normal köy binalarını taşımak.
- **Beklenen Davranış:** Yalnızca normal köy binaları (`Keep`, kamplar ve kuleler hariç) atomik footprint kontrolüyle (`PlotService.MoveCells`, kendi eski hücreleriyle örtüşmeye izinli, yollar/dolu hücreler/sınır dışı engelli), `0` maliyet/iade ile ve `id`/`buildingVariantId`/`level` korunarak taşınır; aktif/OutputPending `IronSmelter` reddedilir.
- **Uygulama Durumu:** `IMPLEMENTED` (`G9.3-B`) · **Üretim Erişimi:** Açık
- **İlgili Servisler:** `BuildingService`, `PlotService`, `NavigationService`, `ProductionService`
- **Dosya & Fonksiyonlar:** `PlotService.luau` (`CanMoveArea`, `MoveCells`), `BuildingService.luau` (`TryMoveBuilding`), `Bootstrap.server.luau` (`MoveBuilding`)
- **Config/Catalog:** `Config.BUILDINGS`, `Config.PROTECTED_ROADS`
- **Remote & İstemci:** `MoveBuilding`, `HUDController.client.luau` (`MoveBuildingButton`)
- **Bağımlılıklar:** `MECH-003`, `MECH-017`
- **Veri Sahipliği:** `ActiveCivilization.buildings`
- **Merge/NewWorld Davranışı:** Normal köy binaları gibi sıfırlanır.
- **Bilinen Riskler:** Açık dünya kamp/kuleleri kapsam dışıdır (yalnızca `pendingPlacement` akışı var).
- **Mevcut Testler:** `RunG9VerifySuite` (`G9_11_G93B_buildingMove`)
- **Doğrulama Durumu:** **`RuntimeVerificationPending`** (Rojo build + statik kontrol OK; canlı Studio Play bekliyor).

#### `MECH-008` — Bina Yıkma / Kaldırma (Demolish — `G9.3-A`)
- **Oyuncu Amacı:** Standart Ev/Bina/Kamp/Kuleyi yıkıp yeni açılan RNG varyantıyla değiştirmek veya yer açmak.
- **Beklenen Davranış:** `Keep` kesinlikle yasak; normal köy binaları, açık dünya kampları ve savunma kuleleri açık onay (`confirmed == true`), zorunlu `requestId` dedup ve `expectedSourceCivId` ile `0` kaynak iadesiyle yıkılır. Evde nüfus kapasitesi + `FlushNow`, askeri binalarda ordu kapasitesi, `IronSmelter`'da aktif/OutputPending üretim koruması uygulanır; kamp yıkımında işçiler yüklerini kaybetmeden ayrılır ve muhafızlar çözülür; kalıcı RNG koleksiyonu korunur.
- **Uygulama Durumu:** `IMPLEMENTED` (`G9.3-A`) · **Üretim Erişimi:** Açık
- **İlgili Servisler:** `BuildingService`, `PlotService`, `PassiveIncomeService`, `ProductionService`, `UnitService`, `CombatService`, `NavigationService`
- **Dosya & Fonksiyonlar:** `BuildingService.luau` (`TryDemolishBuilding`, `SetManagementHooks`), `ProductionService.luau` (`HasActiveOrPendingJob`, `RemoveJobForBuilding`), `UnitService.luau` (`UnassignWorkersFromCamp`), `CombatService.luau` (`ClearTowerState`)
- **Config/Catalog:** `Config.BUILDINGS`
- **Remote & İstemci:** `DemolishBuilding`, `HUDController.client.luau` (`DemolishBuildingButton` — çift tıklama onayı)
- **Bağımlılıklar:** `MECH-003`, `MECH-025`
- **Veri Sahipliği:** `ActiveCivilization.buildings`/`camps`/`defenses`
- **Merge/NewWorld Davranışı:** Sıfırlanır; kalıcı varyant koleksiyonu korunur.
- **Bilinen Riskler:** `0` iade kasıtlı karardır (`DEC-049`); ileride kısmi iade istendiğinde tek noktadan ayarlanabilir.
- **Mevcut Testler:** `RunG9VerifySuite` (`G9_10_G93A_demolition`)
- **Doğrulama Durumu:** **`RuntimeVerificationPending`** (Rojo build + statik kontrol OK; canlı Studio Play bekliyor).

### Kategori 5 — Surlar, Kapılar ve Savunma

#### `MECH-009` — Savunma Kuleleri (`ArcherTower` & `MageTower`)
- **Oyuncu Amacı:** Açık dünya üretim kamplarını yağmacı ve moblara karşı otomatik korumak.
- **Beklenen Davranış:** `ArcherTower` (`MinMerge=2`, `80W+60S`, `12` dmg, `24` menzil, maks `2`) ve `MageTower` (`MinMerge=3`, `150W+120S+80G`, `18` dmg, `6` AoE, maks `2`), merkezi PvE-only kule döngüsü, parapet LoS, sıfır dost ateşi.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `BuildingService`, `CombatService`, `ModifierService`
- **Dosya & Fonksiyonlar:** `BuildingService.luau` (`TryPlaceDefenseStructure`, `InitDefenses`), `CombatService.luau` (`stepCombat` L1707+, `HasRangedLineOfSight`, `ApplyAreaDamage`), `ModifierService.luau` (`GetTowerEffectiveStats`)
- **Config/Catalog:** `Config.BUILDINGS.ArcherTower`, `Config.BUILDINGS.MageTower`, `ContentCatalog.BUILDING_VARIANTS`
- **Remote & İstemci:** `PlaceDefenseStructure`, `RelocatePendingDefense`, `TowerShot`, `InputController.client.luau`, `HUDController.client.luau` (`TowerPanel`)
- **Bağımlılıklar:** `MECH-013`, `MECH-020`, `MECH-027`
- **Veri Sahipliği:** `ActiveCivilization.defenses`
- **Merge/NewWorld Davranışı:** Fiziksel kuleler sıfırlanır; kule varyant koleksiyonu korunur.
- **Bilinen Riskler:** 2 `ArcherTower` + 2 `MageTower` = 4 kule yoğunluğu (`GlobalDefenseCap` yok); `MageTower` canlı Studio Play'de test edilmedi.
- **Mevcut Testler:** `RunW5VerifySuite`, `RunM2VerifySuite`, `RunM3VerifySuite`
- **Doğrulama Durumu:** `ArcherTower` **Canlı Studio Doğrulandı (W5/M2)**; `MageTower` **Studio Play Bekliyor (M3)**.

#### `MECH-010` — Surlar ve Kapılar (Walls & Gates)
- **Oyuncu Amacı:** Düşman rotasını yönlendiren surlar ve dost birimlere açılan kapılarla stratejik savunma kurmak.
- **Beklenen Davranış:** İnşa edilebilir sur/kapı segmentleri, navigasyon engeli, dost geçiş kuralı, savaş/savunma işlevi.
- **Uygulama Durumu:** `MISSING` *(yalnızca binaların görsel `Walls` parçası ve `ArchGate` dekoru mevcut; oyuncu suru/kapısı yok)*
- **İlgili Servisler:** Yok (`BuildingService`, `NavigationService` desteklemiyor)
- **Dosya & Fonksiyonlar:** Yok
- **Config/Catalog:** Yok (`Config.BUILDINGS` içinde `Wall`/`Gate` yok)
- **Remote & İstemci:** Yok
- **Bağımlılıklar:** `MECH-003`, `MECH-027`, Köy Baskını (gelecek)
- **Veri Sahipliği:** N/A
- **Merge/NewWorld Davranışı:** N/A
- **Bilinen Riskler:** Mevcut oyunda güvenli köyler saldırıya kapalı olduğundan surların aktif bir savaş hedefi henüz bulunmuyor (yalnızca açık dünya/baskın tasarımıyla anlam kazanır).
- **Mevcut Testler:** Yok
- **Doğrulama Durumu:** **Uygulanmadı**.

### Kategori 6 — Kaynaklar ve Doğal Kaynak Bölgeleri

#### `MECH-011` — Tükenebilir Doğal Kaynaklar & Ortak Kaynak Bölgeleri
- **Oyuncu Amacı:** Köy içi ve ortak açık dünyadan Odun, Taş, Gıda ve Çağ 3 Demir Cevheri toplamak.
- **Beklenen Davranış:** `Tree(50)`, `Rock(60)`, `Farm(tükenmez)`, `IronVein(40, MinAge=3)`; atomik `Consume`, tükenince model/engel kalkması, yeni benzersiz ID ile respawn; `SharedForest`, `SharedQuarry`, `IronMine`.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `ResourceService`, `PlotService`, `NavigationService`
- **Dosya & Fonksiyonlar:** `ResourceService.luau` (`InitAllPlots`, `InitSharedRegions`, `Consume`, `CanPlayerAccess`, `FindReachableActive`, `IsInsideAnyPlot`, `IsOnProtectedRoad`)
- **Config/Catalog:** `Config.RESOURCES`, `Config.RESOURCE_TYPES`, `Config.REGIONS` (`SharedForest`, `SharedQuarry`, `IronMine`), `Config.PROTECTED_ROADS`
- **Remote & İstemci:** Dolaylı (`AssignWorker`, `SimpleWorkerAdjust`, `KingGather`, `IssueUnitCommand`)
- **Bağımlılıklar:** `MECH-002`, `MECH-019`
- **Veri Sahipliği:** Oturum bazlı dünya düğümleri (kalıcı kaydedilmez).
- **Merge/NewWorld Davranışı:** Ortak dünya düğümleri diğer oyuncular için kesintisiz sürer; kişisel plot düğümleri yeniden doğar.
- **Bilinen Riskler:** 4 gelişmiş oyuncunun `IronMine` talebi (`432 IronOre/dk`) teorik arzın (`120 IronOre/dk`) `3.60×` katı (`BALANCE_BACKLOG.md`).
- **Mevcut Testler:** `W1/W2` canlı testleri, `RunG7VerifySuite` (`G7_05`)
- **Doğrulama Durumu:** `Tree/Rock/Farm/SharedForest/SharedQuarry` **Canlı Studio Doğrulandı**; `IronMine/IronVein` **Studio Play Bekliyor**.

### Kategori 7 — İşçiler ve Otomasyon

#### `MECH-012` — İşçi Yetiştirme, Görev Otomasyonu & Yük Koruması
- **Oyuncu Amacı:** Nüfus kapasitesi dahilinde işçi yetiştirip sürekli kaynak toplamasını otomatikleştirmek.
- **Beklenen Davranış:** 5 sn eğitim kuyruğu (`civGeneration` bayat callback korumalı), `Idle → MovingToResource → Gathering → Returning → Deposit` + `WaitingForDropoff` yük koruması, kaynak tükenince otomatik yeni düğüme geçiş, Basit (`SimpleAutoBalance`/`SimpleWorkerAdjust`) + RTS emirleri.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `UnitService`, `EconomyService`, `BuildingService`, `ResourceService`, `NavigationService`, `ModifierService`
- **Dosya & Fonksiyonlar:** `UnitService.luau` (`InitPlayer`, `RecruitWorker`, `AssignWorker`, `SimpleAdjustResource`, `SimpleAutoBalance`, `IssueCommand`, `stepSimulation`)
- **Config/Catalog:** `Config.WORKER`, `ContentCatalog.WORKER_VARIANTS`
- **Remote & İstemci:** `RecruitWorker`, `AssignWorker`, `SimpleWorkerAdjust`, `SimpleAutoBalance`, `IssueUnitCommand`, `HUDController.client.luau` (`WorkerPanel`)
- **Bağımlılıklar:** `MECH-003`, `MECH-011`, `MECH-023`, `MECH-027`
- **Veri Sahipliği:** `ActiveCivilization.workers`
- **Merge/NewWorld Davranışı:** `STARTING_COUNT` (2) `StandardWorker` olarak sıfırlanır; eski eğitim kuyruğu `civGeneration` ile iptal edilir.
- **Bilinen Riskler:** `F08` (`OnSessionLost` `UnitService.SetPlayerFrozen` çağırmıyor); köyde tüm ağaç/kayalar tükendiğinde işçi ortak bölgeye kendiliğinden geçmez, yeniden doğuş bekler (`WaitingForResource`).
- **Mevcut Testler:** `T03`, `T04`, `T07`, `T08`, `RunG5VerifySuite`, `RunG5PerfAndBalance` (20 işçi 60 sn)
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı (S3..G5.4)** — `IronOre` toplama yolu **Studio Play Bekliyor (G7)**.

### Kategori 8 — Üretim Kampları

#### `MECH-013` — Açık Dünya Üretim Kampları & Tehdit Durum Makinesi
- **Oyuncu Amacı:** Ortak orman/maden/demir madenine kamp kurup teslimat mesafesini kısaltmak.
- **Beklenen Davranış:** `LumberCamp`, `MiningCamp`, `IronMiningCamp` (`MinAge=3`); işçi atama (uzman öncelikli), aç/kapat (`ToggleCampActive`), tehdit durum makinesi (`Safe/Threatened/UnderAttack/Recovering`), tehdit kalkınca yalnızca `active == true` kampların otomatik devamı.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `BuildingService`, `UnitService`, `CombatService`, `ResourceService`, `ModifierService`
- **Dosya & Fonksiyonlar:** `BuildingService.luau` (`TryPlaceWorldCamp`, `ToggleCampActive`, `UpdateCampThreatStates`), `UnitService.luau` (`CampAdjustWorker`), `CombatService.luau` (`CampAdjustGuard`, `AssignSoldierToCamp`)
- **Config/Catalog:** `Config.BUILDINGS.LumberCamp`, `MiningCamp`, `IronMiningCamp`, `Config.CAMP_THREAT`, `Config.CAMP_GUARD`
- **Remote & İstemci:** `PlaceWorldCamp`, `RelocatePendingCamp`, `CampAdjustWorker`, `CampAdjustGuard`, `AssignGuardsToCamp`, `ToggleCampActive`, `HUDController.client.luau` (`CampPanel`)
- **Bağımlılıklar:** `MECH-011`, `MECH-012`, `MECH-026`
- **Veri Sahipliği:** `ActiveCivilization.camps`
- **Merge/NewWorld Davranışı:** Sıfırlanır; kamp varyant koleksiyonu korunur.
- **Bilinen Riskler:** Savunmasız madenci kampı `CampRaider` altında `59/60 sn` üretim dışı kalıyor (`W5` canlı ölçüm).
- **Mevcut Testler:** `RunW4VerifySuite`, `RunW5VerifySuite`, `RunW5PlayableScenario`, `RunG54VerifySuite`, `RunG7VerifySuite`
- **Doğrulama Durumu:** `LumberCamp/MiningCamp` **Canlı Studio Doğrulandı**; `IronMiningCamp` **Studio Play Bekliyor**.

### Kategori 9 — Pasif Gelir ve Offline Ekonomi

#### `MECH-014` — Merkezi Pasif Altın Ekonomisi
- **Oyuncu Amacı:** `Taxation` açıldığında köy evlerinden sürekli pasif Altın kazanmak.
- **Beklenen Davranış:** Merkezi `1.0 sn` döngüde kesirli birikim (tick aralığından bağımsız), `House Lv.1/2/3 = 5/10/15 Gold/dk`, `TaxEfficiency`, `MerchantKing`, Ev varyantları ve `TradeOutpost` ile toplamsal artış; oran değişmeden önce `FlushNow`; offline Altın kapalı.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `PassiveIncomeService`, `BuildingService`, `SkillService`, `ModifierService`, `EconomyService`
- **Dosya & Fonksiyonlar:** `PassiveIncomeService.luau` (`InitPlayer`, `StepPlayer`, `FlushNow`, `GetRateSummary`, `Start`)
- **Config/Catalog:** `Config.PASSIVE_INCOME`, `Config.BUILDINGS.House.passiveIncome`, `Config.SKILLS.Taxation`, `TaxEfficiency`
- **Remote & İstemci:** `StateUpdated` (`passiveGold`), `HUDController.client.luau` (üst bar Altın hızı)
- **Bağımlılıklar:** `MECH-003`, `MECH-018`
- **Veri Sahipliği:** `ActiveCivilization.passiveIncome.fractionalGold`
- **Merge/NewWorld Davranışı:** `FlushNow` sonrası sıfırlanır (`fractionalGold = 0`).
- **Bilinen Riskler:** Yok (`TradeOutpost` `FlushNow` bağlandı).
- **Mevcut Testler:** `RunP2VerifySuite` (`P2-T01..T22`), `RunG54VerifySuite`, `RunG8VerifySuite`
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı (P2..M2)** — `TradeOutpost` entegrasyonu **Studio Play Bekliyor (G8)**.

#### `MECH-015` — Çevrim Dışı (Offline) Kazanç Politikası
- **Oyuncu Amacı:** Oyundan ayrılıp döndüğünde sınırlı çevrim dışı gıda kazancı elde etmek.
- **Beklenen Davranış:** Yalnızca tükenmez `Food` (`%50` verim, maks `8 saat`), `LoadPlayer` `UpdateAsync` içinde atomik `lastOfflineRewardedAt`/`lastOfflineCivRunId` damgası; tükenebilir (`Wood/Stone/IronOre`), `Gold` ve işlenmiş (`Iron`) offline üretimi kesinlikle kapalı.
- **Uygulama Durumu:** `IMPLEMENTED` *(sınırlı politika)*
- **İlgili Servisler:** `PlayerStateService`, `EconomyService`
- **Dosya & Fonksiyonlar:** `PlayerStateService.luau` (`computeOfflineGain`, `ComputeOfflineGain`, `LoadPlayer`)
- **Config/Catalog:** `Config.OFFLINE`, `Config.RESOURCES.*.OfflinePolicy`
- **Remote & İstemci:** `StateUpdated` (`offlineGain`), `HUDController.client.luau` bildirim
- **Bağımlılıklar:** `MECH-001`, `MECH-012`
- **Veri Sahipliği:** `ActiveCivilization.lastOfflineRewardedAt`, `lastOfflineCivRunId`
- **Merge/NewWorld Davranışı:** Yeni `civilizationRunId` damgalanır; eski medeniyetin offline Gıdası yeniye taşınmaz.
- **Bilinen Riskler:** Uzun vadede çevrim dışı pasif Altın/Odun/Taş beklentisi kullanıcı kararında.
- **Mevcut Testler:** `TestOfflineMath`, `RunW6VerifySuite` (`W6-T20`, `W6-T21`)
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı (W1.1/W6)**.

### Kategori 10 — Ticaret ve Kaynak Cüzdanı

#### `MECH-016` — Veri Odaklı Çoklu Kaynak Cüzdanı & Ticaret Merkezi (`Market`)
- **Oyuncu Amacı:** 6 kaynağı (`Wood`, `Stone`, `Food`, `Gold`, `IronOre`, `Iron`) güvenli yönetmek ve `Market` üzerinden 10'lu sabit paket NPC alım/satımı yapmak.
- **Beklenen Davranış:** Atomik `TrySpend`/`AddResources` (negatif/`NaN`/`Inf`/bilinmeyen reddi), `Market` (`Çağ 2`, `100W+60S`), `buyGold = 2× sellGold` (sıfır arbitraj), Çağ 3 Demir kapısı, `requestId` + `civilizationRunId` dedup.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `EconomyService`, `TradeService`, `BuildingService`, `PlayerStateService`
- **Dosya & Fonksiyonlar:** `EconomyService.luau` (`TrySpend`, `AddResources`, `RestoreWalletSnapshot`), `TradeService.luau` (`ExecuteTrade`, `GetSummary`)
- **Config/Catalog:** `Config.RESOURCES`, `Config.CURRENCIES`, `Config.TRADE`, `Config.BUILDINGS.Market`
- **Remote & İstemci:** `ExecuteTrade`, `HUDController.client.luau` (`TradeProdPanel`)
- **Bağımlılıklar:** `MECH-003`, `MECH-019`
- **Veri Sahipliği:** `ActiveCivilization.resources`
- **Merge/NewWorld Davranışı:** Başlangıç kaynaklarına (`60W/20S/40F/0G/0IO/0I`) sıfırlanır.
- **Bilinen Riskler:** `F11` (`TradeService.CleanupPlayer` `WorldSessionService` resetinde çağrılmıyor — dedup key `civRunId` içerdiğinden fonksiyonel hata yok ama RAM temizliği eksik); işlenmiş 1 Demir satışı (`2.0G`) ham girdisinden (`3.2G`) düşük.
- **Mevcut Testler:** `RunP2VerifySuite`, `RunG7VerifySuite` (`G7_01`, `G7_02`, `G7_03`)
- **Doğrulama Durumu:** Temel 4 kaynak **Canlı Studio Doğrulandı**; `IronOre/Iron` ve `TradeService` **Studio Play Bekliyor (G7)**.

### Kategori 11 — İşlenmiş Kaynak Üretimi

#### `MECH-017` — Tarif Tabanlı Üretim (`IronSmelter` & `ProductionService`)
- **Oyuncu Amacı:** Çağ 3'te `3 IronOre + 2 Wood → 1 Iron` (`10 sn`) eriterek teknoloji ve ileri ekonomiyi beslemek.
- **Beklenen Davranış:** Merkezi `0.5 sn` döngü, atomik tek girdi kesimi, doğrulanmış `AddResources` çıktısı (başarısızlıkta `OutputPending` koruması — G8.0), `Pause/Resume`, kayıt/yeniden yüklemede ilerleme & `OutputPending` devamı, bayat `civRunId`/`civGen` reddi, offline üretim kapalı.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `ProductionService`, `EconomyService`, `BuildingService`, `ModifierService`, `SkillService`
- **Dosya & Fonksiyonlar:** `RecipeCatalog.luau`, `ProductionService.luau` (`StartJob`, `PauseJob`, `ResumeJob`, `tryDeliverJobOutput`, `stepPlayerJobs`, `Serialize`, `InitPlayer`)
- **Config/Catalog:** `RecipeCatalog.RECIPES.SmeltIron`, `Config.BUILDINGS.IronSmelter`
- **Remote & İstemci:** `StartProductionJob`, `PauseProductionJob`, `ResumeProductionJob`, `HUDController.client.luau` (`TradeProdPanel`)
- **Bağımlılıklar:** `MECH-003`, `MECH-011`, `MECH-016`, `MECH-018`
- **Veri Sahipliği:** `ActiveCivilization.productionJobs`
- **Merge/NewWorld Davranışı:** `productionJobs = {}` sıfırlanır; freeze & stale-civ koruması aktif.
- **Bilinen Riskler:** `F04` (`deliveredJobIds` sınırsız bellek büyümesi); şu an yalnızca tek tarif (`SmeltIron`) mevcut.
- **Mevcut Testler:** `RunG7VerifySuite` (`G7_06`, `G7_07`, `G7_10`), `RunG8VerifySuite` (`G8_01`)
- **Doğrulama Durumu:** **Studio Play Bekliyor (G7/G8 — yalnızca Rojo & offline Python)**.

### Kategori 12 — Skill Tree ve Teknolojiler

#### `MECH-018` — Civilization Skill Tree & Çağ 3 Teknolojileri
- **Oyuncu Amacı:** Mevcut medeniyette üretim, inşaat, ekonomi ve ordu verimini artırmak.
- **Beklenen Davranış:** 12 veri odaklı düğüm (`WoodGatherSpeed`, `MiningSpeed`, `WorkerCarryCapacity`, `HouseCapacity`, `Taxation`, `TaxEfficiency`, `ArcheryDamage`, `TowerEngineering`, `MagicMastery`, `ArcaneEngineering`, `IronExtraction`, `SmeltingEfficiency`, `SmelterCapacity` — 13 düğüm), `MinAge + MinMerge` + ön koşul kontrolü, `ModifierService` toplamsal/sınırlı birleştirme.
- **Uygulama Durumu:** `IMPLEMENTED` *(not: `Luck` kategorisi tasarımda tanımlı ancak henüz 0 düğüm var)*
- **İlgili Servisler:** `SkillService`, `ModifierService`, `EconomyService`, `CombatService`
- **Dosya & Fonksiyonlar:** `SkillService.luau` (`TryUpgrade`, `GetLevel`, `GetSummary`), `ModifierService.luau`, `SkillTreeUI.luau`
- **Config/Catalog:** `Config.SKILL_CATEGORIES`, `Config.SKILLS` (13 düğüm)
- **Remote & İstemci:** `UpgradeSkill`, `SkillTreeUI.luau`
- **Bağımlılıklar:** `MECH-016`, `MECH-019`, `MECH-020`
- **Veri Sahipliği:** `ActiveCivilization.civilizationSkills`
- **Merge/NewWorld Davranışı:** Tüm seviyeler `0`'a sıfırlanır (Merge/Çağ açılımı kalıcı hak olarak kalır).
- **Bilinen Riskler:** `Luck` kategorisi boş; `MagicMastery/ArcaneEngineering/IronExtraction/SmeltingEfficiency/SmelterCapacity` canlı test bekliyor.
- **Mevcut Testler:** `RunP2VerifySuite`, `RunM1VerifySuite`, `RunM2VerifySuite`, `RunM3VerifySuite`, `RunG7VerifySuite`
- **Doğrulama Durumu:** İlk 8 düğüm (`P1..M2`) **Canlı Studio Doğrulandı**; son 5 düğüm (`M3/G7`) **Studio Play Bekliyor**.

### Kategori 13 — Çağ İlerlemesi

#### `MECH-019` — Veri Odaklı Çağ Atlama (`Çağ 1 → 2 → 3`, `Çağ 4` Kapalı)
- **Oyuncu Amacı:** Medeniyet teknolojisini Yerleşim → Krallık → Demir Çağı'na taşımak.
- **Beklenen Davranış:** `EvaluateNextAge` gereksinim kontrolü (bina, kamp, yetenek, kaynak), `expectedCurrentAge` + `expectedSourceCivId` korumalı atomik `TryAdvanceAge`, Kale görseli güncellemesi, Çağ 4 engeli.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `PlayerStateService`, `EconomyService`, `BuildingService`, `SkillService`, `PlotService`
- **Dosya & Fonksiyonlar:** `PlayerStateService.luau` (`EvaluateNextAge`, `TryAdvanceAge`, `GetAge`)
- **Config/Catalog:** `Config.AGES[1..3]`
- **Remote & İstemci:** `AdvanceAge`, `HUDController.client.luau` (`AdvanceAgeButton`, `nextAgeInfoLbl`)
- **Bağımlılıklar:** `MECH-003`, `MECH-013`, `MECH-016`, `MECH-018`
- **Veri Sahipliği:** `ActiveCivilization.age`
- **Merge/NewWorld Davranışı:** `Age = 1` olarak sıfırlanır (Merge'den bağımsızdır).
- **Bilinen Riskler:** Çağ 2→3 geçişi henüz canlı Studio Play'de denenmedi.
- **Mevcut Testler:** `S4`, `RunG7VerifySuite` (`G7_04`, `G7_10`)
- **Doğrulama Durumu:** Çağ 1→2 **Canlı Studio Doğrulandı**; Çağ 2→3 **Studio Play Bekliyor (G7)**.

### Kategori 14 — Merge İlerlemesi

#### `MECH-020` — Çok Seviyeli Merge Sistemi (`Merge 0 → 1 → 2 → 3`, `Merge 4` Kapalı)
- **Oyuncu Amacı:** Hedefleri tamamlayıp medeniyeti sıfırlayarak Süvari (M1), Okçu/Kule (M2), Büyücü/Büyü Kulesi (M3) içeriklerini kalıcı açmak.
- **Beklenen Davranış:** Sunucu gereksinim doğrulaması, açık onay + `transitionId` + `expectedSourceCivId`, geçiş kilidi altında yeniden doğrulama, tek atomik `UpdateAsync` (`Committed | DefinitiveFailure | Unknown`), kalıcı profil koruması.
- **Uygulama Durumu:** `DISABLED` *(kod tam uygulanmış; Studio'da açık, üretimde `ALLOW_MERGE_IN_PROD = false` bilinçli kapalı)*
- **İlgili Servisler:** `MergeService`, `WorldSessionService`, `PlayerStateService`
- **Dosya & Fonksiyonlar:** `MergeService.luau` (`EvaluateNextMerge`, `RequestMerge`, `GetSummary`), `WorldSessionService.luau` (`ExecuteMergeTransition`)
- **Config/Catalog:** `Config.MERGE_TIERS[1..3]`, `Config.WORLD_SESSION.ALLOW_MERGE_IN_PROD = false`
- **Remote & İstemci:** `RequestMergeSummary`, `RequestMerge`, `HUDController.client.luau` (`MergePanel`, `ConfirmMergeModal`)
- **Bağımlılıklar:** `MECH-001`, `MECH-019`, `MECH-043`
- **Veri Sahipliği:** `PersistentProfile.mergeCount` & `permanentUnlocks`
- **Merge/NewWorld Davranışı:** Merge `+1` artırır; NewWorld artırmaz.
- **Bilinen Riskler:** Gerçek yayımlanmış cross-server Teleport doğrulanmadı; `Merge 3` canlı Studio Play'de test edilmedi.
- **Mevcut Testler:** `RunM1VerifySuite`, `RunM1PlayableScenario`, `RunM2VerifySuite`, `RunM3VerifySuite`
- **Doğrulama Durumu:** `Merge 0→1→2` **Canlı Studio Doğrulandı**; `Merge 2→3` **Studio Play Bekliyor**; üretim cross-server **Doğrulanmadı**.

### Kategori 15 — RNG ve İçerik Kataloğu

#### `MECH-021` — Birleşik İçerik Kataloğu, Roll Tabloları & Shard Sistemi
- **Oyuncu Amacı:** Şeffaf olasılıklı çekilişler yapmak ve tekrar eden içeriklerden kazanılan Parçalarla (Shard) hedef varyantları doğrudan açmak.
- **Beklenen Davranış:** 7 nadirlik, 13 banner, `ValidateTableDef`, transactional rollback, `tableId:civRunId:requestId` dedup, kilitli/devre dışı öğelerin oran havuzundan elenmesi, evrensel `UnlockWithShards`, istemci `rngFn` izolasyonu.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `RNGService`, `EconomyService`, `PlayerStateService`
- **Dosya & Fonksiyonlar:** `ContentCatalog.luau` (`ComputeTableOdds`, `PickWeightedEntry`, `ComputeCollectionCompletion`), `RNGService.luau` (`RollTable`, `UnlockWithShards`, `PreviewMobLoot`, `ApplyPreRolledLoot`, `RollbackLootAndShards`)
- **Config/Catalog:** `ContentCatalog.RARITIES`, `TABLES` (13 banner), `KEEP_VARIANTS` (3)
- **Remote & İstemci:** `RollKeepVariant`, `RollTable`, `EquipKeepVariant`, `UnlockVariantWithShards`, `RollEquipment`, `CollectionUI.luau`
- **Bağımlılıklar:** `MECH-016`, `MECH-020`
- **Veri Sahipliği:** `PersistentProfile.rng` (`collection`, `shards`, `activeVariant`)
- **Merge/NewWorld Davranışı:** Tamamen korunur.
- **Bilinen Riskler:** Ucuz banner (`KeepVariantBanner` `1.95G/Shard`) vs pahalı banner (`MageTowerBanner` `11.10G/Shard`) duplicate Shard arbitrajı (`5.69×` fark — `BALANCE_BACKLOG.md`).
- **Mevcut Testler:** `RunG5VerifySuite`, `RunM2RngDist`, `RunM3RngDist`
- **Doğrulama Durumu:** 11 banner (`G5..M2`) **Canlı Studio 10k RNG Doğrulandı**; `MageBanner`/`MageTowerBanner` **Studio Play Bekliyor (offline 10k yapıldı)**.

### Kategori 16 — Kral Koleksiyonu ve Ekipman

#### `MECH-022` — Kral Koleksiyonu & Silah/Zırh Ekipmanları
- **Oyuncu Amacı:** Farklı Kral nadirlikleri ve kılıç/zırh kuşanarak ekonomi veya savaş stratejisini şekillendirmek.
- **Beklenen Davranış:** 6 Kral (`VillageKing..RoyalKing`), 3 Silah, 3 Zırh; Kral değişimi yalnızca güvenli köyde (`IsKingInSafeVillage`), değişim öncesi `FlushNow`, ücretsiz can dolumu yok, `CombatService.RefreshSoldierStats` istiflenmeden günceller.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `RNGService`, `KingService`, `ModifierService`, `PassiveIncomeService`, `CombatService`
- **Dosya & Fonksiyonlar:** `RNGService.luau` (`EquipKing`, `EquipItem`), `KingService.luau` (`IsKingInSafeVillage`, `ApplyKingVariantVisual`, `RefreshStats`)
- **Config/Catalog:** `ContentCatalog.KINGS` (6), `ContentCatalog.EQUIPMENT` (6)
- **Remote & İstemci:** `EquipKing`, `EquipItem`, `CollectionUI.luau`, `HUDController.client.luau` (`EquipPanel`)
- **Bağımlılıklar:** `MECH-021`, `MECH-028`
- **Veri Sahipliği:** `PersistentProfile.rng.activeKing` & `equipped`
- **Merge/NewWorld Davranışı:** Tamamen korunur.
- **Bilinen Riskler:** Ekipman değişimi (`EquipItem`) güvenli köy kontrolü yapmıyor (ancak `RefreshStats` can iyileştirmediğinden sömürü sınırlı; Encounter içinde silah/zırh değiştirilebilmesi denge açısından incelenmeli).
- **Mevcut Testler:** `G4`, `RunG5VerifySuite` (`T11..T14`), `RunG6VerifySuite`
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı (G4/G5.1)**.

### Kategori 17 — İşçi Koleksiyonu

#### `MECH-023` — İşçi Varyant Koleksiyonu
- **Oyuncu Amacı:** Uzman işçi varyantları açıp nüfus/maliyet ödeyerek yüksek verimli işçiler yetiştirmek.
- **Beklenen Davranış:** 5 varyant (`StandardWorker..MasterWorker`), roll ücretsiz NPC doğurmaz, işçi-bazlı izole toplama/taşıma bonusları, kamp atamasında uzman önceliği.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `RNGService`, `UnitService`, `ModifierService`
- **Dosya & Fonksiyonlar:** `UnitService.luau` (`RecruitWorker`, `CampAdjustWorker`), `ModifierService.luau` (`GetWorkerVariantGatherBonus`, `GetWorkerVariantCarryBonus`)
- **Config/Catalog:** `ContentCatalog.WORKER_VARIANTS` (5), `WorkerBanner`
- **Remote & İstemci:** `RecruitWorker`, `CollectionUI.luau`, `HUDController.client.luau` (`WorkerVariantSelectButton`)
- **Bağımlılıklar:** `MECH-012`, `MECH-021`
- **Veri Sahipliği:** Sahiplik `PersistentProfile.rng.collection`; aktif işçiler `ActiveCivilization.workers`
- **Merge/NewWorld Davranışı:** Koleksiyon korunur; canlı işçiler `StandardWorker`'a sıfırlanır.
- **Bilinen Riskler:** Mevcut işçiyi terfi ettirme/kovma yok; kapasite doluyken yeni açılan özel işçi yetiştirilemez (ev artışı gerekir).
- **Mevcut Testler:** `RunG5VerifySuite` (`T15..T29`), `RunG5PlayableScenario`, `RunG5ProductionCompare`
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı (G5.2)**.

### Kategori 18 — Asker Koleksiyonu

#### `MECH-024` — Asker Varyant Koleksiyonu (Piyade / Süvari / Okçu / Büyücü)
- **Oyuncu Amacı:** Her temel asker sınıfında özel istatistikli varyantlar açıp eğitmek.
- **Beklenen Davranış:** 4 sınıfta 20 varyant (`Infantry/Cavalry/Archer/Mage` × 5), roll ücretsiz asker vermez, sınıfın bina & Merge kilidini aşmaz, maliyet ölçekli (`KeepMult × VariantMult`), ölüm koleksiyonu silmez.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `RNGService`, `CombatService`, `ModifierService`
- **Dosya & Fonksiyonlar:** `CombatService.luau` (`TrainSoldier`, `RefreshSoldierStats`), `ModifierService.luau` (`GetSoldierEffectiveStats`, `GetSoldierTrainingCost`)
- **Config/Catalog:** `ContentCatalog.SOLDIER_VARIANTS` (20), 4 asker banner'ı
- **Remote & İstemci:** `TrainSoldier`, `CollectionUI.luau`, `HUDController.client.luau` (`ArmyPanel`)
- **Bağımlılıklar:** `MECH-021`, `MECH-026`
- **Veri Sahipliği:** Sahiplik `PersistentProfile`; yaşayan birimler `ActiveCivilization.combat.soldiers`
- **Merge/NewWorld Davranışı:** Koleksiyon korunur; ordu sıfırlanır.
- **Bilinen Riskler:** Büyücü varyantları canlı Studio Play'de test edilmedi; `F10` (`ensureProfileDefaults` M2/M3 standartlarını eksik listeliyor, `RNGService.InitPlayer` tamamlıyor).
- **Mevcut Testler:** `RunG53VerifySuite`, `RunM2VerifySuite`, `RunM3VerifySuite`
- **Doğrulama Durumu:** Piyade/Süvari/Okçu **Canlı Studio Doğrulandı**; Büyücü **Studio Play Bekliyor (M3)**.

### Kategori 19 — Bina Koleksiyonu

#### `MECH-025` — Bina, Kamp & Kule Varyant Koleksiyonu
- **Oyuncu Amacı:** Ev, Oduncu/Madenci Kampı, Okçu/Büyü Kulesi varyantlarıyla köy/savunma verimini artırmak.
- **Beklenen Davranış:** 21 varyant (`House` 5, `LumberCamp` 3, `MiningCamp` 3, `ArcherTower` 5, `MageTower` 5), ortak bina limitlerini paylaşır, roll ücretsiz bina üretmez, `pendingPlacement` ve yükseltmede varyant korunur.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `RNGService`, `BuildingService`, `ModifierService`, `PassiveIncomeService`
- **Dosya & Fonksiyonlar:** `BuildingService.luau` (`TryPlaceBuilding`, `TryPlaceWorldCamp`, `TryPlaceDefenseStructure`), `ModifierService.luau` (`GetBuildingBuildCost`, `GetBuildingPopulationBonus`, `GetBuildingPassiveGoldRate`, `GetCampWorkerCapacity`, `GetTowerEffectiveStats`)
- **Config/Catalog:** `ContentCatalog.BUILDING_VARIANTS` (21), 5 bina banner'ı
- **Remote & İstemci:** `PlaceBuilding`, `PlaceWorldCamp`, `PlaceDefenseStructure`, `CollectionUI.luau`, `HUDController.client.luau`, `InputController.client.luau`
- **Bağımlılıklar:** `MECH-003`, `MECH-009`, `MECH-013`, `MECH-021`
- **Veri Sahipliği:** Sahiplik `PersistentProfile`; fiziksel yapılar `ActiveCivilization`
- **Merge/NewWorld Davranışı:** Koleksiyon korunur; fiziksel yapılar sıfırlanır.
- **Bilinen Riskler:** `MECH-008` (Yıkma) olmadığından bina limiti dolduğunda yeni varyantlar eski medeniyette kurulamaz; `IronMiningCamp`/`IronSmelter` varyantları henüz yok.
- **Mevcut Testler:** `RunG54VerifySuite`, `RunM2VerifySuite`, `RunM3VerifySuite`
- **Doğrulama Durumu:** Ev/Kamp/Okçu Kulesi **Canlı Studio Doğrulandı**; `MageTower` varyantları **Studio Play Bekliyor**.

### Kategori 20 — Asker Eğitimi ve Yönetimi

#### `MECH-026` — Ordu Eğitimi, Kamp Muhafızlığı, Menzilli & AoE Savaş
- **Oyuncu Amacı:** Piyade, Süvari, Okçu ve Büyücü eğitip kampları korumak ve açık dünya düşmanlarıyla savaşmak.
- **Beklenen Davranış:** Kapasite/bina/Merge/maliyet kontrolü, `CombatService` merkezi `Heartbeat` savaş döngüsü, kamp muhafızlığı (maks 5/kamp), menzilli Raycast LoS, paylaşımlı `ApplyAreaDamage` (maks 4 hedef, `0.60x` ikincil, deterministik bağ-bozma).
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `CombatService`, `BuildingService`, `ModifierService`, `NavigationService`, `EconomyService`
- **Dosya & Fonksiyonlar:** `CombatService.luau` (`TrainSoldier`, `AttackCamp`, `AssignSoldierToCamp`, `ApplyAreaDamage`, `SelectAreaSecondaryTargets`, `HasRangedLineOfSight`, `stepCombat`)
- **Config/Catalog:** `Config.SOLDIER_TYPES`, `Config.CAMP_GUARD`
- **Remote & İstemci:** `TrainSoldier`, `AttackCamp`, `CampAdjustGuard`, `AssignGuardsToCamp`, `IssueUnitCommand`, `HUDController.client.luau` (`ArmyPanel`)
- **Bağımlılıklar:** `MECH-003`, `MECH-020`, `MECH-027`
- **Veri Sahipliği:** `ActiveCivilization.combat.soldiers`
- **Merge/NewWorld Davranışı:** Sıfırlanır.
- **Bilinen Riskler:** `F02` (WorldBoss asker saldırısı `CombatService` döngüsünden ayrı, `HoldPosition`/muhafızlık tanımıyor); `F03` (`GetAssignedTerritoryGuardCount` mesafe kontrolsüz); `F08` (`OnSessionLost` freeze eksik).
- **Mevcut Testler:** `RunW4VerifySuite`, `RunM1VerifySuite`, `RunG53VerifySuite`, `RunM2VerifySuite`, `RunM3VerifySuite`
- **Doğrulama Durumu:** Piyade/Süvari/Okçu/Kamp Muhafızı **Canlı Studio Doğrulandı**; Büyücü & `ApplyAreaDamage` & `provokedChase` **Studio Play Bekliyor**.

### Kategori 21 — Navigasyon ve RTS Emirleri

#### `MECH-027` — Dünya-Geneli 8 Yönlü A\* Navigasyon & Ortak Emir Hattı
- **Oyuncu Amacı:** İşçi ve askerlerin engellerin etrafından dolanmasını ve hem Basit hem RTS kontrolle yönetilmesini sağlamak.
- **Beklenen Davranış:** `CELL=6` (`[-180, +180]`), `avoidSafePlots`, dinamik engel sürümleme (`navVersion`), ulaşılamayan hedef backoff'u; `UnitCommands` (`Move/Gather/Attack/Stop/Return/HoldPosition/ResumeAuto`), manuel emrin otomasyona üstünlüğü.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `NavigationService`, `UnitService`, `CombatService`, `PlotService`
- **Dosya & Fonksiyonlar:** `NavigationService.luau` (`ComputePath`, `FollowPath`, `SetObstacle`, `IsPathBlocked`), `UnitCommands.luau`, `InputController.client.luau`
- **Config/Catalog:** `Config.WORLD_BOUNDS`, `UnitCommands.Type`, `UnitCommands.Source`
- **Remote & İstemci:** `IssueUnitCommand`, `InputController.client.luau` (kutu seçimi, Shift, sağ tık, `X`)
- **Bağımlılıklar:** `MECH-002`
- **Veri Sahipliği:** Çalışma zamanı grid ve yolları
- **Merge/NewWorld Davranışı:** Oyuncu plot engelleri yenilenir.
- **Bilinen Riskler:** `F02` nedeniyle `HoldPosition`/`Stop` emri `WorldBossService` otomatik asker saldırısını durdurmuyor.
- **Mevcut Testler:** `G1`, `F1`, `F2`, `RunW41VerifyRefinements`, `RunW4Perf60s`, `RunM2Perf60s`
- **Doğrulama Durumu:** **Canlı Studio Doğrulandı (F1..M2)**.

### Kategori 22 — Kral Hareketi ve Savaş Yetenekleri

#### `MECH-028` — 2.5D Playable King Hareket, Toplama & 5 Aktif Yetenek
- **Oyuncu Amacı:** Hükümdarı doğrudan yönetip toplama yapmak, açık dünyada ve zindanlarda aktif savaşmak.
- **Beklenen Davranış:** `WASD` hareketi + çarpışma kaydırması + 1.5 sn girdi kesintisi, `E` toplama, 5 sunucu otoriteli yetenek (`BasicAttack`, `HeavyAttack` 1.8x/6s, `Dash` 8 stud/5s engel kontrollü/immünitesiz, `AreaStrike` 6r/4t/10s, `Guard` %50 DR/3s/15s istiflenmez), `CombatContext` (`World | Encounter`), güvenli köy `5 HP/sn` iyileşme (ücretsiz tam iyileşme yok).
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `KingService`, `ModifierService`, `CombatService`, `ResourceService`, `EncounterService`, `WorldBossService`
- **Dosya & Fonksiyonlar:** `KingService.luau` (`UseAbility`, `DamageKing`, `TryGatherNearest`, `SetMoveInput`, `EnterEncounterContext`, `ExitEncounterContext`, `stepKings`)
- **Config/Catalog:** `Config.KING_COMBAT`, `Config.KING_ABILITIES`
- **Remote & İstemci:** `KingMoveInput`, `KingGather`, `KingAttack`, `KingUseAbility`, `HUDController.client.luau` (yetenek çubuğu `1–4`), `InputController.client.luau`
- **Bağımlılıklar:** `MECH-022`, `MECH-029`
- **Veri Sahipliği:** Çalışma zamanı konum/can/CD; statlar kalıcı profil + ekipmandan türetilir.
- **Merge/NewWorld Davranışı:** Kral plot'ta yeniden doğar; ekipman/seviye/Kral varyantı korunur.
- **Bilinen Riskler:** `KingMoveInput` RemoteEvent'i yalnızca `IsSessionActive` kontrol ediyor (`IsInitialized`/`IsTransitionUnknown` eklenebilir); G6 yetenekleri (`Dash` Raycast, `AreaStrike`, `Guard`) canlı Studio Play'de test edilmedi.
- **Mevcut Testler:** `F4`, `G0`, `G2`, `RunG6VerifySuite` (`G6_01..G6_04`)
- **Doğrulama Durumu:** Temel hareket/toplama/saldırı **Canlı Studio Doğrulandı**; G6 5 yetenek & WorldBoss kancası **Studio Play Bekliyor**.

### Kategori 23 — XP ve Oyuncu Seviyesi

#### `MECH-029` — Kalıcı XP & Oyuncu Seviyesi (`Lv.1..50`)
- **Oyuncu Amacı:** Aktif Kral oynanışıyla kalıcı seviye atlayıp sınırlı (`+%0.5/lv`, tavan `+%25`) temel Kral hasar/can bonusu kazanmak.
- **Beklenen Davranış:** `100 + 50×(lv-1)` XP eğrisi, çoklu seviye artışı, maks Lv.50, seviye atlamada ücretsiz iyileşme yok; yalnızca aktif Kral öldürmesi (`15 XP`), Dungeon, BattleTower ve Dünya Bossu aktif Kral hasarı XP üretir (asker/kule = `0 XP`).
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `PlayerStateService`, `ModifierService`, `KingService`, `CombatService`, `EncounterService`, `WorldBossService`
- **Dosya & Fonksiyonlar:** `PlayerStateService.luau` (`AddPlayerXP`, `GetPlayerLevel`, `GetPlayerXP`), `ModifierService.luau` (`GetPlayerLevelBonus`)
- **Config/Catalog:** `Config.PLAYER_LEVEL`
- **Remote & İstemci:** `StateUpdated` (`progression`), `HUDController.client.luau`
- **Bağımlılıklar:** `MECH-001`, `MECH-028`
- **Veri Sahipliği:** `PersistentProfile.playerLevel`, `playerXP`
- **Merge/NewWorld Davranışı:** Tamamen korunur.
- **Bilinen Riskler:** Canlı Studio Play & DataStore reload doğrulanmadı.
- **Mevcut Testler:** `RunG6VerifySuite` (`G6_03`), `RunG8VerifySuite` (`G8_07`)
- **Doğrulama Durumu:** **Studio Play Bekliyor (G6/G8)**.

### Kategori 24 — PvE Düşmanları

#### `MECH-030` — Açık Dünya PvE Düşmanları & Kişisel Haydut Kampı
- **Oyuncu Amacı:** Keşif mobları (`Slime`, `ForestSlime`, `QuarrySlime`), kamp yağmacıları (`CampRaiderForest`, `CampRaiderQuarry`), karakol muhafızları (`TerritoryGuard`) ve kişisel `EnemyCamp` ile savaşmak.
- **Beklenen Davranış:** Atomik tek ölüm ödülü, `spawnGen` koruması, güvenli plot kaçınmalı A\*, `provokedChase` (menzil dışı vuruşa karşılık), kişisel `EnemyCamp` fethi (Merge gereksinimi, diğer oyuncuları etkilemez).
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `CombatService`, `RNGService`, `EconomyService`, `NavigationService`
- **Dosya & Fonksiyonlar:** `CombatService.luau` (`DamageMob`, `SpawnManagedMob`, `stepCombat`)
- **Config/Catalog:** `Config.ENEMY_CAMP`, `Config.ENEMIES` (6 düşman türü)
- **Remote & İstemci:** `AttackCamp`, `IssueUnitCommand`, `KingAttack`
- **Bağımlılıklar:** `MECH-026`, `MECH-027`, `MECH-028`
- **Veri Sahipliği:** `ActiveCivilization.combat.campConquered`; açık dünya mobları oturum bazlı.
- **Merge/NewWorld Davranışı:** `campConquered = false` sıfırlanır.
- **Bilinen Riskler:** `provokedChase` (M3.1) ve `TerritoryGuard` (G8.1) canlı Studio Play'de test edilmedi.
- **Mevcut Testler:** `S5`, `G2`, `RunW4VerifySuite`, `RunW5VerifySuite`, `RunM2VerifySuite`, `RunG8VerifySuite`
- **Doğrulama Durumu:** `Slime/ForestSlime/QuarrySlime/CampRaider/EnemyCamp` **Canlı Studio Doğrulandı**; `provokedChase` & `TerritoryGuard` **Studio Play Bekliyor**.

### Kategori 25 — Dungeon

#### `MECH-031` — İzole Solo Dungeon (`BanditHideout`)
- **Oyuncu Amacı:** Aktif Kral ile 3 aşamalı izole zindanı temizleyip kaynak, Parça, XP ve ekipman şansı kazanmak.
- **Beklenen Davranış:** Çağ `>= 2`, 4 izole arena slotu (`X = 480 + (slot-1)*120`), 3 aşama (`Bandit`, `EliteBandit`, `BanditLeader`), `120 sn` kalıcı cooldown, deterministik ön-çekilişli ganimet + geri alma + `SavePlayer`/`VerifyAuthoritativeRecord`.
- **Uygulama Durumu:** `DISABLED` *(kod tam uygulanmış; Studio'da açık, üretimde `ALLOW_ENCOUNTERS_IN_PROD = false` bilinçli kapalı)*
- **İlgili Servisler:** `EncounterService`, `KingService`, `PlayerStateService`, `RNGService`, `EconomyService`
- **Dosya & Fonksiyonlar:** `EncounterCatalog.luau` (`BanditHideout`), `EncounterService.luau` (`StartEncounter`, `LeaveEncounter`, `defaultGrantCompletionReward`, `stepEncounters`)
- **Config/Catalog:** `EncounterCatalog.ARENA`, `EncounterCatalog.ENCOUNTERS.BanditHideout`, `Config.WORLD_SESSION.ALLOW_ENCOUNTERS_IN_PROD = false`
- **Remote & İstemci:** `StartEncounter`, `LeaveEncounter`, `RequestEncounterState`, `HUDController.client.luau` (`EncounterPanel`)
- **Bağımlılıklar:** `MECH-028`, `MECH-029`, `MECH-033`
- **Veri Sahipliği:** `PersistentProfile` (`encounterFirstClears`, `recentRewardIds`, `encounterCooldowns`)
- **Merge/NewWorld Davranışı:** Aktif Encounter sırasında Merge/NewWorld reddedilir; ilk tamamlamalar & cooldown kalıcıdır.
- **Bilinen Riskler:** `F05` (`SavePlayer` öncesi ani sunucu çökmesinde dar kalıcılık penceresi); tekrar Shard hızı (`6.0/dk`) `BattleTower`'dan yüksek (`BALANCE_BACKLOG.md`).
- **Mevcut Testler:** `RunG6VerifySuite` (`G6_05..G6_15`), `RunG7VerifySuite` (`G7_09`)
- **Doğrulama Durumu:** **Studio Play Bekliyor (G6/G6.4)**.

### Kategori 26 — BattleTower

#### `MECH-032` — 5 Katlı Savaş Kulesi (`BattleTower`)
- **Oyuncu Amacı:** Merge 1 + Çağ 2 sonrası kademeli 5 katı (can dolmadan) tırmanıp ilk tamamlama ödülü ve rekor (`highestTowerFloor`) kırmak.
- **Beklenen Davranış:** Her kattan sonra `Sonraki Kat` veya `Güvenli Çıkış`, kat ödülleri (tekrarda `%50`), Kat 5 `TowerGuardian` ilk temizleme `+40 Shard` + garantili ekipman, herhangi kat ödülü sonrası tüm çıkış yollarında `120 sn` cooldown.
- **Uygulama Durumu:** `DISABLED` *(kod tam uygulanmış; üretimde `ALLOW_ENCOUNTERS_IN_PROD = false`)*
- **İlgili Servisler:** `EncounterService`, `KingService`, `PlayerStateService`, `RNGService`
- **Dosya & Fonksiyonlar:** `EncounterCatalog.luau` (`BattleTower`), `EncounterService.luau` (`AdvanceStage`, `defaultGrantStageReward`, `releaseRunResources`)
- **Config/Catalog:** `EncounterCatalog.ENCOUNTERS.BattleTower`, `Config.WORLD_SESSION.ALLOW_ENCOUNTERS_IN_PROD = false`
- **Remote & İstemci:** `StartEncounter`, `AdvanceEncounterStage`, `LeaveEncounter`, `HUDController.client.luau` (`EncounterPanel`)
- **Bağımlılıklar:** `MECH-020`, `MECH-028`, `MECH-031`, `MECH-033`
- **Veri Sahipliği:** `PersistentProfile.highestTowerFloor`, `encounterFirstClears`, `encounterCooldowns`
- **Merge/NewWorld Davranışı:** Aktif kulede Merge/NewWorld engelli; `highestTowerFloor` ve ilk tamamlama kalıcıdır.
- **Bilinen Riskler:** `F05` (kalıcılık penceresi); yalnızca 5 kat tanımlı.
- **Mevcut Testler:** `RunG6VerifySuite` (`G6_10`, `G6_11`)
- **Doğrulama Durumu:** **Studio Play Bekliyor (G6/G6.4)**.

### Kategori 27 — Boss Mekanikleri

#### `MECH-033` — Paylaşımlı Boss Yetenekleri (`GroundSlam`, `Enrage50`, `GolemQuake`)
- **Oyuncu Amacı:** Öngörülebilir alan uyarısından kaçınarak (`Dash`/hareket) ve faz geçişine tepki vererek aktif boss savaşı yaşamak.
- **Beklenen Davranış:** `GroundSlam` (`1 sn` uyarı, `6 stud`, `18 dmg`, canlı konum kontrolü), `Enrage50` (`<%50` HP tek sefer `1.25x` dmg / `+%15` atkSpd), `GolemQuake` (`1.5 sn` uyarı, `8 stud`, `25 dmg`).
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `EncounterService`, `WorldBossService`, `KingService`
- **Dosya & Fonksiyonlar:** `EncounterCatalog.luau` (`BOSS_ABILITIES`), `EncounterService.luau`, `WorldBossService.luau` (`stepWorldBoss`)
- **Config/Catalog:** `EncounterCatalog.BOSS_ABILITIES`
- **Remote & İstemci:** 3D uyarı halkası (`Telegraph` Part) + `StateUpdated` (`telegraphActive`)
- **Bağımlılıklar:** `MECH-028`, `MECH-031`, `MECH-032`, `MECH-037`
- **Veri Sahipliği:** Çalışma zamanı boss durumu
- **Merge/NewWorld Davranışı:** N/A
- **Bilinen Riskler:** `WorldBossService` içindeki `GolemQuake` yürütme kodu `EncounterService`'ten ayrı çoğaltılmış (aynı `EncounterCatalog.BOSS_ABILITIES` tanımını okuyor ancak ortak yardımcı fonksiyon değil).
- **Mevcut Testler:** `RunG6VerifySuite` (`G6_08`)
- **Doğrulama Durumu:** **Studio Play Bekliyor (G6/G8)**.

### Kategori 28 — Sosyal Etkileşim

#### `MECH-034` — Sunucu İçi Oyuncu Karşılaştırması & Düello Davet Sistemi
- **Oyuncu Amacı:** Aynı sunucudaki oyuncuların ilerlemesini 10 ayrı kategoride kıyaslamak ve karşılıklı düello daveti göndermek.
- **Beklenen Davranış:** Roblox `UserId`/`DisplayName`, 10 ayrı kategori (keyfi `PowerScore` yok), kilitli/devre dışı filtrelenmiş koleksiyon oranı, 30 sn süreli, 5 sn anti-spamlı, `CivilizationRunId` bağlı, atomik tek-kabul korumalı davetler.
- **Uygulama Durumu:** `IMPLEMENTED`
- **İlgili Servisler:** `SocialService`, `PlayerStateService`, `DuelService`, `TerritoryService`
- **Dosya & Fonksiyonlar:** `SocialService.luau` (`GetComparisonList`, `SendDuelInvite`, `AcceptDuelInvite`, `DeclineDuelInvite`, `CancelDuelInvite`, `ExpireStaleInvites`), `ContentCatalog.luau` (`ComputeCollectionCompletion`)
- **Config/Catalog:** `Config.SOCIAL`
- **Remote & İstemci:** `RequestSocialSummary`, `SendDuelInvite`, `RespondDuelInvite`, `RequestLeaderboard`, `SharedWorldUI.luau` (`Sosyal` sekmesi)
- **Bağımlılıklar:** `MECH-001`, `MECH-036`
- **Veri Sahipliği:** Çalışma zamanı davet tablosu; `duelStats` `PersistentProfile`'da
- **Merge/NewWorld Davranışı:** `OnPlayerCivilizationChanged` bekleyen tüm davetleri iptal eder.
- **Bilinen Riskler:** `F06-A` (`SendDuelInvite` `ALLOW_PVP_IN_PROD = false` iken daveti ön aşamada reddetmiyor, ancak `Accept` sırasında `DuelService` reddediyor).
- **Mevcut Testler:** `RunG8VerifySuite` (`G8_02`)
- **Doğrulama Durumu:** **Studio Play Bekliyor (G8)**.

### Kategori 29 — Bölge Fetihleri

#### `MECH-035` — 4 Stratejik Karakol Fethi, Muhafızlık & Medeniyet Bonusları
- **Oyuncu Amacı:** Ortak açık dünyadaki 4 karakolu PvE muhafızlarından temizleyip 20 sn boyunca tutarak sınırlı (`+%10`) medeniyet bonusu kazanmak.
- **Beklenen Davranış:** `Forest/Mining/Trade/MilitaryOutpost`, `18 stud`, `20 sn` sabit hız, min `2` asker, maks `2` bölge, `Contested` duraklama, `0` muhafızda `30 sn` terk edilme, kamp muhafızı ile karşılıklı dışlama, `FlushNow` + `RefreshSoldierStats`, Dungeon/PvP hariç, ortak kaynak erişimi açık.
- **Uygulama Durumu:** `PARTIAL` *(tüm mekanikler kodlandı ancak `F03` uzaktaki muhafızın mesafesini doğrulamıyor; ayrıca ortak dünya kalıcılığı yok)*
- **İlgili Servisler:** `TerritoryService`, `CombatService`, `ModifierService`, `PassiveIncomeService`, `WorldSessionService`
- **Dosya & Fonksiyonlar:** `TerritoryService.luau` (`Init`, `stepTerritory`, `GetPlayerTerritoryBonuses`, `AssignGuardToTerritory`, `RecallGuardsFromTerritory`), `CombatService.luau` (`AssignSoldierToTerritory`, `GetAssignedTerritoryGuardCount`)
- **Config/Catalog:** `Config.TERRITORIES`, `Config.TERRITORY_RULES`, `Config.ENEMIES.TerritoryGuard`
- **Remote & İstemci:** `RequestTerritories`, `SendSoldiersToTerritory`, `AssignTerritoryGuard`, `RecallTerritoryGuards`, `SharedWorldUI.luau` (`Bölgeler` sekmesi)
- **Bağımlılıklar:** `MECH-026`, `MECH-014`, `MECH-027`
- **Veri Sahipliği:** Sunucu çalışma zamanı (`WorldRunId`/`CivilizationRunId`; kalıcı kaydedilmez)
- **Merge/NewWorld Davranışı:** Eski sahiplik bırakılır, bonus kalkar, PvE muhafızlar yeniden doğar.
- **Bilinen Riskler:** `F03` (uzaktaki/güvenli köydeki bölge muhafızı terk edilmeyi süresiz engelleyebilir); sunucu kapanınca sahiplik sıfırlanır.
- **Mevcut Testler:** `RunG8VerifySuite` (`G8_03`, `G8_04`)
- **Doğrulama Durumu:** **Studio Play Bekliyor (G8)**.

### Kategori 30 — Ordu Düelloları

#### `MECH-036` — Karşılıklı Onaylı, Kayıpsız İzole Ordu Düellosu (`1–8` Asker)
- **Oyuncu Amacı:** Başka bir oyuncuyla kalıcı asker/kaynak kaybetmeden taktiksel ordu düellosu yapmak.
- **Beklenen Davranış:** Yalnızca karşılıklı kabul, `Z = 200` üzerinde 4 izole arena, 1–8 doğrulanmış asker kopyası (bölge bonusu hariç), menzil/LoS/AoE izolasyonu, 180 sn timer/HP oranı/beraberlik/teslim/iptal, sıfır ekonomik ödül, yalnızca `duelStats` kaydı, Encounter/Merge/NewWorld çakışma engeli.
- **Uygulama Durumu:** `DISABLED` *(kod tam uygulanmış; Studio'da açık, üretimde `ALLOW_PVP_IN_PROD = false`)*
- **İlgili Servisler:** `DuelService`, `SocialService`, `CombatService`, `PlayerStateService`, `EncounterService`, `WorldSessionService`
- **Dosya & Fonksiyonlar:** `DuelService.luau` (`CreateFromAcceptedInvite`, `SelectDuelArmy`, `IssueDuelUnitCommand`, `ForfeitDuel`, `stepDuel`, `finalizeDuel`)
- **Config/Catalog:** `Config.DUEL`, `Config.WORLD_SESSION.ALLOW_PVP_IN_PROD = false`
- **Remote & İstemci:** `SelectDuelArmy`, `ForfeitDuel`, `IssueDuelCommand`, `SharedWorldUI.luau` (`Düello` sekmesi), `CameraController.client.luau`
- **Bağımlılıklar:** `MECH-026`, `MECH-034`, `MECH-031`
- **Veri Sahipliği:** Çalışma zamanı arena; `PersistentProfile.duelStats` kalıcı
- **Merge/NewWorld Davranışı:** Aktif düelloda Merge/NewWorld engelli; `duelStats` kalıcıdır.
- **Bilinen Riskler:** `F06-A` (davet ön-kapısı); `F09` (`DuelResult` `recentRewardIds` 32 halkasını tüketiyor); 8v8'de `Cavalry` slot üstünlüğü (`BALANCE_BACKLOG.md`); `IssueDuelCommand` için istemci RTS tıklama UI'ı yok (yalnızca otomatik savaş + Remote).
- **Mevcut Testler:** `RunG8VerifySuite` (`G8_05`, `G8_06`)
- **Doğrulama Durumu:** **Studio Play Bekliyor (G8)**.

### Kategori 31 — Ortak Dünya Bossu

#### `MECH-037` — `StoneGolem` Dünya Bossu & Katkıya Dayalı Ödül Sistemi
- **Oyuncu Amacı:** Sunucudaki diğer oyuncularla birlikte açık dünya bossunu yenip katkısına orantılı ödül almak.
- **Beklenen Davranış:** `StoneGolem` (`2500 HP`, `600 sn` respawn, `GolemQuake`), aktif Kral + açık dünya orduları (kule/köy/işçi hariç), overkill'siz katkı, `%5` eşik, havuz-tavanlı oransal ödül (`300W/200S/150F/100G/30Shard/200XP`), aktif Kral-only XP, tek-oyuncu geri alma & `SavePlayer`/`VerifyAuthoritativeRecord`.
- **Uygulama Durumu:** `DISABLED` *(kod uygulanmış ancak `F01`, `F02`, `F06-B`, `F07` kusurları tespit edildi; üretimde `ALLOW_WORLD_BOSSES_IN_PROD = false`)*
- **İlgili Servisler:** `WorldBossService`, `KingService`, `CombatService`, `EconomyService`, `RNGService`, `PlayerStateService`
- **Dosya & Fonksiyonlar:** `WorldBossService.luau` (`Init`, `DamageBoss`, `ComputeProportionalRewards`, `settleSinglePlayerBossReward`, `stepWorldBoss`, `ResetBossEncounter`)
- **Config/Catalog:** `Config.WORLD_BOSSES.StoneGolem`, `EncounterCatalog.BOSS_ABILITIES.GolemQuake`, `Config.WORLD_SESSION.ALLOW_WORLD_BOSSES_IN_PROD = false`
- **Remote & İstemci:** `RequestWorldBoss`, `SendSoldiersToWorldBoss`, `SharedWorldUI.luau` (`Boss` sekmesi)
- **Bağımlılıklar:** `MECH-026`, `MECH-028`, `MECH-029`, `MECH-033`
- **Veri Sahipliği:** Çalışma zamanı boss/katkı; ödül & `rewardId` kalıcı profilde
- **Merge/NewWorld Davranışı:** Eski medeniyet katkısı `OnPlayerCivilizationChanged` ile silinir.
- **Bilinen Riskler:** **`F01` (P0):** Sunucular arası `WorldBoss_StoneGolem_G1_U<uid>` çakışması geçerli ödülü yanlışlıkla engelleyebilir! **`F02` (P1):** Askerler `HoldPosition`/muhafızlık tanımadan ayrı timer'la çift saldırı yapabilir! **`F06-B` (P2):** Üretimde bayrak kapalıyken 3D model yine spawn oluyor. **`F07` (P2):** `soldierAttackTimers` temizlenmiyor.
- **Mevcut Testler:** `RunG8VerifySuite` (`G8_07`, `G8_08`)
- **Doğrulama Durumu:** **Studio Play Bekliyor (G8)**.

### Kategori 32 — Veri Kaydı ve Dünya Geçişleri

#### `MECH-038` — `NewWorld` & `WorldSessionService` Atomik Geçiş Motoru
- **Oyuncu Amacı:** Kalıcı profilini koruyarak güvenli biçimde yeni medeniyet başlatmak.
- **Beklenen Davranış:** `Committed | DefinitiveFailure | Unknown`, `VerifyAuthoritativeRecord` önbelleksiz doğrulama, oyuncu bazlı döngü dondurma, `recentTransitionIds` (12), yerel yenilemede aynı `WorldRunId` + yeni `CivilizationRunId`.
- **Uygulama Durumu:** `DISABLED` *(kod uygulanmış; Studio'da açık, üretimde `ALLOW_NEW_WORLD_IN_PROD = false`)*
- **İlgili Servisler:** `WorldSessionService`, `PlayerStateService`
- **Dosya & Fonksiyonlar:** `WorldSessionService.luau` (`RequestNewWorld`, `ExecuteMergeTransition`, `executeTransition`, `freezePlayerGameplay`, `resetLocalGameplayToNewCivilization`)
- **Config/Catalog:** `Config.WORLD_SESSION` (`ALLOW_NEW_WORLD_IN_PROD = false`)
- **Remote & İstemci:** `RequestWorldSession`, `RequestNewWorld`, `HUDController.client.luau` (`WorldPanel`, `ConfirmNewWorldModal`)
- **Bağımlılıklar:** `MECH-001`
- **Veri Sahipliği:** `ActiveCivilization.worldRunId`, `civilizationRunId`, `recentTransitionIds`
- **Merge/NewWorld Davranışı:** Geçişin kendisi; `NewWorld` `MergeCount` artırmaz.
- **Bilinen Riskler:** `ReservedServerIdAdapter` yayımlanmış çok sunuculu ortamda hiç test edilmedi; `F05` (`WorldBoss` ödül kaydı sırasında eşzamanlı geçiş blokajı yok).
- **Mevcut Testler:** `RunW6VerifySuite`, `RunM1VerifySuite`
- **Doğrulama Durumu:** Yerel `StudioLocalAdapter` **Canlı Studio Doğrulandı**; cross-server `TeleportAsync` **Doğrulanmadı**.

### Kategori 33 — Remote Bağlantıları

#### `MECH-039` — 61 Sunucu-İstemci Remote Sözleşmesi
- **Oyuncu Amacı:** Tüm istemci eylemlerinin sunucu otoritesi altında güvenli ve tutarlı çalışması.
- **Beklenen Davranış:** `ReplicatedStorage/Remotes` altında 57 `RemoteFunction` + 4 `RemoteEvent`, tüm mutasyon uçlarında `requireSession(player)` oturum/init/geçiş/Unknown kontrolü, yabancı `targetUserId` reddi.
- **Uygulama Durumu:** `IMPLEMENTED` *(küçük oturum tutarsızlıkları: `F06-A`, `KingMoveInput`)*
- **İlgili Servisler:** `Bootstrap.server.luau` + tüm istemci modülleri
- **Dosya & Fonksiyonlar:** `Bootstrap.server.luau` (L31–91, L685–1345)
- **Config/Catalog:** Tüm servis konfigürasyonları
- **Remote & İstemci:** 61 Remote tam listesi [SYSTEM_DEPENDENCY_MAP.md](SYSTEM_DEPENDENCY_MAP.md) Bölüm 6'da
- **Bağımlılıklar:** `MECH-001`
- **Veri Sahipliği:** Durumsuz taşıma katmanı
- **Merge/NewWorld Davranışı:** Geçiş sırasında `requireSession` tüm mutasyonları reddeder.
- **Bilinen Riskler:** `F06-A` (`SendDuelInvite` prod bayrağı kontrolsüz); `KingMoveInput` `IsTransitionUnknown` kontrol etmiyor; `IssueDuelCommand` için istemci UI çağrısı yok.
- **Mevcut Testler:** `RunW6VerifySuite`, `RunM1VerifySuite`, `RunG5VerifySuite` (kısmi)
- **Doğrulama Durumu:** İlk ~40 Remote **Canlı Studio Doğrulandı**; G6/G7/G8'de eklenen 21 Remote **Studio Play Bekliyor**.

### Kategori 34 — Kullanıcıya Açık İlerleme Hedefleri & Rehberlik

#### `MECH-040` — Oyuncu İlerleme Hedefleri & İlk Giriş Rehberliği
- **Oyuncu Amacı:** Oyuna ilk girdiğinde ve her aşamada sıradaki somut hedefi (İlk Ev, Kışla, Çağ 2, Merge 1, Çağ 3, Zindan, Kule) net görmek.
- **Beklenen Davranış:** Çağ ve Merge panellerinde gereksinim listeleri; ideal olarak adım adım başlangıç/ilerleme hedef izleyicisi.
- **Uygulama Durumu:** `PARTIAL` *(`MergePanel` ve `TradeProdPanel.nextAgeInfoLbl` çağ/merge gereksinimlerini gösterir; ancak ilk giriş/erken oyun rehberi, görev/hedef takipçisi ve kilitli özelliklerin ne zaman açılacağını tek yerde gösteren bir ilerleme yol haritası yoktur)*
- **İlgili Servisler:** `MergeService`, `PlayerStateService` (`EvaluateNextAge`)
- **Dosya & Fonksiyonlar:** `HUDController.client.luau` (`MergePanel`, `nextAgeInfoLbl`, `SelectionInfo`), `SkillTreeUI.luau`
- **Config/Catalog:** `Config.AGES`, `Config.MERGE_TIERS`
- **Remote & İstemci:** `RequestState` (`merge`, `nextAge`)
- **Bağımlılıklar:** `MECH-019`, `MECH-020`
- **Veri Sahipliği:** Türetilmiş sunucu özeti
- **Merge/NewWorld Davranışı:** Yeni medeniyet hedeflerini otomatik günceller.
- **Bilinen Riskler:** Yeni oyuncu `Taxation` açmadan neden `0 Gold` kazandığını, `Market` olmadan Çağ 3'e neden geçemediğini veya `BanditHideout`/`IronMine` konumlarını kendi keşfetmek zorunda kalır.
- **Mevcut Testler:** `RunM1VerifySuite`, `RunM2VerifySuite`, `RunG7VerifySuite`
- **Doğrulama Durumu:** `MergePanel` **Canlı Studio Doğrulandı**; `nextAge` UI **Studio Play Bekliyor**; genel hedef izleyicisi **Eksik**.

### Ek Tasarım & Kapsam Dışı / Ertelenmiş Mekanikler (Referans Bütünlüğü)

| MechanicId | Mekanik Adı | Durum | Özet & Gerekçe | Doğrulama |
|---|---|---|---|---|
| **`MECH-041`** | Üretim Cross-Server Teleport (`ReservedServerIdAdapter`) | `DISABLED` | Kod `WorldSessionService.luau:L64–90` içinde mevcut; `ALLOW_NEW_WORLD_IN_PROD`/`ALLOW_MERGE_IN_PROD` `false`; yayımlanmış deneyimde test edilmedi. | Doğrulanmadı |
| **`MECH-042`** | `StudioTestSuite` İzole Test Çengeli | `IMPLEMENTED` *(Studio-only)* | `RunService:IsStudio()` kapısı altında 31 test/benchmark eylemi; üretimde hiç yüklenmez. | P2..M2 canlı; M3..G8 bekliyor |
| **`MECH-043`** | `Luck` Skill Tree Kategorisi | `PARTIAL` | `Config.SKILL_CATEGORIES.Luck` tanımlı ancak `Config.SKILLS` içinde 0 Luck düğümü var. | Uygulanmadı |
| **`MECH-044`** | Köy Baskınları (CoC Benzeri Raid & Savunma Düzeni) | `DEFERRED` | V0.1 tasarımında uzun vadeli hedef; mevcut kodda ana köyler tamamen güvenli. | Ertelendi |
| **`MECH-045`** | Depo Binası (`Warehouse` / Kaynak Kapasite Sınırı) | `PARTIAL` | V0.1'de planlandı; mevcut prototipte Ana Kale sonsuz depo olarak çalışıyor, ayrı Depo yok. | Uygulanmadı |
| **`MECH-046`** | İşçi / Asker Terhis (Dismiss — `G9.3-C`) | `IMPLEMENTED` | `UnitService.DismissWorker` (0 iade, son işçi engeli `#workers <= 1`, yük taşıma reddi, kamp/nav/nüfus temizliği) & `CombatService.DismissSoldier` (0 iade, aktif savaş reddi, kamp/bölge/boss/mob hedef temizliği, Düello snapshot izolasyonu); kalıcı varyant koleksiyonu korunur. | `RuntimeVerificationPending` (`RunG9VerifySuite`) |
| **`MECH-047`** | RNG Arena (`CollectionArena` — `G9.4`) | `IMPLEMENTED` *(Prod: `ALLOW_RNG_ARENA_IN_PROD = false`)* | Ortak `DuelService` altyapısı üzerinde kalıcı `SoldierVariant` koleksiyonu, `1..8` asker, `100` puan bütçesi, normalize statlar (`ModifierService` `normalizedArena = true`), gerçek ordu gerektirmeyen erişim, `0` ekonomik ödül ve ayrı `PersistentProfile.arenaStats` (`arenaWins/Losses/Draws/MatchesPlayed`). | `RuntimeVerificationPending` (`RunG94VerifySuite`) |
| **`MECH-048`** | Ortak Dünya Kalıcılığı & Cross-Server Dünya Restorasyonu | `DEFERRED` | Ortak kaynak düğümleri ve stratejik bölge sahipliği sunucu çalışma zamanında yaşar; sunucu kapanınca sıfırlanır. | Ertelendi |
