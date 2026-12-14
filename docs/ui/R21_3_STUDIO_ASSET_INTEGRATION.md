# Idle Kingdoms V0.5 — R21.3 Roblox Studio Asset Integration

> **Dürüst Entegrasyon Durumu (Ayrıştırılmış — R21.3a Güncellemesi):**
> - **Hazırlık (`Preparation`):** **86 / 86 Hazır (`PASS`)** — PNG bütünlüğü, RGBA şeffaflığı, SHA-256, boyutlar, 9-Slice sınırları, tekil mantıksal anahtar ve `AssetRegistry.luau` 1:1 eşleşmesi doğrulandı (`0` hata).
> - **Roblox Yüklemesi (`Upload`):** **86 / 86 Yüklü (`UploadedToRoblox`, `86/86 Approved`)** — İzole Studio MCP (`open_cloud_invoke`, `POST /assets/v1/assets`, `assetType: "Image"`, kişisel hesap `userId: 367480623`, **private** / Creator Store'da yayınlanmadı, `expectedPrice: 0` / `0 Robux`) üzerinden yüklendi. Üretim v7 yerine (`placeId: 87777069132474`) dokunulmadı.
> - **ID Eşleştirme (`ID Mapping`):** **86 / 86 Eşleşmiş (`UploadedUnchanged`)** — `assets/ui/manifest.json` ve otomatik üretilen `v05_test_src/Client/CrownwoodUI/UploadedAssetIds.luau` 1:1 doğrulanmış gerçek `rbxassetid://` değerlerini içerir (`0` uydurma ID, `0` çift ID).
> - **Canlı Studio Doğrulaması (`Live Studio Verification`):** **86 / 86 `ContentProvider:PreloadAsync` → `Enum.AssetFetchStatus.Success` (`0` hata, `0` beklemede)** · Görünür canlı GUI `ImageLabel.IsLoaded`: Ana HUD **`26/26`**, Köy **`14/14`**, Koleksiyon Kitabı **`20/20`** (`2/2` ayrılmış Efsanevi taç katmanı dahil), Günlük Ödül **`8/8`** · Gerçek asenkron fallback doğrulaması **PASS** (`badStatus=Failure`, `fallbackTriggered=true`, yalnız başarısız varlık düştü). Kapsamlı masaüstü/mobil görsel cilalama **R21.4** kapsamındadır.

---

## 1. Resmî Roblox Varlık Yükleme Yöntemleri Karşılaştırması

Yalnız resmî Roblox yöntemleri değerlendirildi; oturum çerezi (`.ROBLOSECURITY`) veya desteklenmeyen API'ler dışarıda bırakıldı.

| Yöntem | Otomasyon | Kullanıcı Müdahalesi | Yetkilendirme & Sahiplik | İzin / Kullanım | Hata Kurtarma | Karar |
| --- | --- | --- | --- | --- | --- | --- |
| **1. Roblox Studio Asset Manager Bulk Import** | Yarı-otomatik (toplu klasör seçimi) | Studio'da tek seferlik Bulk Import + ID eşleme dosyası | Kullanıcının kendi açık Studio oturumu (kişisel/grup sahibi doğrudan Studio'dan seçilir) | Doğrudan `Image` varlığı üretir; **Decal/Image çift ID riski yok** | Eksik/başarısız dosyalar `stage-bulk-import` ile yalnızca `UploadedUnchanged` dışındakiler tekrar paketlenir | **Seçilen Birincil Yöntem (İlk 86 PNG için en basit ve güvenli)** |
| **2. Roblox Open Cloud Assets API v1 (`POST /assets/v1/assets`)** | Tam otomatik (CI / CLI) | API key oluşturma + `creator` (`userId`/`groupId`) onayı | `x-api-key` (`asset:read`, `asset:write` kapsamı); anahtar **asla Git'e yazılmaz** | **Kritik (Resmî `usage-assets.md`):** `assetType: "Image"` kullanılmalıdır. `"Decal"` ayrı bir görsel alt-varlığı oluşturur; Studio Properties penceresi Decal ID'sini otomatik dönüştürse de **script atamaları (`ImageLabel.Image = "rbxassetid://..."`) dönüştürmez**, bu nedenle kod tarafında doğrudan `Image` ID'si gerekir. | `operations/{operationId}` polling + `sha256` karşılaştırmasıyla sadece değişen dosyalar yüklenir | **İkincil Yöntem (CI/CLI için)** |
| **3. Roblox Studio MCP (`open_cloud_invoke` / `POST /assets/v1/assets`)** | Tam otomatik (Studio OAuth) | Per-place `asset:read`/`asset:write` + onaylı yükleme dizini + kullanıcı sahiplik onayı | Studio Assistant MCP OAuth (`userId: 367480623`, private, `expectedPrice: 0`) | API anahtarı saklamadan doğrudan `Image` ID'si ve `moderationResult.moderationState` döndürür | Operasyon polling + `tools/ui_asset_sync.py apply-ids` | **R21.3a'da Kullanılan Aktif Yöntem (86/86 PASS)** |
| **4. Özel Studio Plugin** | Otomatik | Plugin kurulumu & bakımı | Studio oturumu | Ek bakım yükü; 86 statik PNG için gereksiz soyutlama | Özel hata yönetimi gerektirir | **Reddedildi (Gereksiz karmaşıklık)** |
| **5. Tek Tek Manuel Yükleme** | Yok | 86 × manuel yükleme + kopyala-yapıştır | Studio oturumu | Çok yüksek insan hatası ve yanlış eşleştirme riski | Takibi zor | **Reddedildi (Hata riski yüksek)** |

