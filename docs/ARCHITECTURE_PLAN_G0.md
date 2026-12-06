# Idle Kingdoms — G0.5 Mimari Genişletme Planı

Bu doküman mevcut V0.2 servislerini bozmadan sonraki aşamaların (RTS navigasyon, ortak savaş, genel RNG/Shard, koleksiyonlar ve modifier sistemi) hangi mevcut modüllere nasıl ekleneceğini tanımlar.

## 1. Korunacak Mevcut Çekirdek
- `Config.luau` — Veri odaklı tüm tanımların tek kaynağı.
- `GridMath.luau` — Plot-yerel grid koordinat dönüşümleri.
- `UnitCommands.luau` — Ortak emir sözleşmesi ve koordinat doğrulama (`isValidWorldPos`).
- `PlotService.luau` — Plot sahipliği, 12×12 `occupiedCells` ve görsel katman.
- `EconomyService.luau` — Atomik kaynak cüzdanı (özel bonus koşulları burada tutulmaz).
- `PlayerStateService.luau` — Sürümlü (`SCHEMA_VERSION = 2`) DataStore, migration ve oturum koruması.

## 2. Kontrollü Genişletme Noktaları

| Gelecek Sistem | Genişletilecek Modül | Planlanan Küçük Değişiklik |
|---|---|---|
| **Grid Tabanlı Navigasyon** | `GridMath.luau` + `UnitService` / `CombatService` | Mevcut `occupiedCells` üzerinden hafif A* veya waypoint listesi (`path: { Vector3 }`); düz hat hareketi bozulmadan adım adım geçiş. |
| **Ortak Hedefleme & Hasar** | Yeni `Targeting.luau` (Shared/Server) | `CombatService`, `KingService` ve gelecekteki düşman NPC'lerin ortak menzil/hedef/hasar hesabı. |
| **Kral + Asker + Düşman Savaşı** | `KingService` + `CombatService` | Kral'a `hp/damage/range` alanları eklenerek aynı `Targeting` döngüsüne bağlanması; yenilgide kalıcı kayıp olmadan köye dönüş. |
| **Genel RNG Ödül Tabloları** | `Config.RNG` + `RNGService` | `KEEP_VARIANTS` yapısını `TABLES[tableId]` sözlüğüne genelleme (Bina Planı, İşçi, Asker, Ekipman tabloları aynı `Roll(tableId)` fonksiyonunu kullanır). |
| **Shard Harcama & Pity** | `RNGService` | `shards` bakiyesiyle belirli varyant açma veya X Roll'da garantili Rare/Epic sayacı (`pityCounter` DataStore'a eklenir). *(Şu an Shard yalnızca birikiyor, harcama henüz uygulanmadı.)* |
| **Koleksiyonlar** | `RNGService` → `CollectionService` | `collection[category][id]` şemasıyla işçi/asker/bina/ekipman sahipliğinin tek yerde saklanması. |
| **Ortak Modifier Sistemi** | `RNGService.GetModifiers` → `ModifierService` | Aktif varyant, çağ, ekipman ve geçici boost çarpanlarını tek `GetPlayerModifiers(player)` tablosunda birleştirme. |
