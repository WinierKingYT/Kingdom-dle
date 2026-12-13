# Idle Kingdoms V0.5 — PART 2 Teknik Sözleşmesi (R8–R12)

**Dal:** `development/v0.5`
**Hedef Şema:** Schema v8 (İzole — Aktif runtime şeması `SchemaMigrations.SCHEMA_VERSION = 7` korunmuştur)
**Durum:** `OfflineVerified` (`1197/1197` offline Lune assertion) · `RuntimeVerificationPending` · `ProductionActivationBlocked`

---

## 1. Kapsam ve Modül Envanteri

PART 2, R7 kapanışındaki 3 güvenlik bulgusunu (`P2-F01..F03`) onarır ve R8–R12 mekanik katmanlarını izole V0.5 sözleşmesi altında kurar:

| Aşama | Modüller | Sorumluluk |
|---|---|---|
| **R7 Onarımları** | `ConstructionService.luau`, `VillageNpcService.luau`, `KingdomMergeService.luau` | `P2-F01` kanonik `gx/gz` + `localX/localZ` çakışma uyumu; `P2-F02` zorunlu `loadId` dedup + `maxCarryCapacity` + `worldContext`; `P2-F03` çoklu şablon `slotCap` toplaması + dış hedef doğrulaması |
| **R8 (A20–A22)** | `CollectionCatalogV05.luau`, `CollectionService.luau`, `CollectionV05PanelHelper.luau` | 6 nadirlik, 6 kategori, Çağ 1–4 eğrisi (`%25/50/75/100`), Irk kopya→Çağ 2–4→Shard dönüşümü, diğer kopya→Shard, atomik Shard açma/yükseltme, güvenli köy içi ücretsiz ırk değişimi, bağımsız Kral seçimi, sürüm korumalı set talebi |
| **R9 (A23)** | `ModifierConfigV05.luau`, `ModifierServiceV05.luau` | 9 bağlamlı merkezi stat/bonus hattı, `CollectionArena` tam izolasyonu, `OfflineEconomy` filtreleri, `AncientCitadel/ArmyDuel/CollectionArena` 0 ücretli hasar, `WorldBoss` %20 ücretli hasar tavanı, U11 tavanları, ücretsiz full-heal olmadan MaxHP yeniden hesabı, R4–R7 `CreateR4ToR7ModifierHook` |
| **R10 (A24–A26)** | `WorldConfigV05.luau`, `DynamicWorldService.luau` | Deterministik 9×9 (81 chunk) dünya, 8 oyuncu 12 kenar spawn ankrajı + R7 20×20 rezerv, garanti yakın Orman/Taş Ocağı, `AncientCitadel (0,0)` ve sabit K/G/D/B ana yolları, %20 chunk yenileme + 60 sn uyarı + 30 sn varlık kilidi + BFS bağlantılılık rollback, A* yol bulma + `navigationVersion` bayatlama tespiti, kaynak düğümleri, 3 kademeli Fog of War anti-bilgi-sızıntısı |
| **R11 (A27–A29)** | `TerritoryConfigV05.luau`, `TerritoryConquestService.luau` | Yetkili `ArmyCombatServiceV05` savaş kaydına dayalı PvE fetih + `battleId` tekilleştirme, PvP toprak saldırısı kapalı, R4 600 sn Merge fetih koruması, tek sahip mutex, süreli dış yapılar (`ProductionCamp`, `DefenseTower`, `ForwardBarracks`; `Keep/House/Monument` yasak), `ForwardBarracks` sınıf kapasitesi, `ProductionCamp` offline dışı (`0`), 0 muhafızda otomatik kayıp yok, haydut karşı saldırı kaybı (yapı/iş temizliği + dış şablon askıya alma + hayatta kalan NPC overcap-güvenli koruma), aynı dünya Merge koruması, R3 `SessionFenceRejoin` tabanlı 300 sn rejoin köprüsü (bağlantısızken 0 üretim + cross-server `worldRunId` izolasyonu) |
| **R12 (A30–A32)** | `CombatConfigV05.luau`, `ArmyCombatServiceV05.luau`, `WorldArmyV05PanelHelper.luau` | Tek saldırı otoritesi ve ortak cooldown (F02: normal düşman + WorldBoss), +%25 karşı-sınıf üçgeni (`Infantry>Cavalry>Archer>Infantry`), deterministik Büyücü AoE, overkill hariç hasar, 4 saf konumsal formasyon (gizli hasar/savunma çarpanı = `1.0`), ordu grubu izolasyonu + muhafız koruması, `Stop/Hold/Return` `commandGeneration` artışı (F07), açık dünya gerçek ölümü vs geçici kopya (`Encounter/ArmyDuel/CollectionArena`) ayrımı, opsiyonel ücretli otomatik yenileme (`deathId` dedup, R7 eğitim delegasyonu, Merge sıfırlamasında kapalı) |