---

## 2. Varlık Yaşam Döngüsü ve Tek Manifest Sözleşmesi

İkinci bir manifest dosyası oluşturulmadı; mevcut [`assets/ui/manifest.json`](../../assets/ui/manifest.json) genişletildi (`version: "R21.3"`, `integrationState: "AssetUploadPending"`).

Her üretim varlığı şu kalıcı alanları taşır:
- `assetId`, `category`, `sourcePath`, `width`, `height`, `bytes`, `sha256`
- `robloxAssetId`, `uploadedSha256`, `uploadStatus`
- `ownership` (`creatorType`, `creatorId`, `scope`)
- `lastVerificationStatus`, `lastVerifiedAt`, `uploadError`

### 6 Durumlu Yaşam Döngüsü (`ui_asset_sync.py` & `AssetRegistry.ClassifyLifecycleState`)
1. **`NotUploaded`**: `robloxAssetId == ""` ve `uploadStatus == "LocalSourceReady_NotUploadedToRoblox"`.
2. **`UploadedUnchanged`**: Geçerli `rbxassetid://[1-9][0-9]*`, `uploadStatus == "UploadedToRoblox"` ve `uploadedSha256 == diskSha256`. *(Tekrar yüklenmez!)*
3. **`LocalFileChanged`**: Geçerli ID var fakat `uploadedSha256 != diskSha256`. *(Yalnız değişen bu dosya tekrar paketlenir.)*
4. **`UploadFailed`**: `uploadStatus == "UploadFailed"`.
5. **`PendingModeration`**: Geçerli ID var fakat `uploadStatus == "PendingModeration"`.
6. **`InvalidMapping`**: Geçersiz ID biçimi (`rbxassetid://0`, metin vb.), ID'siz `UploadedToRoblox` veya `uploadedSha256` eksikliği.

---

## 3. Çalışma Zamanı Bağlantısı ve Güvenli Fallback

```text
assets/ui/manifest.json
        │
        ▼  (python tools/ui_asset_sync.py apply-ids <map.json>)
v05_test_src/Client/CrownwoodUI/UploadedAssetIds.luau   (otomatik üretilir; şu an {})
        │
        ▼  (modül yüklenirken pcall ile otomatik bağlanır)
v05_test_src/Client/CrownwoodUI/AssetRegistry.luau
  - BindUploadedIds(): bozuk ID, rbxassetid://0, bilinmeyen anahtar ve çift ID'yi reddeder
  - MarkLoadFailed(id, reason): yalnız başarısız varlıkta fallback'e düşer; diğerleri çalışır
        │
        ▼
v05_test_src/Client/CrownwoodUI/Components.luau
  - applyNineSliceOverlay(): pcall korumalı; görsel yok/hatalıysa Crownwood katmanlı
    ahşap/parşömen/altın UIGradient + UIStroke yedeği altta hatasız görünmeye devam eder.
```

---

## 4. Kullanıcı İçin Adım Adım Yükleme Talimatı

> **Uyarı:** Aktif bulut v7 üretim yerine (`placeId: 87777069132474`) yükleme **yapmayın** ve API anahtarlarını **asla Git deposuna kaydetmeyin**.

### Yol A — Roblox Studio Asset Manager Bulk Import (Önerilen)
1. Yükleme öncesi doğrulama ve paketleme çalıştırın:
   ```powershell
   python tools/ui_asset_sync.py verify
   python tools/ui_asset_sync.py stage-bulk-import
   ```
   Bu komut **yalnız 86 üretim PNG'sini** (`source/`, `screens/`, `preview_sheet.jpg` hariç) gitignored `assets/ui/.bulk_import_stage/` klasörüne `<assetId>.png` adıyla ve boş şablon `uploaded_ids_template.json` ile hazırlar.
