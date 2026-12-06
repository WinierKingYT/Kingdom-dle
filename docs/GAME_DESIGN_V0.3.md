# Idle Kingdoms — Oyun Tasarımı V0.3
## Dynamic World, Resource Economy, Outposts & Merge Progression

**Sürüm:** 0.3 · 6 Aralık 2026  
**Önceki Referanslar:** `Idle_Kingdoms_Proje_Tasarimi_V0.1.md`, `docs/GAME_DESIGN_V0.2.md`  
**Not:** G4 (Playable King Equipment) kodu korunur; W0–W1 dünya ve tükenebilir kaynak temeli önceliklendirilmiştir.

## 1. Dünya & İnşaat Mimarisi (W0 Kararı)
- **Seçilen Yaklaşım (Prototip için Yaklaşım 1):**
  - **Ana Köy:** Oyuncunun güvenli başlangıç ve merkez yerleşimi (Kale, Ev, Depo, Kışla, Sur, Kule, sınırlı başlangıç kaynakları).
  - **Ortak Açık Dünya:** Ormanlar, taş/maden bölgeleri, nadir kaynaklar, PvE düşmanları (`Slime`, düşman kampları) ve **izinli dış dünya üretim kampları** (Oduncu Kampı, Madenci Kampı, Savunma Kulesi).
  - **Koruma Kuralı:** İnşaat gridi, navigasyon gridi (`NavigationService`) ve arazi sahipliği birbirinden ayrıdır. Korunan dünya yolları ve başka oyuncuların başlangıç alanları kapatılamaz.

## 2. Tükenebilir Doğal Kaynaklar (W1)
- Her ağaç/kaya bağımsız sunucu varlığıdır (`ResourceService`):
  - **Ağaç (`Tree`):** `50` Odun kapasite, `60–120 sn` sonra uygun boş noktada yeni kimlikle (`Tree_<seq>`) yeniden doğar.
  - **Kaya (`Rock`):** `60` Taş kapasite, `75–120 sn` yeniden doğuş.
  - **Tarla (`Farm`):** Tükenmez düzenli gıda üretimi (`depletable = false`).
- **Kapasite & Bonus Kuralı:** Kral ve NPC'ler aynı fiziksel kapasiteyi atomik olarak tüketir (`remaining >= 0`, asla 50 temel odunu aşmaz). RNG üretim çarpanı (`productionMult`) fiziksel kapasiteyi değil teslim edilen kazancı etkiler.

## 3. Kalıcı Oyuncu Profili vs Dünya Oturumu (`WorldRunId`)
| Katman | Saklanan Veriler | Yaşam Döngüsü |
|---|---|---|
| **Kalıcı Oyuncu Profili** | Oyuncu seviyesi, `mergeCount`, `mergeUnlocks`, RNG koleksiyonları (Ana Bina, Ekipman, gelecekte NPC/Asker/Kral), başarımlar | Dünya değişse de, Merge yapılsa da korunur. |
| **Dünya Oturumu (`WorldRunId`)** | Kaynaklar, ana köy binaları/seviyeleri, mevcut çağ, yetiştirilmiş işçiler/askerler, üretim kampları, fethedilen kamplar | Bağlantı kopmasında korunur; bilinçli yeni dünya veya Merge ile sıfırlanır. |

- **Önerilen `WorldRunId` Mimarisi (W6 için):** Mevcut `DataStoreService` (`SCHEMA_VERSION = 3`) içinde `permanent` ve `activeWorldRun = { worldRunId, ... }` ayrımı. İlk aşamada `MemoryStoreService` veya `TeleportService` zorunlu değildir; bağlantı kopması mevcut `UpdateAsync` + `saveRevision` kilidiyle kurtarılır.

## 4. Merge, Çağ, Seviye ve RNG Ayrımı
- **Merge:** Kalıcı yeni mekanik ve içerik erişimi (Süvari, Okçu, Büyücü, Kuşatma, Kuleler).
- **Çağ:** Mevcut dünyadaki teknolojik ilerleme (`Yerleşim → Krallık`).
- **Seviye:** Bina/birim/oyuncu gelişimi.
- **RNG:** Nadir varyantlar ve bonuslar (normal gelişimi kilitlemez).
- **Ortak Erişim Koşulu:** Veri odaklı `unlockRequirements = { minMerge, minAge, requiredBuilding, requiredCollection }`.

---

## 5. V0.3 Ek Tasarım — Civilization Skill Tree & Merge Ayrımı
*(Tüm sayısal ekonomi değerleri **geçici / provisional** olarak işaretlenmiştir; denge testleriyle güncellenecektir.)*

