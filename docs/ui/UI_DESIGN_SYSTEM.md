# Idle Kingdoms V0.5 — Crownwood UI Tasarım Sistemi (`DesignTokens` & `Theme`)

Bu belge, `v05_test_src/Client/CrownwoodUI/DesignTokens.luau` ve `Theme.luau` modüllerinde uygulanan kesin tasarım standartlarını tanımlar.

---

## 1. Renk Sistemi

### Ana & Malzeme Renkleri
| Token | Hex | Kullanım |
| --- | --- | --- |
| `WalnutDark` | `#30231D` | Ana pencere ve HUD zeminleri |
| `WalnutMid` | `#463228` | İkincil panel ve kart gövdeleri |
| `WalnutLight` | `#654632` | Ahşap kenar, sekme ve buton yüzeyi |
| `Parchment` | `#E7D7B6` | Ayrıntı panelleri, koleksiyon kitabı, harita iç zemini |
| `ParchmentDark` | `#CFC09C` | Parşömen gölge / ayraç yüzeyi |
| `AgedGold` | `#C5A05F` | Ana çerçeveler, başlık vurguları, birincil butonlar |
| `AgedGoldBright` | `#E2C27D` | Hover / seçili altın vurgusu |
| `ForgedIron` | `#343B41` | Kilitli/pasif yüzeyler, metal kenarlıklar |
| `ForgedIronLight` | `#525C66` | Metal iç çizgi |
| `RoyalBlue` | `#34566A` | Kraliyet sancakları, bilgi panelleri, Kraliyet Çarkı |
| `ForestGreen` | `#526B43` | Onay butonları, tamamlandı ve üretim artışı |

### Anlamsal (Semantic) Renkler & Kontrast
| Token | Hex | Kullanım |
| --- | --- | --- |
| `TextLight` | `#F5EBD8` | Koyu ceviz / demir üstü ana metin (yüksek kontrast) |
| `TextMuted` | `#C7B8A0` | Koyu zemin üstü yardımcı metin |
| `TextDark` | `#2B1F19` | Parşömen zemin üstü ana metin |
| `Success` | `#5E9A54` | Onay, yeterli kaynak, zafer |
| `Warning` | `#C98B36` | Depo doluyor, raid geri sayımı, gıda cezası |
| `Danger` | `#A34A3F` | Yıkma, hata, yetersiz kaynak, mağlubiyet |
| `Info` | `#4F84A8` | Sistem bildirimi, aktif görüş |

---

## 2. Tipografi & Türkçe Karakter Desteği
Tüm fontlar Roblox'ta yerel olarak erişilebilir ve Türkçe (`ç, ğ, ı, İ, ö, ş, ü`) karakter setini eksiksiz destekler:
- **Başlık Fontu:** `Enum.Font.Merriweather` (tematik serif, okunaklı orta çağ havası).
- **Gövde / Sayı Fontu:** `Enum.Font.SourceSansSemibold` ve `Enum.Font.SourceSansBold` (net rakam hizalaması ve küçük boyutta yüksek okunabilirlik).
- **Ölçek:** Başlık `22px`, Alt Başlık `17px`, Kart Başlığı `15px`, Gövde `14px`, Yardımcı/Etiket `12px`, Rozet `11px` (`UITextSizeConstraint` ile taşma korumalı).

---

## 3. Boşluk, Çerçeve, Işık ve 9-Slice Standartları
- **Boşluk Izgarası (4px tabanlı):** `XS=4`, `SM=8`, `MD=12`, `LG=16`, `XL=24`.
- **Çerçeve Kalınlıkları:** İnce `1.5px`, Standart `2px`, Vurgulu/Modal `3px`.
- **Köşe Biçimleri:** Dış paneller `8px`, kartlar `6px`, butonlar `6px`, rozetler `4px` (9-Slice PNG yüklendiğinde çerçeve dokusu önceliklidir).
- **Işık & Gölge Yönü:** Sabit üst-sol sıcak ışık, alt-sağ yumuşak gölge (`#160F0C`, saydamlık `0.45`).
- **İkon Perspektifi:** Hafif 3/4 üstten izometrik oyun ikonu açısı, `24–48px` boyutta okunabilir silüet.
- **9-Slice:** Tüm ortak panel ve buton görselleri `ScaleType = Enum.ScaleType.Slice`, güvenli `SliceCenter = Rect.new(28, 28, W-28, H-28)` ve `SliceScale = 1` kullanır.

---

## 4. Mikro Animasyon Süreleri (`TweenService`)
- Buton Hover: `0.10 sn` (`Quad`, `Out`)
- Buton Basma: `0.06 sn` (`Quad`, `Out`)
- Pencere Açma / Kapanma: `0.18 sn` (`Cubic`, `Out`, `CanvasGroup.GroupTransparency`)
- Sekme Geçişi: `0.14 sn` (`Quad`, `Out`)
- İlerleme Çubuğu: `0.22 sn` (`Sine`, `Out`)
- Çark Dönüşü: `2.40 sn` (`Quint`, `Out`, sunucu sonucuna deterministik iniş)

---

## 5. Masaüstü Çözünürlük Ölçekleme (`1366×768` – `2560×1440`)
Ana referans çözünürlük **1920×1080** (`scale = 1.00`):
- `1366×768` → `UIScale = 0.78`
- `1600×900` → `UIScale = 0.88`
- `1920×1080` → `UIScale = 1.00`
- `1920×1200` (16:10) → `UIScale = 1.00`
- `2560×1440` → `UIScale = 1.18`
- Roblox üst çubuğu (`TopbarInset`) için `IgnoreGuiInset = false` veya üstten güvenli `44px` boşluk bırakılır.

---

## 6. `ScreenGui` Katman Hiyerarşisi (`DisplayOrder`)
| Katman | `DisplayOrder` | Sorumluluk |
| --- | --- | --- |
| `WorldHud` | `10` | Dünya içi seçim ve yerleştirme önizleme ipuçları |
| `PersistentHud` | `20` | Üst kaynak çubuğu, sol kuyruk rayı, sağ olay/mini harita rayı |
| `Navigation` | `30` | Alt 5 ana sekme çubuğu (Köy, İnşa, Ordu, Gelişim, Koleksiyon) |
| `ContextualPanels` | `40` | Seçili bina / işçi / asker / düğüm bağlamsal paneli |
| `MainWindows` | `50` | Ana menüler (Köy, İnşa, Ordu, Kral, Skill Tree, Koleksiyon, Pazar, Harita, Dungeon, Arena vb.) |
| `Tooltips` | `60` | Fare üstü bilgi kartları (`Active = false`) |
| `Notifications` | `70` | Sağ-üst geçici bildirim (toast) kuyruğu |
| `ModalDimmer` | `80` | Arka plan tıklama engelleyici karartma (`Active = true`, `Modal = true`) |
| `ModalWindows` | `90` | Merge çift onayı, yıkım onayı, raid/arena sonuç pencereleri |
| `CriticalAlerts` | `100` | Bağlantı kopması / kritik sunucu uyarısı |
