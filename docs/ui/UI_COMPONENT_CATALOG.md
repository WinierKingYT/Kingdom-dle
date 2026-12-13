# Idle Kingdoms V0.5 — R21 Ortak UI Bileşen Kataloğu

Tüm Crownwood GUI bileşenleri `v05_test_src/Client/CrownwoodUI/` altında hafif, harici framework'süz ve aktif v7 HUD'ından tamamen izole olarak uygulanmıştır.

| Modül / Bileşen | Dosya | Sorumluluk & Özellikler |
| --- | --- | --- |
| `DesignTokens` | `CrownwoodUI/DesignTokens.luau` | Crownwood hex paleti, 6 nadirlik + renk-dışı şekil ipuçları, 4 koleksiyon çağı, 4px boşluk ızgarası, tipografi ölçeği, 10 katmanlı `DisplayOrder`, 4 masaüstü kırılımı (`1366×768`..`2560×1440`), 5 ana sekme, 6 kaynak. |
| `Theme` | `CrownwoodUI/Theme.luau` | `HexToRGB`, `Color`, Türkçe sayı/süre/hız biçimlendiricileri (`FormatNumber`, `FormatDuration`, `FormatRatePerMin`), 5 malzeme ve 6 buton varyantı. |
| `AssetRegistry` | `CrownwoodUI/AssetRegistry.luau` | `assets/ui/manifest.json` ile 1:1 eşleşen 85 mantıksal `assetId`, 9-Slice `SliceCenter`/`SliceScale`, `BindUploadedIds`, `GetImageProps`. Sıfır uydurma `rbxassetid://`. |
| `ScreenStateController` | `CrownwoodUI/ScreenStateController.luau` | Saf Luau durum yöneticisi: sekme/pencere aç-kapa, modal arka plan kilidi (`IsBlockedByModal`), çift-tıklama engeli (`TryLockAction`/`UnlockAction`), değişmeyen snapshot atlama (`ShouldRenderSnapshot`), PC `UIScale` hesabı ve PC ayarları. |
| `Components.CreateLayeredScreenGuis` | `CrownwoodUI/Components.luau` | 10 `ScreenGui` katmanı (`WorldHud=10` .. `CriticalAlerts=100`), `IgnoreGuiInset=false`, ortak `UIScale`. |
| `Components.CreatePanel` | `CrownwoodUI/Components.luau` | `CanvasGroup` tabanlı katmanlı panel: gölge/zemin gradyanı + `UIStroke` + 9-Slice `ImageLabel` (`Active=false`) + Kraliyet başlık sancağı + kapatma butonu. |
| `Components.CreateButton` | `CrownwoodUI/Components.luau` | 6 varyant (`Primary`, `Secondary`, `Confirm`, `Danger`, `Locked`, `Tab`), `TweenService` hover/press mikro animasyonları, kilitli/pasif durum. |
| `Components.CreateProgressBar` | `CrownwoodUI/Components.luau` | `TweenService` destekli yumuşak ilerleme çubuğu (depo, Kale, inşaat, eğitim, pity). |
| `Components.CreateRarityCard` | `CrownwoodUI/Components.luau` | 6 nadirlik çerçevesi + renk-dışı nadirlik rozeti + 4 Koleksiyon Çağı arması + kilitli/seçili durum. |
| `Components.CreateScrollList` | `CrownwoodUI/Components.luau` | `AutomaticCanvasSize = Y`, altın kaydırma çubuklu liste. |
| `Components.CreateToastManager` | `CrownwoodUI/Components.luau` | Sağ-üst tıklama engellemeyen (`Active=false`) geçici bildirim kuyruğu. |
| `Components.ShowModal` | `CrownwoodUI/Components.luau` | `ModalDimmer` (`Active=true`, `Modal=true`) + `ModalWindows` üzerinde yıkım ve Merge çift onay penceresi. |
