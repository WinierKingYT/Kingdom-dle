# Idle Kingdoms — Oyun Tasarımı V0.2
## Dual Control, RNG, Idle Tycoon & Playable King

**Sürüm:** 0.2 · 6 Aralık 2026  
**Önceki Referans:** `Idle_Kingdoms_Proje_Tasarimi_V0.1.md` (S0–S5 / V0.0.1–V0.0.3 temeli korunur)

## 1. Kesinleşen Oyun Kimliği
- **Platform:** Roblox (Luau + Rojo)
- **Görsel Tarz:** 2.5D izometrik, stilize 3D çevre ve 2D piksel karakterler.
- **Eşit Öncelikli Ana Mekanikler:** **RNG** ve **Idle Tycoon**.
- **Çift Kontrol:** Varsayılan **Basit Kontrol** (çocuk dostu, sayısal işçi dağıtımı ve tek tık ordu emirleri) + isteğe bağlı **Gelişmiş RTS Kontrol** (kutu seçimi, sağ tık bağlamsal emirler, Shift ekleme/çıkarma).
- **Playable King:** Oyuncunun `CharacterAutoLoads = false` düzenini bozmadan kontrol edebileceği özel 2.5D hükümdar karakteri (aktif oynanış değerli ama zorunlu değil).
- **Sosyal Rekabet & PvP:** İsteğe bağlı.

## 2. Temel Mimari Katmanlar
1. **Ortak Emir & Birim Altyapısı (F1):** `Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`. Basit mod, gelişmiş mod ve otomasyon aynı emir hattını kullanır; manuel emir otomasyonu geçersiz kılar.
2. **Çift Kontrol Sistemi (F2):** Basit işçi/ordu yönetimi + Gelişmiş RTS seçimi (kutu seçimi, sağ tık emirler). Mod değişiminde emirler korunur.
3. **RNG & Koleksiyon Altyapısı (F3):** Sunucu otoriteli Roll, şeffaf olasılıklar, ilk uygulama olarak **Ana Bina Varyantları** (Standart, Ekonomi, Askeri) ve ortak modifier/bonus hesabı.
4. **Playable King (F4):** Özel 2.5D hükümdar karakteri, hareket, serbest/takip kamera geçişi, kaynak toplama (NPC otomasyonuyla paralel).
5. **Ordu & Savaş Genişletmesi (F5):** Ordu / Squad / Bireysel birim yönetimi, piyade & okçu, RNG ödül bağlantısı.
6. **Birleşik Oynanabilirlik Testi (F6):** Tüm döngünün tek oturumda doğrulanması.

## 3. F0 Mevcut Mimari İnceleme Özeti
- **Korunanlar:** `Config`, `GridMath`, `PlotService`, `EconomyService`, `BuildingService`, `PlayerStateService`, `CameraController`, `InputController`, `HUDController`, `Rojo 7.7.1`.
- **F1 Değişikliği:** `ReplicatedStorage/Shared/UnitCommands.luau` eklenir; `UnitService` ve `CombatService` ortak emir sözleşmesine (`IssueUnitCommand`) bağlanır. Eski `AssignWorker` ve `AttackCamp` remote'ları geriye dönük uyumluluk için korunur.
- **Güncellenen Kararlar:** `DEC-003` (Playable King özel 2.5D karakter olarak eklenecek; `CharacterAutoLoads = false` korunacak) ve `DEC-007` (Ortak Emir Altyapısı).