- **Civilization Skill Tree (Dünya Bazlı):** Yalnızca Kral'a özel RPG ağacı değildir; medeniyetin üretim, inşaat kapasitesi, ekonomi, ordu ve RNG/şans verimini geliştirir. Yeni bir medeniyet/dünya başlatıldığında veya Merge yapıldığında **sıfırlanır** (`activeWorldRun.skills`).
- **Merge Progression (Kalıcı):** Yeni birim/bina türleri, yeni Skill Tree dalları, yeni teknolojiler, yeni RNG tabloları ve kalıcı başlangıç avantajlarını açar (`permanent.mergeUnlocks`).

## 6. Skill Tree Kategorileri & Veri Odaklı Şema
- **Kategoriler:** `Production`, `Construction`, `Economy`, `Military`, `Luck`.
- **Veri Odaklı Düğüm Şeması (`Config.SKILLS` — planlı):**
  - `id`, `category`, `maxLevel`, `prerequisites`, `unlockRequirements` (Merge/Çağ/Bina), `costPerLevel`, `modifiers = { { scope, stat, op, valuePerLevel } }`.
- **Üretim Yükseltmeleri:** `WoodGatherSpeed`, `MiningSpeed`, `FoodGatherSpeed`, `WorkerMoveSpeed`, `WorkerCarryCapacity`, `CampProductionEfficiency`, `RareResourceChance`.
- **Tükenebilir Kaynak Kuralı:** Üretim ve taşıma yükseltmeleri `ResourceService` fiziksel kapasitesini (örn. `50` Odun) asla aşmaz; yalnızca toplama hızını, sefer başına taşınan miktarı veya teslimat bonusunu etkiler.

## 7. Veri Odaklı Bina Sınırları & Kavram Ayrımı
- **Başlangıç Bina Sınırları *(geçici)*:** `House: 3`, `Barracks: 1`, `LumberCamp: 1`, `MiningCamp: 1`.
- Sınırlar `Config` üzerinden veri odaklı tanımlanır, Skill Tree (`HouseCapacity` vb.) ile artırılır ve **grid doluluğu / arazi sahipliğinden bağımsız** olarak sunucuda (`BuildingService`) doğrulanır.
- **Bina Kavram Ayrımı:** Her yapı şu eksenlerde ayrıştırılır: `BuildingType`, `BuildingVariant` (RNG kozmetik/bonus), `BuildingLevel`, `Age`, `Rarity`, `Owner`, `WorldRunId`.

## 8. Altın (`Gold`) & Merkezi Pasif Altın Ekonomisi
- **Yeni Para Birimi:** `Gold` (`EconomyService` cüzdanına eklenecek; `Wood`, `Stone`, `Food` ile birlikte).
- **Pasif Altın Üretimi *(geçici)*:** Evler Skill Tree'de ilgili yetenek açıldığında pasif altın üretir (`House Lv.1: 5/dk`, `Lv.2: 10/dk`, `Lv.3: 15/dk`).
- **Performans & AFK Kuralı:** Bina başına ayrı sonsuz döngü açılmaz; tüm pasif altın tek bir merkezi `EconomyService` döngüsünde hesaplanır. Çevrim dışı kazanç mevcut `PlayerStateService` 8 saat / %50 verim sınırı kurallarına tabidir.

## 9. Ortak Modifier Mimarisi
- Skill Tree, RNG varyantları, Kral ekipmanı ve Merge bonusları tek bir ortak modifier katmanı üzerinden toplanır:
  - **Kapsamlar (`scope`):** `Global`, `Worker`, `Soldier`, `King`, `Building`, `ResourceType`, `ProductionCamp`.
  - **Kural:** Aşırı üssel patlamayı önlemek için varsayılan birleştirme **toplamsal (additive)** ve üst sınırlı (**bounded**) olarak tasarlanır; servisler (`UnitService`, `BuildingService`, `CombatService`, `EconomyService`, `KingService`) ham sabit yerine birleşik efektif değeri okur.

## 10. Onaylanan Geliştirme Sıralaması (W2 Sonrası)
1. **W3 — Oduncu ve Madenci Kampları** (dış dünya izinli inşaat alanları, dünya koordinatı yerleşimi, bölge bazlı bina izinleri).
2. **P1 — Civilization Progression:** İlk 3 yetenek (`WoodGatherSpeed`, `WorkerCarryCapacity`, `HouseCapacity`), ortak modifier çekirdeği, veri odaklı bina sınırları. *(Başlangıç yetenekleri temel kaynak maliyeti kullanır; altın ön koşulu yoktur.)*
3. **P2 — Passive Gold Economy:** `Gold` para birimi, Ev/bina seviyelerinden merkezi pasif gelir, Skill Tree gelir geliştirmeleri, AFK kazanç kuralları.
4. **W4–W5 — Ordu, Kamp Koruması & Savunma Kuleleri.**