2. İzole test yerini (`IdleKingdoms_V05_MemoryTest.rbxlx`) Roblox Studio'da açın (veya varlıkların sahip olmasını istediğiniz geliştirici grubunun/hesabının Studio oturumunda açın).
3. `View -> Asset Manager -> Images -> Bulk Import` ile `assets/ui/.bulk_import_stage/*.png` dosyalarının tamamını seçip içe aktarın.
4. Oluşan gerçek `rbxassetid://<id>` değerlerini `assets/ui/.bulk_import_stage/uploaded_ids_template.json` kopyasına (ör. `uploaded_ids.json`) yazın.
5. ID eşleştirmesini uygulayın ve doğrulayın:
   ```powershell
   python tools/ui_asset_sync.py apply-ids uploaded_ids.json --owner "User:<UserId>"
   python tools/ui_asset_sync.py verify
   python tools/ui_asset_sync.py status
   rojo build v05_test.project.json -o IdleKingdoms_V05_MemoryTest.rbxlx
   ```
6. `IdleKingdoms_V05_MemoryTest.rbxlx` içinde Play başlatıp 19 ekranda görsel, 9-Slice, izin ve moderasyon kontrolünü yapın.

### Yol B — Yetkili Studio MCP veya Open Cloud Assets API (İsteğe Bağlı)
- Studio MCP kullanılacaksa izole `IdleKingdoms_V05_MemoryTest.rbxlx` yerini Studio'da açık tutun ve `creator` (`User`/`Group`) sahipliğini onaylayın.
- Open Cloud CLI kullanılacaksa `ROBLOX_API_KEY` ortam değişkenini yalnız yerel oturumda tanımlayın, `assetType: "Image"` parametresini koruyun ve dönen gerçek ID'leri yine `python tools/ui_asset_sync.py apply-ids` üzerinden işleyin.

---

## 5. Durum Özeti Tablosu (R21.3a Canlı Doğrulama)

| Aşama | Durum | Sayı / Detay |
| --- | --- | --- |
| **Hazırlık (`verify` + `stage-bulk-import`)** | **PASS (`Ready`)** | `86 / 86` PNG doğrulandı (`0` hata, `0` kırpık, `0` tekrarlanan anahtar, `1:1` `AssetRegistry` eşleşmesi) |
| **Roblox Yüklemesi (Pilot 3 + Toplu 83)** | **PASS (`Uploaded`)** | **`86 / 86`** yüklü (`userId: 367480623`, private, `0 Robux`, **`86/86 Approved`**, `0` başarısız, `0` moderasyon bekleyen) |
| **ID Eşleştirme (`UploadedAssetIds.luau`)** | **PASS (`UploadedUnchanged`)** | **`86 / 86`** tekil gerçek `rbxassetid://` eşleşmesi (`0` uydurma ID) |
| **Canlı Runtime Fetch & Fallback** | **PASS** | **`86 / 86`** `ContentProvider:PreloadAsync` → `Success`; görünür `ImageLabel.IsLoaded` `68/68` (`26` HUD + `14` Köy + `20` Koleksiyon + `8` Günlük Ödül); `pcall` asenkron kanıt olarak kullanılmaz — `WatchImageLoad` (`GetAssetFetchStatus` + `GetAssetFetchStatusChangedSignal` + `IsLoaded`) geçici `Loading`/`TimedOut` gecikmelerini kalıcı hata saymadan yalnızca `Failure` durumunda fallback tetikler |

### R21.3a Gerçek Studio Ekran Görüntüleri (`docs/ui/screenshots/r21_3a/`)
- `pilot_3assets.jpg`: 3 varlıklı pilot (`panel_wood_main`, `btn_primary_gold`, `res_gold`)
- `hud_main_live.jpg`: Ana HUD, 6 kaynak ikonu ve alt 5 sekme
- `village_management_live.jpg`: Köy yönetim ekranı
- `collection_book_live.jpg`: Koleksiyon kitabı, 6 nadirlik çerçevesi ve ayrılmış esnemeyen Efsanevi taç katmanı
- `daily_rewards_live.jpg`: 7 günlük görsel ödül şeridi

### R21.4 Görsel QA İçin Kaydedilen Bulgular (R21.3a'da Değiştirilmedi)
1. **`CanvasGroup` + `UIGradient` Kararması:** `Components.CreatePanel` içindeki `CanvasGroup` üzerine doğrudan `UIGradient` konulduğunda Roblox tüm alt çocukları koyu kahverengiyle çarparak panel içini karartmaktadır (R21.4'te arka plan `Frame` katmanına taşınmalı).
2. **Buton 9-Slice Metin Çakışması:** `Components.CreateButton` içindeki `applyNineSliceOverlay` (`ZIndex = 4`) `TextButton.Text` ile aynı `ZIndex`'te kaldığından bazı butonlarda görsel katman metnin üstüne binebilmektedir; ayrıca `btn_primary_gold.png` 54px yükseklikte ince çubuk oranında görünmektedir (R21.4'te `TextLabel` katmanı veya `ZIndex`/slice oranı iyileştirilmeli).
