# Idle Kingdoms V0.5 — PART 3 Teknik Sözleşmesi (P3-G0 & R13–R19)

**Dal:** `development/v0.5`
**Hedef Şema:** Schema v8 (İzole — Aktif runtime şeması `SchemaMigrations.SCHEMA_VERSION = 7` korunmuştur)
**Durum:** `OfflineVerified` (`1275/1275` offline Lune assertion) · `RuntimeVerificationPending` · `ProductionActivationBlocked`

---

## 1. P3-G0 (PART 2 Kritik Entegrasyon Kapanışları)

- **Gerçek Savaş & Fetih Bağlantısı:** `ArmyCombatServiceV05.StartAuthoritativeBattle` + `GetAuthoritativeBattleRecord` eklendi; `TerritoryConquestService.ResolveConquest` artık `serverVerified = true` boolean'ına güvenmez, gerçek yetkili savaş kaydını ve R4 `ProgressionResolver` (+ R9) toprak kapasitesini zorunlu kılar.
- **Süreli Dış Yapı İnşaatı:** `StartExternalConstruction` + `CompleteExternalConstruction` R5 atomik harcama (`CommitAtomicSpend`), inşaat slotu, `ownershipGeneration` ve `operationId` dedup ile bağlandı (`P2-R01` kalıcı harcama / geçici dünya yarı-commit kurtarma notu korundu).
- **R3 SessionFenceRejoin Bağlı Rejoin Köprüsü:** `TerritoryConquestService.CreateRejoinBridge` gerçek `SessionFenceRejoin.CreateRejoinRegistry` + `ValidateSessionAuthority` kullanır; salt `sessionId` string reddedilir ve bağlantı kesilince eski oturum `active = false` olur.
- **Dayanıklı Asker Ölümü & Gerçek R7 Otomatik Yenileme:** `ProcessUnitDeath` adapter + fence verildiğinde `operations.rewardReceipts` dedup ile kalıcı asker silimi yapar; `TryPaidAutoReplenish` gerçek `VillageNpcService.StartTraining` API'sine bağlandı (yetersiz kaynakta `PendingResources` yeniden denenebilir durum).
- **Kabul Kriteri Numaralandırma Düzeltmesi:** `PART2_R8_R12_SPEC.md` ve `TEST_BACKLOG.md` `ACCEPTANCE_CRITERIA.md` ile tam hizalandı (`A23` = R9, `A24–A26` = R10, `A27–A29` = R11, `A30–A32` = R12).

---

## 2. R13–R19 Modül Envanteri ve R4–R19 Bağlantı Matrisi

| Aşama | Modüller | Gerçek Public API Bağlantıları |
|---|---|---|
| **R13 (A33–A35)** | `DefenseConfigV05.luau`, `DefenseRaidService.luau` | R7 `BuildWallBoundaryContract` → sur sınırı; R5 `TrySpend` + R6 `constructionJobs` → bütün sur yükseltme (<= Kale); R12 `ProcessUnitDeath` → ana köy asker kaybı; R11 `ResolveTerritoryLossFromBanditCounterattack` → dış toprak kaybı; `mergeProtectionUntil` (uzamayan 600 sn koruma) |
| **R14 (A36–A37)** | `KingConfigV05.luau`, `KingServiceV05.luau` | R8 `GetOwnedStage` → aktif Kral/ekipman; R9 `EvaluateStat` → yetenek/aura (Arena/Offline sızmaz); `operations.rewardReceipts` → katkı bazlı XP dedup; 3 bileşenli kalıcı GS (`army + defense + king`) |
| **R15 (A38–A40)** | `WorldEventsConfigV05.luau`, `WorldEventsService.luau` | R10 `TriggerWorldEventHook("WorldBossR15")` → boss chunk koruması; R12 `ExecuteAttack` + R9 (`AncientCitadel` 0 paid, `WorldBoss` %20 paid cap, F02 ortak cooldown, overkill hariç); R5 `GrantReward` (`WorldBoss:<spawnId>:<userId>`) |
| **R16 (A41–A43)** | `DungeonConfigV05.luau`, `DungeonService.luau` | R3 `battleTowerLegacyMapping` doğrulaması; geçici ordu kopyaları + gerçek asker dünya kilidi; R5 `GetCapacity` + `profile.dungeon` atomik `firstClear`/Sweep; Merge engeli |
| **R17 (A44–A48)** | `MarketWheelConfigV05.luau`, `MarketWheelBuffService.luau` | R5 `CommitAtomicExchange` → saatlik pazar; `kingdom.marketQuota` → cross-server 5 dk RNG stok; `profile.permanentUnlocks` + R6 → işçisiz özel bina; R8 çağ/kopya kuralları → Altın/Kraliyet çarkı + ayrı pity; `kingdom.activeBuffs` → 10 dk online iksir + R9 `activeTempBuffs` |
| **R18 (A49–A50, A22)** | `ProgressionMetaConfigV05.luau`, `ProgressionMetaService.luau` | `profile.daily` + `royalSpinEntitlements` → sıfırlanmayan 7 günlük giriş; R6 → çok aşamalı kalıcı Anıt + R9 `monumentBonuses`; sunucu olay kanıtlı Başarım + R8 set; pure Ranking adaptörü (canlı `OrderedDataStore` YOK) |
| **R19 (A51–A53, A40)** | `ArenaConfigV05.luau`, `ArenaDuelServiceV05.luau`, `Part3V05PanelHelper.luau` | R8 varyant/çağ + 100p/1–8 birim bütçe + R9 `CollectionArena` tam izolasyonu + R12 `ExecuteAttack` → 0 gerçek kayıp/ekonomi, `VoluntaryForfeit` vs `TechnicalCancel`, `operations.duelReceipts` mod-kapsamlı kalıcı istatistik |

