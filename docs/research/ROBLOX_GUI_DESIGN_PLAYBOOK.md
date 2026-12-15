# Evrensel Roblox AAA GUI Tasarım & Mühendislik Rehberi (Playbook)

- **Amaç:** Yalnızca Idle Kingdoms için değil, **gelecekteki tüm Roblox oyunları** için yeniden kullanılabilir, birincil resmî dokümanlara ve canlı ön sayfa (front-page) görsel kıyaslamalarına dayalı uçtan uca GUI tasarım ve mühendislik rehberi; ek olarak mevcut **Idle Kingdoms Crownwood R21.4b** sisteminin somut iyileştirme teşhisi.
- **Tarih:** 2026-12-15
- **Araştırma Kapsamı:** Salt araştırma ve rehber belgesi (oyun kodu, Studio veya üretim varlıkları değiştirilmedi).
- **Doğrulanmış Kaynaklar:** Resmî Roblox Creator Documentation (`https://create.roblox.com/docs/ui`, `https://create.roblox.com/docs/production/game-design/ui-ux-design`), `https://intelfy.co/ui-library` canlı ön sayfa UI incelemeleri ve Idle Kingdoms R21.4b canlı Studio ekran görüntüleri.

---

# BÖLÜM 1 — EVRENSEL ROBLOX AAA GUI TASARIM & MÜHENDİSLİK REHBERİ (TÜM OYUNLAR İÇİN)

## 1. Ön Sayfa (Front-Page) Roblox GUI'lerini "Geliştirici GUI'sinden" Ayıran 6 Görsel İlke

