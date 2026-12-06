# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-06  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1` (`288.597` bayt derleme OK)  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **W3.1 (`b3c0595`) ve P1 (Civilization Progression: `SkillService`, `ModifierService`, `SkillTreeUI`, `WoodGatherSpeed`, `WorkerCarryCapacity`, `HouseCapacity`, Veri Odaklı Bina Sınırları & Schema v4) tamamlandı, canlı Studio Play'de doğrulandı ve GitHub'a push edildi.** P2'ye (Passive Gold Economy) geçmeden önce kullanıcı incelemesi bekleniyor.

---

## 1. Güncel Kaynak Dosya Envanteri (`src/` — 16 Luau Script)

- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `Config.luau` — `WORLD_BOUNDS`, `REGIONS` (`SharedForest`, `SharedQuarry`), `PROTECTED_ROADS`, `BUILDINGS`, `WORKER`, `RESOURCE_TYPES`, `OFFLINE` (`ALLOW_DEPLETABLE = false`), `SOLDIER_TYPES`, `ENEMIES.Slime`, `KING_COMBAT`, `RNG` (`KeepVariantBanner`, `EquipmentBanner`, `GetContentDef`).
  - `GridMath.luau` — 12×12 plot grid koordinat dönüşümleri.
  - `UnitCommands.luau` — Ortak emir sözleşmesi (`Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`, `ResumeAuto`) ve `isValidWorldPos`.
- **Sunucu (`src/ServerScriptService/`):**
  - `Bootstrap.server.luau` — Sunucu yaşam döngüsü, tüm Remote sözleşmeleri, `120 sn` periyodik kayıt, `BindToClose`, Studio-only `StudioTestHook`.
  - `Services/PlotService.luau` — 4 plot, 12×12 grid, korunan yollar görseli, `NavigationService` engel senkronizasyonu.
  - `Services/NavigationService.luau` — Dünya-geneli 8 yönlü A\* (`CELL = 6`, `[-180, +180]`, köşe kesme önlemeli), `FollowPath`.
  - `Services/ResourceService.luau` — Plot + ortak dünya tükenebilir kaynakları (`Tree 50`, `Rock 60`, `Farm` tükenmez), `CanPlayerAccess`, atomik `Consume`, bellek temizliği (`nodes[id] = nil`) ve sınırlı yeniden doğuş.
  - `Services/EconomyService.luau` — Sunucu otoriteli `Wood/Stone/Food` cüzdanı.
  - `Services/BuildingService.luau` — Ev (Lv.1–2) & Kışla yerleşimi, nüfus ve ordu kapasitesi.
  - `Services/UnitService.luau` — İşçi simülasyonu, kalıcı `assignedResourceType`/`assignedRegionId`, `"WaitingForResource"` bekleme/devam, Skill Tree stat hazırlık kancaları.
  - `Services/CombatService.luau` — Piyade/Okçu, `EnemyCamp` ve `Slime_1` genel hedefleme, `DamageMob` + `%35` ekipman ganimeti.
  - `Services/KingService.luau` — Özel 2.5D Playable King, O(1) engel kaydırma, ortak dünya `TryGatherNearest`, ortak savaş `TryAttackNearest`, `RefreshStats`.
  - `Services/RNGService.luau` — Genel `RollTable`, FIFO `requestId` dedup, `UnlockWithShards`, `EquipItem`.
  - `Services/PlayerStateService.luau` — `SCHEMA_VERSION = 3`, atomik `UpdateAsync` oturum kilidi + `saveRevision`, kalıcı işçi görevi kayıt/yükleme, `ALLOW_DEPLETABLE = false` offline kuralı.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — İzometrik `Scriptable` kamera (`WORLD_BOUNDS` uyumlu), Kral takip (`K`) ve köy ziyareti.
  - `InputController.client.luau` — Basit + RTS kutu seçimi, sağ tık bağlamsal emirler (`SharedRegions` kaynakları, `Mobs`, `EnemyCamp`, `Move`), Kral `WASD/E/F`.
  - `HUDController.client.luau` — Üst kaynak/hız barı, `[İşçiler]` (`Ortak Orman +1` / `Ortak Maden +1`), `[İnşa]`, `[Ordu]`, `[RNG]`, `[Ekipman]`, `[Rekabet]`, `[Kral]`.

---

## 2. Onaylanan Sıradaki Aşamalar

1. **W3 — Oduncu ve Madenci Kampları:** Ana köy dışı izinli inşaat alanları, dünya koordinatı yerleşimi, bölge bazlı bina izinleri.
2. **P1 — Civilization Progression:** `WoodGatherSpeed`, `WorkerCarryCapacity`, `HouseCapacity`, ortak modifier çekirdeği, veri odaklı bina sınırları.
3. **P2 — Passive Gold Economy:** `Gold` para birimi, Ev/bina seviyelerinden merkezi pasif gelir, Skill Tree gelir geliştirmeleri, AFK kazanç kuralları.
4. **W4–W5 — Ordu, Kamp Koruması & Savunma Kuleleri.**
