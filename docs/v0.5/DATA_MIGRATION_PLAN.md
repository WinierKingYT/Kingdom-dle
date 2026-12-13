# V0.5 — Veri migrasyonu ve kayıt güvenliği planı

**Durum:** R1 teknik denetimi (`20ffe1e`), R3.0 profil güvenliği (`17548ed`), R3.1 Schema v8 sözleşmesi (`1286f7c`), **R3.1.1 güvenlik kapanışı (`9130e40`, `R3.1-F01..F04`)** ve **R3.2 deterministik `v1..v7 → v8` migrasyon motoru + dry-run aracı** offline düzeyde tamamlanmıştır ([SCHEMA_V8_SPECIFICATION.md](SCHEMA_V8_SPECIFICATION.md), [MIGRATION_POLICY.md](MIGRATION_POLICY.md)). **Aktif çalışma zamanı şeması hâlâ `SCHEMA_VERSION = 7`'dir**; dayanıklı ödül/makbuz katmanı (`F05`) R3.3'te, cross-server fencing R3.4'te uygulanacaktır.

## 1. Hedef mantıksal kayıt

Tek oyuncuya ait atomik kayıtta şu alanlar önerilir; şema isimleri örnektir.

```yaml
schemaVersion: next_version_after_audit
profile:
  mergeCount: 0
  kingXP: 0
  kingLevel: 1
  collection: {itemId: {stage: 1}}
  activeRaceId: null
  activeKingId: null
  equipment: {}
  shards: 0
  pity: {goldWheel: 0, royalWheel: 0}
  royalSpinEntitlements: {}
  dungeon: {highestFloor: 0, firstClears: {}, bestTimes: {}}
  achievements: {}
  claimedCollectionSets: {}
  duelStats: {}
  arenaStats: {}
  daily: {}
  rankingCounters: {}
kingdom:
  kingdomId: stable-id
  generation: 1
  keepLevel: 1
  plotSize: 12
  buildings: [] # yerel koordinat, seviye, variantId
  wall: {}
  skillTree: {}
  resources: {Wood: 0, Stone: 0, Food: 0, Gold: 0, Iron: 0}
  workers: []
  soldiers: []
  assignmentTemplates: []
  armyGroups: []
  constructionJobs: []
  trainingJobs: []
  monuments: []
  buffInventory: {}
  activeBuffs: []
  offlineSnapshot: {}
  lastAccountedAt: 0
  pendingRewards: []
  marketQuota: {}
operations:
  sessionFence: {}
  saveRevision: 0
  recentTransitions: []
  rewardReceipts: []
  purchaseReceipts: []
```

Gerçek dünyaya ait chunk, boss, dış bina, toprak ve Hisar sahipliği kalıcı köy kaydının parçası değildir. Geri dönüş için sunucuya özel rezerv/oturum nesli ve güvenli oturum koordinasyonu gerekir. Dış bina atama şablonu hedefi yeni dünyada çözümsüz ise askıya alınır. Eski dış bölgeler yeni dünya adına üretilmez.

## 2. V0.3 → V0.5 alan eşleme