---

## 3. Birleşik Geçici Denge Tablosu (U01–U26)

Tüm V0.5 yapılandırma dosyaları `PROVISIONAL_UNAPPROVED = true` ve `ENABLED_IN_PRODUCTION = false` taşır (tam dengeleme R20 kapsamındadır):

- **U01–U08 (R4–R7):** Kale/Merge tavanları, 6 kaynaklı depo, offline %50/%75, inşaat/işçi hızlandırma, 12×12→20×20 köy genişleme.
- **U09–U15 (R8–R12):** 6 nadirlik/4 çağ eğrisi, R9 tavanlar (`+150%` savaş, `+200%` ekonomi, `+100%` geçici), 9×9 dünya & %20 yenileme, toprak kapasitesi/dış yapılar, +%25 karşı-sınıf & formasyon aralıkları.
- **U16 (R13):** Ahşap/Taş/Kale sur kademeleri, 30 sn raid uyarısı, %15 kaynak / %35 sur kayıp tavanı, gece çarpanı `1.35x`, aktif raid disconnect politikası (`AutoDefendThenResolve`).
- **U17 (R14):** 5 temel + nadir Kral yeteneği cooldown/çarpanları, XP eğrisi, 15 sn açık dünya respawn, 24 stud aura, GS bileşen ağırlıkları.
- **U18–U19 (R15):** 30 dk Hisar turu, %15 ekonomi-only Taç, 10 dk Boss RNG (%25 + 5 ıska garanti), katılımcı ölçekleme (`+35%/oyuncu`, savaş başında kilitli), %20 ücretli boss hasar tavanı, `%1` min katkı, `+25 Shard` birincilik bonusu.
- **U20 (R16):** 10 kat sabit zorluk (5 mini / 10 ana boss), `firstClear` / tekrar ödülleri, günlük `5` Sweep limiti.
- **U21–U23 (R17):** Saatlik fiyat (`±25%` salınım, `%15` alış/satış makası), 5 dk RNG stok/kota, işçisiz özel bina hızı, Altın (20 pity) / Kraliyet (10 pity) çark ağırlıkları (`10000 bps = %100`), 600 sn online iksir.
- **U24–U25 (R18):** 7 günlük giriş ödülleri, 3 aşamalı Anıt, başarımlar, haftalık sıralama ödülleri ve haftalık aynı rakip düello farm limiti (`3`).
- **U26 (R19):** 100 puan / 1–8 birim bütçe, nadirlik/çağ puan maliyetleri, 180 sn maç süresi, çift üretim bayrağı (`ALLOW_PVP_IN_PROD = false`, `ALLOW_RNG_ARENA_IN_PROD = false`).

---

## 4. R20 Bütünleşik QA İçin Ön Koşullar

1. İzole Studio DataStore (`IdleKingdoms_Studio_V1`) üzerinde çoklu oturum/rejoin, crash-recovery ve F05 / R3.3.1-TD01 / P2-R01 canlı testleri.
2. 8 oyunculu canlı sunucu ortamında chunk yenileme, `workspace:Raycast` LoS, NPC fizik/yol bulma, Fog replikasyonu ve istemci FPS/bellek ölçümü.
3. `U01–U26` geçici parametrelerinin kullanıcı denge incelemesi ve onayı.
4. `9/9` güvenlik bayrağı ve `SchemaMigrations.SCHEMA_VERSION = 7` R20–R23 kapıları kapanana kadar değişmez.
