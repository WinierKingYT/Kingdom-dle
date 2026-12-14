# Idle Kingdoms V0.5 — R21.3 Roblox Studio Asset Integration

> **Dürüst Entegrasyon Durumu (Ayrıştırılmış):**
> - **Hazırlık (`Preparation`):** **86 / 86 Hazır (`PASS`)** — PNG bütünlüğü, RGBA şeffaflığı, SHA-256, boyutlar, 9-Slice sınırları, tekil mantıksal anahtar ve `AssetRegistry.luau` 1:1 eşleşmesi doğrulandı (`0` hata).
> - **Roblox Yüklemesi (`Upload`):** **0 / 86 — `AssetUploadPending`** — Bağlı Roblox Studio oturumu (`studios: []`) ve yetkili Open Cloud API anahtarı (`ROBLOX_API_KEY` tanımsız) bulunmadığı için canlı yükleme başlatılmadı; bulut v7 yerine (`placeId: 87777069132474`) dokunulmadı.
> - **ID Eşleştirme (`ID Mapping`):** **0 / 86** — `UploadedAssetIds.luau` boş (`{}`), `0` uydurma `rbxassetid://`.
> - **Canlı Studio Doğrulaması (`Live Studio Verification`):** **`NotRun` / `RuntimeVerificationPending`**.

---

## 1. Resmî Roblox Varlık Yükleme Yöntemleri Karşılaştırması

Yalnız resmî Roblox yöntemleri değerlendirildi; oturum çerezi (`.ROBLOSECURITY`) veya desteklenmeyen API'ler dışarıda bırakıldı.

| Yöntem | Otomasyon | Kullanıcı Müdahalesi | Yetkilendirme & Sahiplik | İzin / Kullanım | Hata Kurtarma | Karar |
| --- | --- | --- | --- | --- | --- | --- |
| **1. Roblox Studio Asset Manager Bulk Import** | Yarı-otomatik (toplu klasör seçimi) | Studio'da tek seferlik Bulk Import + ID eşleme dosyası | Kullanıcının kendi açık Studio oturumu (kişisel/grup sahibi doğrudan Studio'dan seçilir) | Doğrudan `Image` varlığı üretir; **Decal/Image çift ID riski yok** | Eksik/başarısız dosyalar `stage-bulk-import` ile yalnızca `UploadedUnchanged` dışındakiler tekrar paketlenir | **Seçilen Birincil Yöntem (İlk 86 PNG için en basit ve güvenli)** |
| **2. Roblox Open Cloud Assets API v1 (`POST /assets/v1/assets`)** | Tam otomatik (CI / CLI) | API key oluşturma + `creator` (`userId`/`groupId`) onayı | `x-api-key` (`asset:read`, `asset:write` kapsamı); anahtar **asla Git'e yazılmaz** | **Kritik:** `assetType: "Image"` kullanılmalıdır (`"Decal"` ID'si `ImageLabel.Image` içinde başarısız olur) | `operations/{operationId}` polling + `sha256` karşılaştırmasıyla sadece değişen dosyalar yüklenir | **İkincil Yöntem (İleride değişen tekil PNG güncellemeleri için)** |
| **3. Roblox Studio MCP (`open_cloud_invoke` / `upload_image`)** | Yarı-otomatik | Studio açık olmalı + yerel dizin izni + `creator` onayı | Studio MCP oturumu (`studio_id`) + Open Cloud kapsamı | Mevcut oturumda `list_roblox_studios` = `[]` (bağlı Studio yok) | MCP yanıtı `apply-ids` ile doğrudan `manifest.json`'a işlenebilir | **Koşullu Alternatif (Studio MCP bağlı olduğunda)** |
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

## 5. Durum Özeti Tablosu

| Aşama | Durum | Sayı / Detay |
| --- | --- | --- |
| **Hazırlık (`verify` + `stage-bulk-import`)** | **PASS (`Ready`)** | `86 / 86` PNG doğrulandı (`0` hata, `0` kırpık, `0` tekrarlanan anahtar, `1:1` `AssetRegistry` eşleşmesi) |
| **Roblox Yüklemesi** | **`AssetUploadPending`** | `0 / 86` yüklü (bağlı Studio yok, Open Cloud API anahtarı yok) |
| **ID Eşleştirme (`UploadedAssetIds.luau`)** | **`AssetUploadPending`** | `0 / 86` bağlı (`0` uydurma `rbxassetid://`) |
| **Canlı Studio Doğrulaması** | **`NotRun` / `RuntimeVerificationPending`** | 19 ekran, 9-Slice, ikon şeffaflığı ve moderasyon/izin kontrolü yükleme sonrası Studio'da yapılacak |