---

## 2. Geçici Denge Parametreleri (U01–U15)

Tüm V0.5 yapılandırma modülleri `PROVISIONAL_UNAPPROVED = true` ve `ENABLED_IN_PRODUCTION = false` bayraklarını taşır:

- **U01–U08 (R4–R7):** Kale/Merge tavanları, 6 kaynaklı depo kapasiteleri, offline %50/%75 eğrisi, inşaat/işçi hızlandırma ve 12×12→20×20 köy genişleme maliyetleri.
- **U09–U10 (R8):** 6 nadirlik Shard açma/yükseltme maliyetleri, `%25/50/75/100` Çağ 1–4 eğrisi, ırk tavanları (`<= %30` ekonomi, `<= %20` savaş), özel üretim binası ile koleksiyon varyantı sahipliği ayrımı.
- **U11 (R9):** Kalıcı savaş tavanı (`+150%`), kalıcı ekonomi tavanı (`+200%`), geçici buff tavanı (`+100%`), Kral aura yarıçapı (`24 stud`), WorldBoss ücretli hasar tavanı (`+20%`).
- **U12 (R10):** 9×9 (81 chunk), 8 oyuncu, 600 sn yenileme aralığı, %20 toplu yenileme, 60 sn uyarı, 30 sn varlık kilidi, ana yol maliyet çarpanı (`0.75`).
- **U13 (R11):** Taban toprak kapasitesi (`2 + 2*mergeCount`), dış yapı maliyetleri, `ForwardBarracks +4` asker kapasitesi, 300 sn rejoin rezervi.
- **U14–U15 (R12):** 4 sınıf taban statları, `+%25` karşı-sınıf bonusu, Büyücü AoE (`10 stud`, max 3 hedef, `%50` hasar), 4 formasyon konumsal mesafeleri.

---

## 3. Kabul Kriterleri Matrisi (A20–A32)

| Kriter | Kapsam | Offline Durumu | Canlı Durum | Üretim Kapısı |
|---|---|---|---|---|
| **A20–A22** | R8 Irklar, 6 nadirlik, Çağ 1–4, Shard yükseltme, güvenli köy içi ırk değişimi, bilinmeyen legacy ID koruması | `OfflineVerified` (`r8_r12_part2_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A23** | R9 9 bağlam, Arena/Offline/Citadel/WorldBoss filtreleri, MaxHP free-heal engeli, R4–R7 hook | `OfflineVerified` (`r8_r12_part2_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A24–A26** | R10 deterministik 81 chunk, 8 oyuncu tahsisi (A24), korumalı yenileme + BFS rollback (A25), A* + generation bayatlama + 3 kademeli Fog anti-sızıntı (A26) | `OfflineVerified` (`r8_r12_part2_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A27–A29** | R11 yetkili savaş kaydına dayalı PvE fetih + PvP engeli + dış yapılar (A27), haydut kaybı + 0 muhafız (A28), R3 SessionFenceRejoin tabanlı 300 sn rejoin köprüsü (A29) | `OfflineVerified` (`r8_r12_part2_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |
| **A30–A32** | R12 F02 tek cooldown, +%25 üçgen, Mage AoE, overkill hariç, saf formasyon, F07 komut fenci, gerçek vs kopya ölüm, ücretli otomatik yenileme | `OfflineVerified` (`r8_r12_part2_tests`) | `RuntimeVerificationPending` | `ProductionActivationBlocked` |

---

## 4. R13–R19 İçin Hazırlanan Entegrasyon Kancaları (Tam Geliştirme Ertelendi)

- **R13 (Surlar/Kapılar):** R7 `BuildWallBoundaryContract` + R12 `ArmyCombatServiceV05.ExecuteAttack` `losChecker` ve `inSafeVillageRing` kancaları.
- **R14 (Antik Hisar/Anıtlar):** R9 `ModifierServiceV05` `monumentBonuses`/`citadelBonuses` + R10 `AncientCitadel (0,0)` kalıcı koruma.
- **R15 (Dünya Bossu):** R10 `TriggerWorldEventHook("WorldBossR15")` + R9 `WorldBoss` %20 ücretli hasar tavanı + R12 F02 ortak cooldown + overkill hariç katkı.
- **R16–R19 (Encounter/Arena/Ticaret/Monetizasyon):** R9 `CollectionArena`/`ArmyDuel`/`Encounter` izolasyonu, R12 geçici kopya ölüm ayrımı (`realUnitLoss = false`), `MarketplaceService.ProcessReceipt` KAPALI.
