# V0.5 — Veri migrasyonu ve kayıt güvenliği planı

**Durum:** Öneri; gerçek kayıt örnekleri veya güncel tam kaynak incelemesi yapılmadı. V0.3 şema 7 (raporlanan) `persistentProfile + activeCivilization`, session lock, UpdateAsync ve transition sonuçları başlangıç noktasıdır. R1 doğrulaması olmadan gerçek şema numarası veya üretim migrasyonu onaylanmaz.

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

| Eski alan | Hedef / politika | Risk ve açık karar |
|---|---|---|
| persistentProfile.mergeCount | aynen koru | yeni tavan tablosu eski değerleri kapsamalı |
| activeCivilization.age | erişimden kaldır, legacy metadata olarak sakla | Age3 demir erişimi yeni Merge1 şartıyla çatışır; migration entitlement kararı gerekli |
| Keep / binalar / plotId | kalıcı kingdom + yerel koordinat | yanlış ölçek veya çakışma; geçersiz bina otomatik silinmez |
| resources.W/S/F/G/Iron | koru | yeni kapasiteye sığmayan eski bakiye için no-loss önerisi |
| IronOre / Smelter / pendingOutputs | dönüştürme kararı bekler | cevher→demir oranı ve bina tazmini onaylanmadan silme; iş/ödül kaybı yok |
| rng.owned / variants / equipment | sahiplik + stage | mevcut içerik Çağ 1 önerisi; standard ücretsiz erişim ve aktif seçim korunur |
| Keep variants | ırk eşleme + gerekirse legacy entitlement | eşleme ve tazmin onaylanmalı; bonus çift uygulanmaz |
| RNG Shard | aynen koru | kapasite aşımında eski bakiye silinmemeli |
| King XP/level / activeKing | koru | stat formülü değişebilir; XP düşürme yok |
| Skill Tree | mevcut kazanımları koru | Age ön koşulları dönüşür; kaldırılan skill için dönüşüm/iade açık |
| workers/soldiers | normal migration'da koru | yalnız Merge resetler; sınıf/varyant ve atama doğrula |
| worker/guard orders | görev şablonuna dönüştür | eski dünya hedefi sahte yeni hedefe taşınmaz |
| tower floor / encounterFirstClears | legacy completion + onaylı mapping | 5 eski kat → 10 yeni kat otomatik eşdeğer sayılamaz; firstClear çifte ödül yok |
| duelStats/arenaStats | ayrı istatistikler korunur | mode-linked receipt, tekrar sonuç yok |
| recentRewardIds/transitionIds | koru veya dönüştür | bounded ring uzun vadeli satın alma idempotence için yeterli olmayabilir |
| worldRunId / civilizationRunId | legacy + stable kingdomId, session/world generation | farklı sunucu eski dünya sahipliğini almaz |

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
