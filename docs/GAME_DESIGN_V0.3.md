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

## 8. Altın (`Gold`) & Merkezi Pasif Altın Ekonomisi (P2 — Uygulandı)
- **Yeni Para Birimi:** `Gold` (`EconomyService` cüzdanında `Wood`, `Stone`, `Food` ile birlikte; yeni oyuncular ve `Gold` alanı olmayan eski kayıtlar `0` ile başlar).
- **Pasif Altın Üretimi *(geçici)*:** Ana güvenli köydeki inşa edilmiş Evler `Taxation` (Vergi Sistemi) açıldığında pasif altın üretir (`House Lv.1: 5/dk`, `Lv.2: 10/dk`, `Lv.3: 15/dk`). Tanım `Config.BUILDINGS[id].passiveIncome` üzerinden veri odaklıdır; gelecekte `Market`, `Treasury`, `Bank` eklenebilir.
- **Economy Skill Tree (P2):**
  - `Taxation` (Vergi Sistemi, Maks Lv.1): `60 Odun + 40 Taş` (Altın gerektirmez) — pasif altın üretimini açar.
  - `TaxEfficiency` (Vergi Verimliliği, Maks Lv.5, Ön koşul: `Taxation Lv.1`): Seviye başına `+%10` pasif altın (maks `+%50`), maliyet `100 × hedef seviye Altın`.
- **Bonus Ayrımı:** Mevcut RNG `productionMult` bonusu doğal kaynak toplamaya aittir ve pasif `Gold` üretimine kendiliğinden uygulanmaz.
- **Performans & AFK / Çevrim Dışı Kuralı:** Bina başına döngü yoktur; tüm pasif altın tek merkezi `PassiveIncomeService` döngüsünde kesirli birikimle (tick aralığından bağımsız) hesaplanır. Oyuncu sunucuda aktif veya AFK olduğu sürece üretim sürer; sunucudan ayrıldığında durur. **Offline `Gold` üretimi P2'de kapalıdır** (W6 `WorldRunId` aşamasında yeniden değerlendirilecektir); mevcut `ALLOW_DEPLETABLE = false` ve `Food` offline kuralları korunur.

## 9. Ortak Modifier Mimarisi
- Skill Tree, RNG varyantları, Kral ekipmanı ve Merge bonusları tek bir ortak modifier katmanı üzerinden toplanır:
  - **Kapsamlar (`scope`):** `Global`, `Worker`, `Soldier`, `King`, `Building`, `ResourceType`, `ProductionCamp`, `Economy`.
  - **Kural:** Aşırı üssel patlamayı önlemek için varsayılan birleştirme **toplamsal (additive)** ve üst sınırlı (**bounded**) olarak tasarlanır; servisler (`UnitService`, `BuildingService`, `CombatService`, `EconomyService`, `PassiveIncomeService`, `KingService`) ham sabit yerine birleşik efektif değeri okur.

## 10. W4 — Askeri Otomasyon & Kamp Muhafızları (Uygulandı)
- **Kamp Muhafızlığı (`Config.CAMP_GUARD`, geçici değerler):** Oyuncu mevcut askerlerini (Piyade/Okçu) kendi `LumberCamp` veya `MiningCamp` yapılarına muhafız olarak atayabilir (`maks 5 muhafız/kamp`, `24 stud` savunma yarıçapı, `36 stud` takip sınırı). Muhafız kapasitesi işçi kapasitesinden bağımsızdır ve toplam ordu kapasitesini artırmaz.
- **Savunmacı Döngü & Çok Hedefli Moblar:** Muhafızlar `NavigationService` ile kamp çevresindeki ayrı görev noktalarına yürür, savunma alanındaki geçerli mobları (`Slime`, `ForestSlime`, `QuarrySlime`) otomatik hedefler, menzile girip savaşır; hedef ölünce veya `36` stud sınırını aşınca kamp görevine döner (kalıcı muhafızlık niyeti korunur). Moblar köy güvenli alanları dışındaki Kral, asker ve muhafızları hedefleyebilir ve engelleri dikkate alarak yuvalarına döner.
- **Emir Önceliği:** Manuel RTS emirleri (`Move`, `Attack`, `Stop`, `HoldPosition`, `Return`) otomasyonu durdurur ama kamp üyeliğini silmez (`ResumeAuto` ile geri döner). Genel `AttackCamp` komutu varsayılan olarak kamp muhafızlarını korur.

## 11. Onaylanan Geliştirme Sıralaması (W4 Sonrası)
1. ~~**P1.1, P2, P2.1 & W4 (Military Automation & Camp Guards):**~~ Tamamlandı ve doğrulandı.
2. **W5 — Savunma Kuleleri & Dış Dünya Saldırı Mekanikleri** *(kullanıcı onayıyla başlatılacak)*.
3. **W6 — `WorldRunId` & Kalıcı Profil Ayrımı / Merge Altyapısı.**
