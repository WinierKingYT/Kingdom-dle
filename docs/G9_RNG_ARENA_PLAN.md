# Idle Kingdoms — G9.4 Collection-Based RNG Arena Planı

**Referans Commit:** `587c7eb` · **Tarih:** 2026-12-08  
**Politika:** Mevcut `DuelService` + `SocialService` + `ModifierService` + `ContentCatalog` + `RNGService` + `PlayerStateService` altyapıları genişletilir; yeni bağımsız savaş motoru veya test framework'ü yazılmaz; 8/8 üretim güvenlik bayrağı (`ALLOW_RNG_ARENA_IN_PROD = false` dahil) kapalı tutulur; Roblox Studio Play başlatılmaz.

---

## 1. Amaç ve Oyun Modu Ayrımı

| Özellik | `ArmyDuel` (Mevcut — Varsayılan) | `CollectionArena` (G9.4 — Yeni) |
|---|---|---|
| Ortak Altyapı | `SocialService` davet, `DuelService` 4 izole arena (`Z = 200`), `DuelUnit` geçici kopya, 180 sn savaş, LoS/AoE, cleanup | Aynı ortak altyapı |
| Üretim Erişim Kapısı | `ALLOW_PVP_IN_PROD = false` | `ALLOW_PVP_IN_PROD = false` **VE** `ALLOW_RNG_ARENA_IN_PROD = false` |
| Katılım Gereksinimi | Aktif oturum + `CivId` + en az 1 canlı gerçek asker + Encounter/Düello yok | Aktif oturum + `CivId` + Çağ ≥ 1, Merge ≥ 0 + Encounter/Düello yok (**gerçek asker veya askeri bina gerekmez**) |
| Takım Seçimi | Gerçek `soldierId` listesi (`1–8`, benzersiz) | Kalıcı `soldierVariantId` listesi (`1–8`, aynı varyant tekrar edebilir, `≤ 100` puan bütçesi, `0` Shard/koleksiyon tüketimi) |
| Stat Politikası | `ModifierService.GetSoldierEffectiveStats(..., { excludeTerritoryBonuses = true })` (Kral + Skill + Varyant; Bölge hariç) | `ModifierService.GetSoldierEffectiveStats(..., { normalizedArena = true })` (**yalnızca Temel Sınıf + SoldierVariant**; Kral/Skill/Bölge/Level/Keep/Dünya hariç) |
| Hazırlık Gizliliği | Rakibin onaylanmamış takımı istemciye gönderilmez | Rakibin onaylanmamış takımı ve seçili varyantları istemciye gönderilmez |
| Kalıcı İstatistikler | `PersistentProfile.duelStats` (`wins`, `losses`, `draws`) | `PersistentProfile.arenaStats` (`arenaWins`, `arenaLosses`, `arenaDraws`, `arenaMatchesPlayed`) |
| Dedup Anahtarı | `ArmyDuel:<duelRunId>` → `recentDuelIds` (`32`, ekonomik `recentRewardIds`'den ayrı) | `CollectionArena:<duelRunId>` → `recentDuelIds` (`32`, ekonomik `recentRewardIds`'den ayrı) |
| Ekonomik Ödül | `0` (Gold/Kaynak/Shard/XP/Ekipman/Roll yok) | `0` (Gold/Kaynak/Shard/XP/Ekipman/Roll yok — `F05` riski genişletilmez) |

---

## 2. Geçici Puan Bütçesi (`provisional = true`)

- **Takım Bütçesi:** `100` puan (`1..8` asker; tam 100 kullanmak zorunlu değil).
- **Temel Sınıf Puanları:** `Infantry = 10`, `Archer = 10`, `Cavalry = 14`, `Mage = 12`.
- **Nadirlik Çarpanları:** `Common = 1.00`, `Uncommon = 1.10`, `Rare = 1.20`, `Epic = 1.35`, `Legendary = 1.50`.
- **Formül:** `ArenaCost = arenaCostOverride or math.ceil(BaseClassPoints * RarityMultiplier)` (pozitif tam sayı).

---

## 3. 4 Commit Uygulama Sırası

1. **G9.4-A:** `ALLOW_RNG_ARENA_IN_PROD = false`, `Config.DUEL.MODES` & `ARENA_BUDGET`, `ContentCatalog.ComputeArenaCost`, `DuelService` oyun modu + erişim kapıları, `SocialService` sabit modlu davet, `Bootstrap` wiring + bu plan belgesi.
2. **G9.4-B:** `ModifierService.GetSoldierEffectiveStats` (`normalizedArena = true`), `DuelService` koleksiyon tabanlı takım seçimi (`SelectDuelArmy` / `SelectArenaTeam` ortak hattı), 100 puan bütçe + sahiplik/Merge/Age/kategori/etkinlik doğrulaması, onay öncesi rakip gizliliği, başlangıç öncesi yeniden doğrulama.
3. **G9.4-C:** `PlayerStateService` kalıcı `arenaStats` (`arenaWins`, `arenaLosses`, `arenaDraws`, `arenaMatchesPlayed`), geriye uyumlu 0 varsayılanları, Merge/NewWorld koruması, mod-bağlı `recentDuelIds` tekilleştirme, gönüllü teslim vs teknik iptal ayrımı, tam izolasyon.
4. **G9.4-D:** `SharedWorldUI.luau` minimum mod seçimi & koleksiyon bütçeli takım kurucu, `StudioTestSuite.RunG94VerifySuite` (25 teknik kabul senaryosu), offline analitik arena denge simülasyonu (8 arketip, eşit bütçe vs eşit slot, Cavalry analizi, Merge 0 vs geç oyun, `arenaCostOverride` önerileri) ve 10 doküman güncellemesi + GitHub push.