Canlı ön sayfa oyunları (*Dragon Adventures*, *Blox Fruits*, *Steal An Egg*, *Jailbreak*, *Sol's RNG*, *BedWars*, *Tower Defense Simulator*) incelendiğinde, kaliteli GUI'lerin tesadüf değil **tekrarlanabilir katman disiplininden** doğduğu görülür:

1. **Çok Katmanlı Çerçeve Derinliği (4-Katman Kuralı):**
   - Amatör GUI: Tek `Frame` + `UICorner` + `UIStroke`.
   - AAA GUI: **Dış gölge (drop shadow) → Kalın koyu dış kontur (`2.5–4px`) → İnce iç parlaklık kenarı (`1–2px` `BorderStrokePosition.Inner` veya iç bevel) → Düşük opaklıklı (`%5–12`) dokulu iç zemin** (mikro ızgara, dalga/seigaiha, parşömen veya ahşap damarı).
2. **Asimetrik & Çerçeveden Taşan Silüetler (Breakout Silhouettes):**
   - Her şeyi dikdörtgen kutu içine hapsetmek "web sitesi / form" hissi verir.
   - Ön sayfa oyunları şu taşmalarla canlılık kazanır: çerçeve dışına taşan kurdeleli başlık (*Dragon Adventures*), pencerenin sağ/üst dışına tutunan ayrık kategori sekmeleri (*Steal An Egg*), köşeden taşan bildirim rozetleri (`51`, `2` — *Blox Fruits*), ikon/karakter kafasının veya kılıcının kart kaidesinden `%10–15` yukarı taşması.
3. **Sıkı Zemin / Sinyal Kontrastı (Color Temperature Separation):**
   - Arka plan ve krom (çerçeve, iç zemin, ikincil metin) **düşük doygunlukta** (koyu arduvaz `#1E2028–#2C2E3A` veya sıcak krem parşömen `#FAF0DA`) tutulur.
   - **Yüksek doygunluk** (parlak limon yeşili, altın, camgöbeği, elektrik moru/kızıl) *yalnızca* para birimleri, can/enerji barları, nadirlik parıltıları ve birincil eylem butonları (CTA) için ayrılır.
4. **Ölçek + Aura + Sıcaklık ile Nadirlik Kodlaması:**
   - Nadirlik yalnızca yazıyla ("Efsanevi") veya ince kenar rengiyle anlatılmaz.
   - Nadirlik yükseldikçe: **(a)** soğuktan sıcağa/parlaklığa renk rampası (`Gri → Yeşil → Mavi → Mor → Altın → Camgöbeği/Kızıl`), **(b)** kart arkasında radial ışık halesi (`sunburst`) veya enerjik aura, **(c)** üst taç/arma gibi renk-dışı şekil ayrımı, **(d)** yüksek nadirlikte hafifçe büyüyen silüet veya parıltı taraması (shimmer) birlikte çalışır.
5. **Sayı-Öncelikli, İkon-Taşıyıcılı Taranabilirlik (Zero Prose Walls):**
   - Roblox oyuncusu paragraf okumaz (özellikle genç ve mobil ağırlıklı kitle).
   - Kural: **%80–85 görsel + büyük konturlu sayı, %15–20 kısa etiket**. Bir kart 1 saniyede şu 3 soruyu yanıtlamalıdır: *Bu ne? (büyük ikon)*, *Bana ne kazandırır? (`+45/dk`, `×2.5`, `Lv.3`)*, *Ne kadar / alabilir miyim? (ikon+sayı maliyet pili + yeşil/kilitli buton)*.
6. **Bilinçli Dikkat Hiyerarşisi (5 Kaldıraç — Resmî Roblox UI/UX Kılavuzu):**
   - **Renk** (birincil CTA parlak, ikincil sönük), **Boyut** (*Dragon Adventures* `BEST VALUE!` kartı gibi ana seçeneği belirgin büyütme), **Boşluk** (önemli öğenin çevresinde ekstra nefes payı), **Yakınlık** (ilgili öğeleri kümeleme), **Hareket** (yalnızca yönlendirilmek istenen tek öğede hafif salınım/parıltı).

---

## 2. Modern Roblox UI Motoru & Birincil Kaynak Teknik Rehberi (2024–2026)

Tüm teknik bilgiler resmî `create.roblox.com` dokümantasyonuna dayanır:

### 2.1 Yerel UI Styling (`StyleSheet`, `StyleRule`, `StyleLink`, `StyleDerive`, `StyleQuery`)
- **Kaynak:** `https://create.roblox.com/docs/ui/styling` · `https://create.roblox.com/docs/reference/engine/classes/StyleQuery`
- `StyleSheet` içinde `StyleRule` kuralları, `SetAttribute` ile `$Token` değişkenleri ve `StyleDerive` (`Priority`) ile katmanlı tema/bileşen mirası kurulur; `StyleLink` ile `ScreenGui`'ye bağlanır.
- Desteklenen seçiciler: Sınıf (`TextButton`), `CollectionService` etiketi (`.PrimaryBtn`), ad (`#Modal`), hiyerarşi (`>`, boşluk), `GuiState` sözde-sınıfları (`:Hover`, `:Pressed`) ve sanal değiştiriciler (`::UICorner`, `::UIStroke`).
- `StyleQuery` (CSS media/container query muadili) ile çözünürlük, giriş cihazı veya erişilebilirlik ayarlarına göre kural bazlı stil değişimi yapılır.
- **Ne Zaman Kullanılmalı?** Studio'da kurulan görsel şablonlar ve global tema değişimi (Light/Dark, mevsimsel tema) için `StyleSheet`; saf Luau prosedürel bileşen fabrikaları (React-Lua / Fusion / saf Luau) ve animasyonlu dinamik değerler için **Luau Token Modülü + isteğe bağlı hibrit `StyleSheet`**.

### 2.2 Yerel Flexbox (`UIListLayout` + `UIFlexItem`)
- **Kaynak:** `https://create.roblox.com/docs/ui/list-and-flex-layouts`
- `UIListLayout.Wraps = true` ve `HorizontalFlex` / `VerticalFlex` (`Fill`, `SpaceBetween`, `SpaceAround`, `SpaceEvenly`) ile Roblox artık yerel Flexbox destekler.
- Çocuk öğelere eklenen `UIFlexItem` (`FlexMode = Grow | Shrink | Fill | Custom`, `GrowRatio`, `ShrinkRatio`) ile sabit `UIGridLayout` yerine ekran genişliğine akışkan uyan araç çubukları ve responsive kart şeritleri kurulabilir.

### 2.3 Güncel `UIStroke` Yetenekleri (2025 Sonu Tam Sürüm)
- **Kaynak:** `https://create.roblox.com/docs/ui/ui-appearance-modifiers` · `https://create.roblox.com/docs/reference/engine/classes/UIStroke` · `https://create.roblox.com/docs/reference/engine/enums/StrokeSizingMode`
- **`BorderStrokePosition` (`Outer` / `Center` / `Inner`):** `Inner` kullanmak `ScrollingFrame` veya `ClipsDescendants = true` içinde kenarlığın kesilmesini tamamen önler ve `UICorner` ile kusursuz hizalanır.
- **`BorderOffset` (`UDim`):** Kenarlığı içe/dışa kaydırarak (ör. `UDim.new(0, -4)`) ekstra `Frame` oluşturmadan **çift katmanlı iç çerçeve (inset double border)** üretir!
- **`StrokeSizingMode.ScaledSize`:** Kalınlığı üst `GuiObject`'in kısa kenarına (veya font boyutuna) orantılı ölçekler; manuel çözünürlük dinleyicisi gerektirmez. `UIScale` ile uyumludur.

### 2.4 `UIGradient` Shimmer & Işıklandırma Hileleri
- **Kaynak:** `https://create.roblox.com/docs/ui/ui-appearance-modifiers`
- **Performans Kuralı:** Her karede yeni `ColorSequence`/`NumberSequence` oluşturma; yalnızca `Offset` veya `Rotation` değerini `TweenService` ile anime et.
- **Kart / CTA Parıltı Taraması (Shimmer):** Beyaz bir üst katmana `Rotation = 25–45`, dar opak bantlı `Transparency` (`1 → 0.35 → 1`) `UIGradient` ver ve `Offset`'i `Vector2.new(-1, 0)` → `Vector2.new(1, 0)` arasında kaydır. (Efsanevi/Mitik kartlar ve `BEST VALUE` / `Satın Al` butonlarında çok yüksek algılanan kalite üretir.)

### 2.5 `CanvasGroup` Bellek Sınırları ve Kritik Tuzaklar
- **Kaynak:** `https://create.roblox.com/docs/ui/canvas-groups`
- **Mekanizma:** Alt ağacı dinamik bir raster dokuya düzleştirir (`GroupTransparency` fade, `UICorner` ile temiz çocuk kırpma).
- **4 Kritik Tuzak:**
  1. `CanvasGroup` üstüne doğrudan `UIGradient` koymak tüm çocukların rengini çarparak karartır/bozar.
  2. Düşük grafik ayarında (`QualityLevel ≤ 3`) veya `1024×1024` üstü boyutlarda Roblox dokuyu küçültür → yazılar bulanıklaşır.
  3. Tam ekran veya iç içe `CanvasGroup` kullanmak VRAM bütçesini aşarsa tüm grup **boş/görünmez** render olur.
  4. `CanvasGroup.Size` değerini tweenlemek her karede doku yeniden tahsisi (thrashing) yapar; yerine `UIScale` veya `Position` animasyonu kullan, kapandığında `Visible = false` yap.
- **Kural:** Tam ekran HUD'ı asla `CanvasGroup` içine alma; yalnızca orta/küçük bileşenlerde (geçişli modal fade veya tek kart maskesi) kullan.

### 2.6 Hibrit Mimari: Yerel UI + 9-Slice + Tiled Doku + Boyalı PNG
- **Kaynak:** `https://create.roblox.com/docs/ui/9-slice`
- **Altın Kural:** Ana yapısal çerçeveleri, buton gövdelerini, 3D alt dudakları ve çift iç kenarlıkları **yerel Roblox UI** (`Frame` + `UICorner` + `UIStroke` + `UIGradient`) ile kur; **el boyaması PNG'leri** ikonlar, portreler, köşe süsleri, kurdele uçları, esnemeyen üst armalar (`crest`), radial `sunburst` ve `ScaleType.Tile` yüzey dokuları için kullan. Böylece her çözünürlükte jilet gibi keskin hatlar + el işçiliği sıcaklığı birleşir.

### 2.7 `ViewportFrame` vs. 2D Boyalı PNG İkonlar
- **Kaynak:** `https://create.roblox.com/docs/ui/viewport-frames`
- Statik `ViewportFrame` Roblox tarafından 2D dokuya önbelleklenir (düşük maliyet); ancak dönen kamera/parça her karede tam 3D render tetikler ve **gölge/bloom/post-processing desteklemez**.
- **Kural:** 20+ slotlu envanter/mağaza/koleksiyon ızgaralarında **2D boyalı PNG ikonlar** kullan; `ViewportFrame`'i yalnızca tekil kahraman inceleme paneli veya dinamik oyuncu avatarı/UGC önizlemesine ayır.

### 2.8 `AutomaticSize`, `RichText`, `UIDragDetector` ve Güvenli Alanlar (`ScreenInsets`)
- **Kaynak:** `https://create.roblox.com/docs/ui/position-and-size` · `https://create.roblox.com/docs/ui/rich-text-markup` · `https://create.roblox.com/docs/ui/ui-drag-detectors`
- **`AutomaticSize` 3 Altın Kuralı:**
  1. Aynı `TextLabel` üzerinde `AutomaticSize` + `TextScaled` **asla** birlikte kullanılmaz (döngüsel boyut çatışması).
  2. Otomatik boyutlanan eksende `Scale` kullanma; `Offset = 0` kullan (`Size = UDim2.fromOffset(0, h)`), aksi hâlde başlangıç `Offset` değeri minimum genişlik olarak kalır ve taşma yaratır.
  3. `ScrollingFrame.AutomaticCanvasSize` kullanırken `CanvasSize = UDim2.fromOffset(0, 0)` başlat.
- **`RichText`:** Tek `TextLabel` içinde renkli vurgu (`<font color="#FFD95C"><b>+45/dk</b></font>`) kullanarak gereksiz çoklu `TextLabel` sayısını azalt.
- **`ScreenInsets`:** Normal HUD için `CoreUISafeInsets`, üst şerit uyumu için `TopbarSafeInsets`, tam ekran karartma (modal dimmer) için `None`.

### 2.9 Render Performansı & Görsel Varlık Hijyeni
- **Kaynak:** `https://create.roblox.com/docs/art/modeling/textures`
- Her zaman `Enum.ZIndexBehavior.Sibling` kullan; düz (sığ) hiyerarşi kur.
- `ClipsDescendants = true` draw-call batching'i böler — yalnızca kırpma gereken yerde aç; 100+ öğeli listelerde sanal kaydırma (UI virtualization / pooling) uygula.
- **2× Retina Boyut Kuralı:** 64–128px görünecek ikonları `128×128` veya `256×256` yükle; gereksiz `1024×1024` ikonlarla VRAM şişirme.
- **Alpha Bleed (Kenar Renk Yayma):** Şeffaf PNG'leri yüklemeden önce kenar piksellerine alpha bleed uygula (mipmap sırasında siyah/beyaz hare oluşumunu engeller).
- **Asenkron Yükleme:** `ContentProvider:PreloadAsync` yalnızca kritik HUD/pencere varlıklarına çağrılır; `GetAssetFetchStatus` ile `Loading`/`TimedOut` geçici durumları kalıcı `Failure`'dan ayrılır.

---

## 3. Ekran Arketipleri & Ön Sayfa Düzen Kalıpları

| Ekran Arketipi | Ön Sayfa Standardı | Kritik Altın Kural |
| --- | --- | --- |
| **Ana HUD** | Ekranın **%70+ merkezi tamamen açık** 3D dünya. Üst-sol kompakt profil/seviye, üst-orta yüzer kaynak kapsülleri (taşan ikon + büyük sayı + hız), sağ dikey 3D hızlı ikon şeridi (kırmızı bildirim rozetli), alt-orta Clash tarzı 4–5 sekmeli dock (aktif sekme yukarı yükselir). | Oyun akışında boş yan kutu veya statik metin paneli bırakma; uyarı/görev pilleri yalnızca aktifken görünsün. |
| **İnşa / Mağaza / Yükseltme** | Üstte renk kodlu kategori sekmeleri + sol/orta 2–3 sütunlu büyük sanatlı kart ızgarası + (gelişmiş sürümlerde) sağda sabit **Seçili Öğe Önizleme & Karşılaştırma (Master-Detail)** veya altta canlı kuyruk/bakiye çubuğu. | Maliyet yetmiyorsa fiyat metni kırmızı/uyarı tonunda, buton net kilitli/sönük; tek tıkla "önce → sonra" stat artışı (`+12 → +18/dk`) göster. |
| **Envanter / Koleksiyon Kitabı** | 4–5 sütunlu görsel vitrin ızgarası + üstte filtre sekmeleri + sağda tamamlama/para birimi pilleri. Kartta büyük sanat kaidesi (%50+ kart yüksekliği), nadirlik rengi + üst arma + çağ/seviye rozeti + alt durum pili (`Kuşanıldı` / `Kuşan` / kilit ikonu). | Kilitli öğeler gri metin yerine **kilit rozeti + düşük opaklıklı silüet** ile anında ayrışır. |
| **7 Günlük Ödül / Battle Pass** | 6 standart + 1 belirgin büyük **7. Gün Büyük Ödül** kartı (`BEST VALUE` / taç + sunburst), net 3 durum (`ALINDI` yeşil onay mührü, `BUGÜN` parlak altın çerçeve + nabız/parıltı, `KİLİTLİ` sönük + kilit ikonu) ve altta tek büyük yeşil `Ödülü Al` CTA. | Tek bakışta bugünün ödülü ve 7. gün büyük hedefi gözü çekmeli. |
| **Çark / Gacha / Nadirlik Açılışı** | Nadirlikten nadirliğe büyüyen silüetler veya dönen fiziksel katmanlı çark + sabit üst ibre + açılışta kısa yavaşlama (`Quint.Out`), sunburst patlaması ve nadirlik banner'ı. | Pity sayacı ve nadirlik oranları tek satırlık temiz rozetle görünür olmalı. |
| **Modal / Onay / Tooltip** | Tam ekran yarı saydam karartma (`ScreenInsets.None`, `Modal = true`) üstünde odaklı küçük pencere; yıkıcı işlemler (`Yık`, `Merge`) daima kırmızı/tehlike onay butonu + net geri dönüşsüzlük uyarısı taşır. | Modal açıkken arka plan pencere/sekme tıklamaları kilitlenmelidir. |

---

## 4. Hareket, Mikro-Etkileşim & Oyun Hissi (Juice) Tablosu

Her hareket `animationIntensity` (`Full` | `Reduced` | `Off`) erişilebilirlik ayarına bağlı olmalıdır:

| Etkileşim | Önerilen Eğri (`TweenService`) | Süre | Somut Etki |
| --- | --- | --- | --- |
| **Pencere Açılışı** | `Back.Out` (`Full`) / `Quad.Out` (`Reduced`) | `0.16–0.20s` | `UIScale` `0.92 → 1.00` + arka plan karartması `1.0 → 0.58` fade. |
| **Kart Izgarası Girişi (Stagger)** | `Quad.Out` | `0.14s` (+`0.025s`/kart) | Kartlar tek blok yerine hafif dalga hâlinde belirir (maks. ilk 8–12 görünür kart). |
| **Buton Hover** | `Quad.Out` | `0.08–0.10s` | Üst yüz `-1px` yükselir, hafif parlaklık/kenar vurgusu artar. |
| **Buton Basma (Press)** | `Quad.Out` | `0.05s` | Üst yüz `+3px` alt dudağın içine gömülür (gerçek fiziksel tuş hissi). |
| **Aktif Sekme Geçişi** | `Back.Out` | `0.14s` | Seçili sekme `-8px` yukarı taşar, boyu büyür ve altın renge döner. |
| **Kaynak Artış Pop'u** | `Back.Out` | `0.22s` | Kapsül `UIScale` `1.12 → 1.00` zıplar + opsiyonel yeşil `+25` yüzer metin. |
| **Nadirlik / CTA Shimmer** | `Linear` (döngülü) | `2.4–3.2s` aralık | `UIGradient.Offset` `-1 → +1` diyagonal ışık taraması (yalnızca `Epic+` veya birincil CTA). |
| **Ses Kancası (R22+)** | `< 50ms` gecikme | Anlık | Hover yumuşak ahşap tık, tıklama tok mühür/metal, ödül altın şıngırtısı, hata tok ahşap reddi. |

---

## 5. Yeni Bir Roblox Oyunu İçin Yeniden Kullanılabilir GUI Üretim Hattı

1. **Token-Öncelikli Mimari:** Her oyunda 4 çekirdek modül ile başla: `DesignTokens.luau` (renk, aralık, tipografi, nadirlik, kırılım noktaları) → `Theme.luau` (malzeme & 3D buton paletleri + sayı/süre biçimleyici) → `AssetRegistry.luau` + `UploadedAssetIds.luau` (sıfır uydurma ID, SHA-256 manifest) → `Components.luau` (yeniden kullanılabilir parçalar).
2. **Görsel Varlık & Preflight Kapısı:** Tüm PNG'ler RGBA + alpha bleed + 2× retina boyutta; tek `manifest.json` + otomatik `verify` scripti; yükleme öncesi koyu dama + açık zemin üzerinde iletişim sayfası (contact sheet) görsel QC.
3. **Çoklu Çözünürlük & Yerelleştirme Testi:** `1366×768`, `1920×1080`, `2560×1440` (ve mobil oyunlarda `844×390` + çentik/thumbstick güvenli alanı); Türkçe/Almanca gibi `%20–30` uzun metinler için `AutomaticSize` veya `TextTruncate` koruması.
4. **Canlı Studio Görsel Denetim Kapısı:** Hiçbir GUI değişikliği yalnız derleme/test geçmesiyle "bitti" sayılmaz — gerçek Studio Play ekran görüntüsü alınıp piksel düzeyinde incelenmeden kapatılmaz.

---

## 6. En Sık Yapılan 12 "Geliştirici GUI'si" Hatası (Anti-Patterns)

1. **Tek katman düz kutu:** Dış kontur, iç parlaklık, doku veya alt dudak olmadan çıplak `Frame` bırakmak.
2. **`CanvasGroup` + `UIGradient` tuzağı:** Tüm pencereyi karartıp çamurlaştırmak veya büyük `CanvasGroup` ile VRAM taşması / bulanık yazı üretmek.
3. **9-Slice üzerine gömülü simge/taç:** Kart büyüyünce taç veya süslemenin yatay esneyip bozulması.
4. **9-Slice buton dokusunun metni örtmesi:** `ImageLabel` ile `TextButton.Text` ZIndex çakışması.
5. **Paragraf duvarları:** Kart içinde 2–3 cümle açıklama yazıp oyuncuyu okumaya zorlamak.
6. **`AutomaticSize` + sabit başlangıç genişliği:** `Size = UDim2.fromOffset(86, h)` yüzünden kısa pillerin gereksiz genişleyip butonun üstüne taşması.
7. **Kötü Türkçe büyük harf (`string.upper`):** ASCII `string.upper("Sıra Dışı")` → `SıRA DıŞı` bozulması.
8. **İsim bazlı (`SortOrder.Name`) sıralama kazası:** Sekme veya kaynak barlarının alfabetik karışması (`LayoutOrder` unutulması).
9. **Ölü alt boşluk:** Sabit yüksek pencerede içeriğin üst yarıda kalıp alt yarıyı boş krem/gri kutu bırakması.
10. **Her şeyin aynı doygunlukta olması:** Arka plan, ikincil buton ve ana CTA aynı parlaklıkta olunca gözün odak bulamaması.
11. **Kilitli / pasif durumun belirsizliği:** Tıklanamayan butonun aktif butonla aynı renkte durması veya kilit simgesinin olmaması.
12. **Stüdyo ekran görüntüsü almadan teslimat:** Yalnız kod okuyarak hizalama/taşma olmadığını varsaymak.

---

# BÖLÜM 2 — IDLE KINGDOMS R21.4b MEVCUT SİSTEM DENETİMİ ("MEVCUTU NASIL BİR ÜST LİGE ÇIKARIRIZ?")

Mevcut 5 canlı R21.4b ekran görüntümüz ([hud_main_v3.jpg](file:///c:/Users/faruk/Documents/Kingdom%20%C4%B0dle/docs/ui/screenshots/r21_4b_aaa_slice/hud_main_v3.jpg), [village_v3.jpg](file:///c:/Users/faruk/Documents/Kingdom%20%C4%B0dle/docs/ui/screenshots/r21_4b_aaa_slice/village_v3.jpg), [build_catalog_v3.jpg](file:///c:/Users/faruk/Documents/Kingdom%20%C4%B0dle/docs/ui/screenshots/r21_4b_aaa_slice/build_catalog_v3.jpg), [collection_book_v3.jpg](file:///c:/Users/faruk/Documents/Kingdom%20%C4%B0dle/docs/ui/screenshots/r21_4b_aaa_slice/collection_book_v3.jpg), [daily_rewards_v3.jpg](file:///c:/Users/faruk/Documents/Kingdom%20%C4%B0dle/docs/ui/screenshots/r21_4b_aaa_slice/daily_rewards_v3.jpg)) yukarıdaki ön sayfa referanslarıyla piksel düzeyinde kıyaslandığında:

### Şu An Zaten Güçlü Olanlar (Koru!)
- Sıcak parşömen + kestane ahşap + parlak altın kimliği, dövme altın köşe braketleri ve kurdeleli mavi başlık özgün ve temaya %100 oturmuş durumda.
- Alt 5'li Clash tarzı yükselen dock, taşan kaynak ikonları ve alt inşaat kuyruğu şeridi çok temiz çalışıyor.
- Koleksiyon kartlarındaki 6 nadirlik rengi, esnemeyen Efsanevi taç arması, sunburst halesi ve zümrüt onay mührü net ve okunaklı.

### Mevcut Sistemi "Çok Temiz"den "Tartışmasız Ön Sayfa AAA"ya Taşıyacak 8 Somut İyileştirme

| Öncelik | Fırsat | Mevcut R21.4b'deki Gözlem | Ön Sayfa Referans Çözümü & Hedef Dosya |
| --- | --- | --- | --- |
| **P0** | **1. Çift Katmanlı İç Parlaklık & Derinlik (Inner Bevel Stack)** | Kartlar (`KPI`, `BuildCard`, `RarityCard`) ve kaynak kapsülleri tek dış çizgi + düz dolgu; kenarlarda iç ışık/gölge derinliği zayıf. | Roblox'un güncel `UIStroke.BorderStrokePosition = Inner` + `BorderOffset = UDim.new(0, -2)` ile her karta ve butona `1.5px` açık iç parlaklık kenarı + hafif alt gölge (card drop shadow) ekle (`Components.luau`). |
| **P0** | **2. Buton & CTA Işık Taraması (Diagonal Gloss + Shimmer)** | `İnşa Et`, `Kale Yükselt`, `Gün 4 Ödülünü Al` ve `Kuşan` butonları okunaklı ama statik; *Steal An Egg* / *Blox Fruits* seviyesinde parlak dokunsal enerji eksik. | `UIGradient` diyagonal parlaklık bandı + birincil CTA'larda periyodik `Offset` shimmer taraması (`-1 → +1`, `animationIntensity == "Full"`) ekle (`Components.luau`). |
| **P0** | **3. Kart İçi Sanat Taşması & Büyük Kaide (Breakout Art)** | `CollectionBookScreen` ve `VillageAndBuildScreens` ikonları kare kaidenin içine tam hapsedilmiş; kaide etrafında biraz "kutu içinde kutu" hissi var. | Kaideyi hafif yumuşak radyal gölgeli yuvarlak/kalkan zemin yapıp boyalı ikon/portreyi `%12–15` daha büyük ve kaide üst kenarından hafifçe taşacak şekilde konumlandır (`Components.luau`, `CollectionBookScreen.luau`). |
| **P1** | **4. İnşa Kataloğu Bilgi Zenginliği (Etki Rozeti + Karşılanabilirlik)** | `build_catalog_v3` içinde `Çiftlik` / `Oduncu` kartları temiz ama "ne kadar üretim/kapasite ekler?" sorusunu yalnız kısa düz metinle (`Sürekli gıda üretimi`) anlatıyor; kaynak yetmediğinde kırmızı fiyat vurgusu yok. | Her bina kartına **yeşil/altın etki rozeti** (`+12 Gıda/dk`, `+2 İşçi`, `+400 Depo`) ve canlı bakiye kontrolüyle **yetersiz kaynakta kırmızı fiyat metni** ekle (`VillageAndBuildScreens.luau`). |
| **P1** | **5. Koleksiyon Kitabı Sağ/Alt Önizleme veya Bonus Özeti + Kilitli Kart Vurgusu** | `collection_book_v3` ilk 2 satırı tamamen `Sahip` olduğu için kilitli kartların kontrastı aşağıda kalıyor; ayrıca her kartın krallığa verdiği somut pasif bonus (`+%4 Altın`, `+%5 Saldırı`) kart yüzünde görünmüyor. | Her koleksiyon kartının alt başlığında kuru `"Sahip"` yazısı yerine **somut pasif bonus özeti** (`+%5 Altın`, `+%8 Ordu Gücü`) göster; `RichText` ile sayıyı vurgula (`CollectionBookScreen.luau`). |
| **P1** | **6. Pencere Açılış Arka Plan Vinyeti + Kart Stagger Girişi** | Pencere açıldığında arka plan düz `%72` koyu perde; kartlar anında beliriyor. | `WindowBackdrop` içine `ScreenInsets.None` + hafif `Lighting.BlurEffect` (isteğe bağlı `Size = 8`, pencere kapanınca `0`) ve ilk görünür kartlarda `25ms` kademeli (`stagger`) giriş animasyonu ekle (`CrownwoodApp.luau`, `Components.luau`). |
| **P1** | **7. Üst HUD İnce Ayarı (Hizalama, Gölgeli Bar & Çift Vurgu)** | `hud_main_v3`'te `Aktif İnşaat: 1` pili sol üstte biraz küçük/yalnız kalıyor; kaynak kapsülleri arka planda hafif gölge (drop shadow) taşırsa gökyüzü ve 3D arazi üstünde çok daha tok oturur. | Kaynak kapsüllerine ve Kale armasına yumuşak alt gölge + `Aktif İnşaat` piline mini ilerleme çubuğu (`%65`) ekle (`MainHudView.luau`). |
| **P2** | **8. Kalan 5 Ekran Modülüne R21.4b + R21.5 Standardının Yayılması** | `ArmyAndKingScreens`, `KeepMergeSkillScreens`, `MarketWheelBuffScreens`, `WorldRaidBossDungeonScreens` ve `MetaArenaSettingsScreens` (Arena/Sıralama/Ayarlar) henüz eski R21.1/R21.2 görünümünde. | Yukarıdaki P0–P1 iyileştirmeleri Altın Dilim'de onaylandıktan sonra tek tutarlı standartla kalan 5 ekran modülüne yay (`Screens/*.luau`). |

---

# BÖLÜM 3 — BİRİNCİL KAYNAKLAR & REFERANS İNDEKSİ

- **Roblox Creator Docs — UI Overview:** `https://create.roblox.com/docs/ui`
- **Roblox Creator Docs — UI/UX Design Guide:** `https://create.roblox.com/docs/production/game-design/ui-ux-design` *(canlı tarayıcıyla doğrulandı: Dragon Adventures, Jailbreak, Tower Defense Simulator, Super Striker League örnekleri)*
- **Roblox Creator Docs — UI Styling (`StyleSheet`, `StyleRule`, `StyleQuery`):** `https://create.roblox.com/docs/ui/styling` · `https://create.roblox.com/docs/reference/engine/classes/StyleQuery`
- **Roblox Creator Docs — List & Flex Layouts (`UIFlexItem`):** `https://create.roblox.com/docs/ui/list-and-flex-layouts`
- **Roblox Creator Docs — Appearance Modifiers (`UIStroke`, `UIGradient`, `StrokeSizingMode`):** `https://create.roblox.com/docs/ui/ui-appearance-modifiers` · `https://create.roblox.com/docs/reference/engine/classes/UIStroke` · `https://create.roblox.com/docs/reference/engine/enums/StrokeSizingMode`
- **Roblox Creator Docs — 9-Slice Scaling:** `https://create.roblox.com/docs/ui/9-slice`
- **Roblox Creator Docs — CanvasGroups:** `https://create.roblox.com/docs/ui/canvas-groups`
- **Roblox Creator Docs — ViewportFrames:** `https://create.roblox.com/docs/ui/viewport-frames`
- **Roblox Creator Docs — Position, Size & AutomaticSize:** `https://create.roblox.com/docs/ui/position-and-size`
- **Roblox Creator Docs — Rich Text & UIDragDetector:** `https://create.roblox.com/docs/ui/rich-text-markup` · `https://create.roblox.com/docs/ui/ui-drag-detectors`
- **Roblox Creator Docs — Textures & Resolution:** `https://create.roblox.com/docs/art/modeling/textures`
- **Intelfy Public Roblox UI Library:** `https://intelfy.co/ui-library` *(canlı tarayıcıyla doğrulandı: Blox Fruits HUD & Gacha Shop, Steal An Egg Inventory, Sol's RNG Daily Login)*
- **Önceki Proje Araştırması:** [R21_1_VIRALITY_SKILLS_RESEARCH.md](file:///c:/Users/faruk/Documents/Kingdom%20%C4%B0dle/docs/research/R21_1_VIRALITY_SKILLS_RESEARCH.md)
