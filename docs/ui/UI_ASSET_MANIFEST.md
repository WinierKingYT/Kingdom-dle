# Idle Kingdoms V0.5 — R21 Görsel Varlık Manifesti & Studio İçe Aktarma Kılavuzu

- **Makine Okunur Manifest:** `assets/ui/manifest.json`
- **Toplam Üretilen Katmanlı Şeffaf PNG:** **86** (`85` ana varlık + R21.2'de 9-Slice gövdeden ayrılan `rarity_legendary_crown_crest.png`; her biri `manifest.json` içinde `sha256` ve `bytes` ile doğrulanır, `0` kenar kırpığı)
- **Konsept, Referans & QC Görselleri (`assets/ui/screens/` & `assets/ui/`):** 4 tasarım/HUD mockup'ı + 2 R22 2D stil referans sayfası + `r21_2_before_after_qc.png` + `assets/ui/preview_sheet.jpg`
- **Roblox'a Yüklenen (`UploadedToRoblox`):** **`0`** *(üretim/bulut yerine yayın yapılmadı; sıfır uydurma `rbxassetid://`)*
- **Yerel Hazır Kaynak (`LocalSourceReady_NotUploadedToRoblox`):** **86 / 86**

## Kategori Dağılımı (`assets/ui/`)
| Kategori | Dizin | Adet | Boyut | 9-Slice |
| --- | --- | --- | --- | --- |
| Paneller & Sancaklar | `assets/ui/panels/` | 6 | `256×256` / `256×128` / `256×64` | Evet |
| Butonlar | `assets/ui/buttons/` | 6 | `256×128` | Evet |
| Nadirlik Çerçeveleri & Taç Arması | `assets/ui/rarity/` | 7 (`6` çerçeve + `1` esnemeyen taç) | `256×256` / `128×64` | Çerçeveler Evet, Taç Hayır |
| Koleksiyon Çağ Armaları | `assets/ui/badges/` | 4 | `128×128` | Hayır |
| Kaynak İkonları | `assets/ui/icons/resources/` | 6 | `128×128` | Hayır |
| Bina İkonları | `assets/ui/icons/buildings/` | 16 | `128×128` | Hayır |
| Asker, Komut & Formasyon | `assets/ui/icons/units/` | 16 | `128×128` | Hayır |
| Sistem & İksir İkonları | `assets/ui/icons/system/` | 16 | `128×128` | Hayır |
| Çark Katmanları | `assets/ui/cards/` | 3 | `256×256` / `128×128` | Hayır |
| Portre & Irk Armaları | `assets/ui/portraits/` | 6 | `256×256` | Hayır |
| Kaynak Sprite Sayfaları | `assets/ui/source/` | 7 | Orijinal PNG | Kaynak |
| Konsept & R22 Sayfaları | `assets/ui/screens/` | 6 | `1600×900` / `1920×1080` | Referans |

## Roblox Studio İçe Aktarma (Bulk Import) Talimatı
1. İzole test yerini (`IdleKingdoms_V05_MemoryTest.rbxlx`) Roblox Studio'da açın (aktif bulut v7 üretim yerine **yüklemeyin**).
2. `View -> Asset Manager -> Images -> Bulk Import` ile `assets/ui/panels`, `buttons`, `rarity`, `badges`, `icons`, `cards`, `portraits` klasörlerindeki 85 PNG'yi içe aktarın.
3. Oluşan gerçek `rbxassetid://<id>` değerlerini `v05_test_src/Client/CrownwoodUI/AssetRegistry.luau` içindeki ilgili `assetId` alanlarına bağlayın (veya başlangıçta `AssetRegistry.BindUploadedIds(map)` çağırın).
4. İçe aktarma yapılana kadar Crownwood GUI, katmanlı ahşap/parşömen/altın `UIGradient` + `UIStroke` yedeğiyle hatasız ve boş kutusuz çalışır.