| Eski alan | Hedef / onaylanan politika (`U02/U03/U05`) | Risk ve açık kalan parametre |
|---|---|---|
| persistentProfile.mergeCount | aynen koru; `Age 3` dönüşümü `mergeCount` artırmaz (`U02 #2`) | yeni tavan tablosu (`U01`, R4) eski değerleri kapsamalı |
| activeCivilization.age | erişimden kaldır; `Age 1→Kale Lv.1`, `Age 2→Kale Lv.3`, `Age 3→Kale Lv.5`; `Age 3` için kalıcı `ironAccessFromAge3` entitlement (`U02 #1–#2`), `legacyMeta.v03Age` koru | R4 Kale tavan tablosu (`U01`) |
| Keep / binalar / plotId | kalıcı `kingdom.buildings` (kararlı `buildingId` + yerel `gx, gz`); dış kamplar/kuleler `legacyMeta` içinde korunur | geçersiz bina otomatik silinmez |
| resources.W/S/F/G/Iron | `kingdom.resources` (yalnız 5 normal kaynak) aynen koru | depo kapasitesi (`U04`, R5) bilinmediğinden üst kırpma yapılmaz |
| IronOre / IronSmelter / productionJobs | `IronOre` `3→1` yukarı yuvarla (`ceil`, ek Odun kesilmez, `U02 #3`); `IronSmelter` kaldır & doğrulanabilir maliyet (`120W/100S/50G`) tam iade (`U02 #4`); `inputsConsumed`/`OutputPending` 1 kez teslim, önceki teslimler tekrar edilmez (`U02 #5`) | R3.2 kuru çalışma manifestosuyla doğrulanacak |
| rng.collection / variants / equipment | `profile.collection` (`itemId → { stage = 1 }`); bilinmeyenler `legacyMeta.unknownCollectionIds` karantinasında; tek kanonik starter `ContentCatalog.GetStarterCollection()` | R8 4-çağ istatistikleri (`U09`) |
| Keep variants (`Standard`, `Economy`, `Military`) | `Standard → İnsan`, `Economy → Cüce`, `Military → Ork`, başlangıç çağı `1`; eski sahiplik ve aktif seçim `legacyEntitlements.keepRaceMigrations` + `legacyMeta` içinde korunur (`U02 #7`) | kesin ırk katalog ID/statları R8'de (`U09`); bonus çift uygulanmaz |
| RNG Shard | `profile.shards` tek yetkili sahiplik (asla `kingdom.resources` içinde değil) | Shard kapasitesi (`U04`) bilinmediğinden üst kırpma yok |
| King XP/level / activeKing | `profile.kingXP` / `profile.kingLevel` / `profile.activeKingId` kayıpsız koru | XP düşürme/kırpma yok |
| Skill Tree (`civilizationSkills`) | mevcut kazanımları `kingdom.skillTree` içinde koru; kaldırılan `SmeltingEfficiency` ve `SmelterCapacity` doğrulanabilir kümülatif maliyet iadesi (`U02 #6`) | R4/R5 skill erişimleri Merge'e bağlanır |
| workers / soldiers / orders | fiziksel NPC (`workers`/`soldiers`), `armyGroups` ve `assignmentTemplates` ayrılır; dış dünya hedefi çözümsüzse `SuspendedExternal`; Merge dolum önceliği `Gıda→Odun→Taş→Demir→Diğer` (`U03 #12`) | kayıtlı olmayan yeni görev kendiliğinden oluşturulmaz |
| highestTowerFloor / encounterFirstClears | birebir kat eşlemesi hedefi (`U02 #8`); `v03HighestTowerFloor` & `v03EncounterFirstClears` korunur (`equivalenceVerifiedInR16 = false`) | gerçek eşdeğerlik R16'da doğrulanır; çift first-clear yok |
| duelStats / arenaStats / recentDuelIds | ayrı istatistikler & `operations.duelReceipts` korunur (`R1-F01` R3.0'da giderildi) | `F05` ani çökme penceresi R3.3'te |
| recentRewardIds / transitionIds | `operations.rewardReceipts` / `operations.purchaseReceipts` / `operations.recentTransitions` kalıcı harita sözleşmesi | defter bütçesi/arşivleme R3.3'te |
| worldRunId / civilizationRunId | `legacyMeta` içinde korunur + kararlı `kingdom.kingdomId` (Merge'de değişmez) + `kingdom.generation` + `operations.sessionFence` | cross-server fencing R3.4'te |

## 3. Migrasyon adımları
1. R1: gerçek şema ve bütün load/save/transition yollarını çıkar. Mevcut migrasyon 1–7 fixture'larını ve G9.4 alanlarını koru.
2. Salt okunur dry-run: örnek, eksik, bozuk, yüksek seviye, çok koleksiyonlu, pending output ve eski receipt içeren kayıtlar; dönüşüm farkı ve kayıp raporu.
3. Yeni şema için deterministik, tekrar çalıştırıldığında değişmeyen migrate fonksiyonları. Uydurma ID'ler değil kararlı kimlik eşleme; bilinmeyen alanları karantina/legacy alanında koru. Desteklenmeyen ileri şema üzerine yazma.
4. Yalnız izole Studio/test store ve offline fixture. Önceki kayıtların yedeği, checksum, dönüşüm manifestosu; gerçek kullanıcı verisi veya üretim store'a test yazımı yok.
5. Session lock/fencing korunur. Migrasyon, offline ödülü ve zaman damgası aynı yetkili yazımda. Eski sürümün yeni şemayı yanlışlıkla overwrite etmesi engellenir.
6. R3 sonrası compatibility tests; kullanıcı onayına kadar prod kapıları kapalı. Yayın kararında backup, canary ve ölçümlü rollback. Yeni şemayı eski sürüm okuyamıyorsa rollback kodu değil restore/forward-fix gerektirir; yeni kazanım kaybı riski açıkça yönetilir.

## 4. F05, ödül ve satın alma

V0.3 raporuna göre crash-before-durable-save, Arena istatistikleri autosave penceresi açıktır. Save başarısı veya canlı dedup tek başına tam dayanıklılık değildir. V0.5'te iş sonucu ve ödül kaydı arasındaki kopma penceresi tasarlanmalıdır.

- Öneri: kararlı `operationId/rewardId`, sonuç snapshot'ı, pending/committed durum ve aynı oyuncu kaydında atomik UpdateAsync mutation. Dış dünya olayı ile oyuncu profili aynı DB transaction değildir; event kayıtları ve yeniden uygulama politikası ayrı incelenir. Çok oyunculu boss ödüllerinin her oyuncuya teslimi bağımsız idempotent; kısmi teslim raporlanır.
- Çökme commit öncesi/sonrası, timeout, duplicate retry, stale session ve eski gen testleri. Belirsiz yazım `Unknown` olarak freeze, authoritative reconcile. Yeni write ile eski kayda dönme yok.
- Makbuz ID dayanıklı dedup; kısa FIFO ring yeterli değildir. `ProcessReceipt` retry aynı sonucu döndürür; RNG tekrar çekilmez. `PurchaseGranted` ancak dayanıklı teslimat/entitlement doğrulandıktan sonra. Depo taşması bekleyen ödül. PolicyService ve ürün uygunluğu gerçek yayın öncesi yeniden doğrulanır.
- Satın alma, ödül, merge ve offline zamanının birbirleriyle yarışmasını önleyen tek oyuncu mutasyon koordinasyonu. DataStore çağrı bütçesi/backoff, hata logu, alarm, kayıt boyutu izlenir.

## 5. Kabul kapısı

Migrasyon 1–7 → yeni şema, tekrar migrasyon, eski/unknown veriyi koruma, kayıt/yeniden giriş, Merge reset/kayıt, duplicate reward, receipt retry, crash, stale-session, concurrent join ve 5 dk rejoin testleri gerekir. Önce offline; gerçek DataStore giriş/çıkış yalnız ayrı kullanıcı onaylı Studio QA aşamasında izole store ile. F05 çözüm kanıtı ve ekonomi testleri olmadan premium satış yapılmaz.
