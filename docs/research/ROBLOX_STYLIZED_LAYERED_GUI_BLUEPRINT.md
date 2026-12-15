# Evrensel Stilize & Katmanlı Roblox GUI Tasarım Rehberi (Blueprint)

**Amaç:** Yalnızca *Idle Kingdoms* için değil, gelecekte geliştireceğin **herhangi bir Roblox oyunu** (Orta Çağ Strateji, Sci-Fi/Mecha, Dark Anime RPG, Cozy Tycoon, Korsan/Macera vb.) için tekdüze "düz kutu" arayüzler yerine **aşama aşama (layer-by-layer) stilize niş GUI** üretmeni sağlayan öğrenilebilir tasarım ve uygulama rehberidir.

**Görsel Anatomi Şeması:** [`layered_gui_anatomy_diagram.jpg`](./roblox_style_candidates/layered_gui_anatomy_diagram.jpg)  
**Idle Kingdoms Style C → C v2 Karşılaştırması:** [`style_c_v2_layered_comparison.jpg`](./roblox_style_candidates/style_c_v2_layered_comparison.jpg)  
**Otomatik Antigravity Skilli (Tüm Gelecek Projelerde Aktif):** `C:\Users\faruk\.agents\skills\roblox-stylized-gui-architect\SKILL.md`

---

## Bölüm 1 — Stilize Niş GUI Tasarım Süreci (5 Adım)

Yeni bir Roblox oyununa GUI tasarlarken doğrudan `Frame` kodlamaya başlama. Şu 5 adımı sırayla uygula:

1. **Adım 1 — Tür & Niş Kimlik Çıkarımı (15 dk):**
   - Oyunun 3D dünyasına bak: Parlak mı, karanlık mı? Bloklu mu, fantastik mi?
   - **Silüet dili** seç: Keskin pahlı/zırhlı mı (Strateji/Sci-Fi), yuvarlak şişkin mi (Simulator/Tycoon), gotik sivri kemerli mi (Dark RPG)?
   - **Malzeme çifti** seç: 1 koyu taşıyıcı malzeme (Obsidyen / Çelik-Lacivert / Koyu Arduvaz) + 1 vurgulu çerçeve malzemesi (Dövme Altın / Neon Cyan / Antik Bronz).
2. **Adım 2 — Kontrast Bütçesi Kilidi:**
   - **%80 Koyu & Sakin Krom:** Ana panel gövdesi, iç kuyu, ikincil metinler düşük doygunluklu koyu tonlarda (`#090E1B`–`#1C2A40`) tutulur.
   - **%20 Yüksek Doygunluklu Sinyal:** Canlı renkler *yalnızca* kaynak ikonları, nadirlik çerçeveleri, parıltılar ve ana aksiyon butonları (CTA) için ayrılır.
   - **Tipografi Kuralı:** Başlık, sayı ve butonlarda her zaman **saf beyaz (`#FFFFFF`) + koyu `UIStroke` (`2–3.5 px`)**.
3. **Adım 3 — 6-Katman (Layer-by-Layer) Mimarisi Kurulumu:**
   - Tek bir `Frame` içine her şeyi yığmak yerine her pencereyi ve kartı aşağıdaki **Layer 0 → Layer 5** düzeniyle kur.
4. **Adım 4 — Mockup-Önce Görsel Kapısı:**
   - Tek satır Luau yazmadan önce oyunun 3D sahnesi üzerinde **2–3 görsel mockup** üret, yan yana karşılaştır, başlık/çerçeve/kart oranlarını gözle onayla.
5. **Adım 5 — Hibrit Roblox Kodlama & Canlı Studio Doğrulaması:**
   - Yapısal katmanları saf Luau (`Frame + UIGradient + UIStroke + UICorner`) ile keskin çiz; el boyaması PNG'leri yalnızca ikon, köşe süsü, tepe arması (`crest`), radyal ışık ve mikro doku için kullan.
   - 1080p ve 720p çözünürlükte canlı Studio ekran görüntüsü alıp Türkçe karakter (`ÇĞİÖŞÜçğıöşü`), taşma ve kontrastı doğrula.

---

## Bölüm 2 — 6-Katmanlı (Layer-by-Layer) Anatomi & Roblox Studio Karşılıkları

Görsel diyagram: [`layered_gui_anatomy_diagram.jpg`](./roblox_style_candidates/layered_gui_anatomy_diagram.jpg)

| Katman | Görsel Rolü | Neden Gerekli? | Roblox Studio / Luau Karşılığı |
|---|---|---|---|
| **Layer 0 — World Blur & Vignette** | Arka plandaki 3D dünyayı yumuşatıp hafifçe karartır | Gözü doğrudan açık pencereye odaklar; 3D arka plan karmaşasını keser | `Lighting.BlurEffect` (`Size = 8–12`) + tam ekran `ScreenInsets.None` karartma `Frame` (`#070B14`, `BackgroundTransparency = 0.45`) |
| **Layer 1 — Outer Silhouette Chassis** | Pencerenin dış gövdesi ve silüet karakteri | Düz dikdörtgen yerine zırhlı/oymalı güçlü bir dış çerçeve hissi verir | Ana `Frame` (`#0C1322` → `#162238` dikey `UIGradient`) + `UICorner` + kalın dış `UIStroke` (`#05080F`, `3 px`, `Outer`) + 4 köşede esnemeyen köşe süsü `ImageLabel` + `%6–10` opaklıkta `ScaleType.Tile` geometrik/armalı doku |
| **Layer 2 — Nested Beveled Frame Rim** | Dış gövde ile iç kuyu arasındaki basamaklı ikinci çerçeve | **"Layer-layer" derinliğin ana kaynağıdır**; tek katmanlı düz kutu hissini yok eder | `10–14 px` içten yerleşen ikinci `Frame` + `UIStroke` (`BorderStrokePosition.Inner`, `BorderOffset = UDim.new(0, -3)`, `#2A446E` veya `#D8A84E`, `1.5–2 px`) + üst kenarda `1 px` parlak specular highlight çizgisi (`#FFFFFF`, `Transparency = 0.72`) |
| **Layer 3 — Recessed Content Tray** | Kartların/içeriğin oturduğu daha koyu iç kuyu | Kartların öne fırlamasını (pop) sağlar; gözü yormayan temiz okuma alanı sunar | Daha koyu iç `Frame` (`#090E1B`) + üstte iç gölge (`UIGradient`: üstten `#000000` `0.55` → `1.0` transparan şerit) + `ScrollingFrame` (`AutomaticCanvasSize = Y`, `ClipsDescendants = true`) |
| **Layer 4 — Layered Cards & 3D CTA** | Kendi içinde katmanlı nadirlik kartları ve hacimli butonlar | Her öğe "değerli koleksiyon parçası" gibi hissedilir | **Kart katmanları:** Dış gölge → Nadirlik renginde `UIStroke` + hafif glow → Koyu portre sahnesi + ikon arkasında radyal parıltı `ImageLabel` → Boyalı ikon (hafifçe yukarı taşabilir) → Koyu metalik isim şeridi + ikonlu stat satırı → **3D Buton:** Alt koyu dudak (`+3–4 px` yükseklik) + üst parlak `UIGradient` gövde + üstte `1 px` gloss şeridi |
| **Layer 5 — Floating Header Crest & Micro-Polish** | Pencere üst kenarından dışarı taşan başlıklı arma + köşe `X` rozeti | Pencerenin "web modalı" değil **özel oyun arayüzü** olduğunu ilk 0.5 saniyede hissettirir | `ZIndexBehavior.Sibling` üstünde `AnchorPoint = (0.5, 0.5)`, `Position = UDim2.fromScale(0.5, 0)` ile üst kenarı kesen çok parçalı başlık: arka koyu kanat plakası + orta renkli `UIGradient` kalkan şeridi + üstten taşan taç/arma PNG + `KOLEKSİYON` beyaz konturlu metin + sağ üst köşeden taşan kırmızı kristal `X` butonu + Efsanevi/Mitik kartlarda diagonal `UIGradient` shimmer |

---

## Bölüm 3 — Kod (Native Luau) vs. Boyalı PNG Karar Matrisi

En sık yapılan hata: tüm pencereyi tek bir 9-Slice PNG yapıp bulanıklaştırmak **veya** her şeyi çıplak `Frame` ile yapıp ruhsuzlaştırmak. Doğru hibrit ayrım:

| Öğe | Yöntem | Neden? |
|---|---|---|
| Pencere gövdesi, iç kuyu, basamaklı çift çerçeve, 3D buton gövdesi | **Saf Luau (`Frame + UIGradient + UIStroke + UICorner`)** | 720p, 1080p ve 4K'da jilet gibi keskin; 0 VRAM maliyeti; anında tema rengi değiştirilebilir |
| Köşe braketleri / perçinler / tepe arması (`crest`) / kanat uçları | **Küçük sabit boyutlu PNG (`64×64`–`256×256`, `ScaleType.Fit`)** | Esnemediği için asla bulanıklaşmaz; sade çerçeveye anında "el işçiliği" niş kimliği katar |
| Arka plan geometrik/heraldik desen | **Tekrarlı küçük PNG (`ScaleType.Tile`, `ImageTransparency = 0.90–0.94`)** | Geniş yüzeylerdeki boşluk hissini kırar, belleği şişirmez |
| Kaynak, birim, bina, iksir, eşya ikonları | **Boyalı 2D PNG (`128×128` veya `256×256`, alpha-bleed uygulanmış)** | 20+ slotlu ızgaralarda `ViewportFrame`'den çok daha hızlı ve yüksek sanat kalitesinde |
| Nadirlik arka ışığı (`radial glow` / `sunburst`) | **Tek beyaz radyal PNG + `ImageColor3` boyama** | Tek 1 asset ile tüm 6 nadirlik rengini (Gri/Yeşil/Mavi/Mor/Altın/Cyan) üretirsin |

---

## Bölüm 4 — Aynı 6-Katman İskeletini Başka Oyun Türlerine Uyarlama

Gelecekte farklı bir türde Roblox oyunu yaptığında **aynı 6-katman mimarisini** koru; yalnızca şu 4 token grubunu değiştir:

| Oyun Türü | Layer 1–3 Zemin | Layer 2 Çerçeve & Köşe | Layer 5 Başlık Silüeti | Baskın Font |
|---|---|---|---|---|
| **Orta Çağ Strateji** *(Idle Kingdoms)* | Çelik-lacivert / Obsidyen (`#0C1322` / `#090E1B`) | Pahlı/zırhlı köşe (`6–10 px`) + dövme altın (`#E5B44B`) | Kanatlı kraliyet kalkanı + taç arması | `Montserrat` / `BuilderSans` |
| **Sci-Fi / Mecha** | Karbon-füme (`#0B1018` / `#070A10`) | Keskin `2–4 px` köşe + elektrik cyan (`#00E5FF`) ızgara çizgisi | Asimetrik hologram HUD şeridi + tarama çizgisi | `RobotoCondensed` / `ChakraPetch` |
| **Dark Anime RPG** | Saf obsidyen (`#08090C` / `#050608`) | `1 px` gümüş iç çizgi + parlak element kenarı (mor/kızıl) | Alev/kılıç uçlu koyu kurdele + keskin elmas `X` | `Montserrat` / `FredokaOne` |
| **Cozy / Pet Simulator** | Koyu gece-mor veya sıcak espresso (`#181B2C` / `#3B1105`) | Yuvarlak `14–18 px` köşe + kalın `3.5 px` siyah kontur | Eğimli parlak sarı-cyan kurdele + yıldız parıltıları | `FredokaOne` / `BuilderSans` |
| **Korsan / Macera** | Derin okyanus-lacivert (`#0A1C2E` / `#071320`) | Halat/pirinç köşe süsleri + sıcak pirinç (`#D99B38`) | Pusula armalı denizci sancağı + mühür `X` | `Montserrat` / `SourceSansBold` |

---

## Bölüm 5 — Idle Kingdoms: Style C → Style C v2 Revizyon Özeti

Kullanıcı geri bildirimlerinin Style C üzerine uygulanmış haritası ([`style_c_v2_layered_comparison.jpg`](./roblox_style_candidates/style_c_v2_layered_comparison.jpg)):

1. **Üst Kaynak & Profil Çubuğu (KORUNDU):** Style C'nin beğenilen yüzen koyu pill'leri, parlak konturlu ikonları, yeşil `+` butonları ve `Seviye / XP` çubuğu korundu.
2. **Sağ Hızlı Menü & Alt Navigasyon (ÇERÇEVE YENİLENDİ):** İkon dili ve yerleşim korundu; düz gri-lacivert kutular yerine basamaklı çift konturlu zırhlı/altın çerçevelere ve yükselen aktif sekmeye geçildi.
3. **Orta Pencere & `KOLEKSİYON` Başlığı (TAMAMEN YENİDEN TASARLANDI):**
   - **Style C-1 — Forged Heraldic Layers** ([`style_c1_forged_heraldic.jpg`](./roblox_style_candidates/style_c1_forged_heraldic.jpg)): Keskin zırhlı çelik-lacivert dış gövde + basamaklı ikinci çerçeve + derin iç kuyu + üstten taşan kanatlı safir-altın `KOLEKSİYON` arması.
   - **Style C-2 — Royal Citadel Carved Layers** ([`style_c2_royal_citadel.jpg`](./roblox_style_candidates/style_c2_royal_citadel.jpg)): Daha derin obsidyen-indigo ve antik altın oymalı katmanlı kale silüeti + çift basamaklı iç çerçeve + kristal taçlı çok katmanlı `KOLEKSİYON` başlık plakası.

---

## Bölüm 6 — Onaylı Final Golden Master Kararları (R21.6 Uygulama Sözleşmesi)

Kullanıcının `style_c_v2_layered_comparison.jpg` üzerinde işaretlediği 5 bölgeye göre kilitlenen son görsel tasarım:
- **Final Golden Master Ekranı:** [`style_c_golden_master_final.jpg`](./roblox_style_candidates/style_c_golden_master_final.jpg)
- **5 Nadirlik Katmanı Makro Kart Gösterimi:** [`style_c_upgraded_cards_closeup.jpg`](./roblox_style_candidates/style_c_upgraded_cards_closeup.jpg)
- **Kart Önce / Sonra Karşılaştırması:** [`style_c_cards_before_after.jpg`](./roblox_style_candidates/style_c_cards_before_after.jpg)

| Bileşen | Kilitlenen Kaynak | Kesin Tasarım Kuralı (`R21.6` Luau Uygulaması) |
|---|---|---|
| **Üst Kaynak Çubuğu** | Style C v1 (İşaret 0) | Koyu kutusuz (borderless), gökyüzü üzerinde doğrudan yüzen kalın konturlu ikonlar + saf beyaz kalın siyah konturlu sayılar + küçük parlak `+` butonları |
| **Oyuncu Profil / XP Pili** | Style C-2 (İşaret 1) | Çift pahlı koyu çelik avatar karesine bitişik yuvarlatılmış `Seviye` + parlak camgöbeği gradyan XP çubuğu |
| **Sağ Hızlı Menü Rayı** | Style C-2 (İşaret 3) | Pahlı sekizgen çift konturlu koyu lacivert & antik altın çerçeveler (`Mağaza`, `Hediyeler` + kırmızı bildirim rozeti, `Klan`, `Ayarlar`) |
| **Alt Navigasyon Barı** | Style C v1 (İşaret 2) | Eğimli yamuk (trapezoid) altın şeritli koyu lacivert köprü bar; aktif sekmede alttan parlak camgöbeği ışığı ve altın üst kenardan yukarı taşan aktif ikon |
| **Orta Pencere & Başlık** | Style C-2 (İşaret 4) | Oymalı filigran koyu lacivert dış çerçeve + çentikli antik altın köşe kalkanları + basamaklı koyu iç kuyu (`#0A0D1A`) + üstten taşan kanatlı kristal taçlı `KOLEKSİYON` arması + kesme yakut `X` |
| **Koleksiyon Kartları** | Yükseltilmiş 5-Kademe | Nadirlik arttıkça hem çerçeve silüeti hem ışık yoğunluğu yükselir: *Sıradan* (perçinli demir) → *Nadir* (safir kristal) → *Destansı* (gotik ametist + rün parıltısı) → *Efsanevi* (ergimiş altın taç + güneş ışınları/kıvılcım) → *Mitik* (prizmatik astral-cyan/yakut kanatlı çerçeve + holografik sheen); içte kemerli karanlık sahne, köşe `Lv.` kalkanı, gömülü stat çipleri (`⚔ / 🛡`) ve 3D parlak butonlar |

---

## Bölüm 7 — 4 Referanstan Çıkan Modüler Parça Kiti & Soketli Kart Standardı

Kullanıcı tarafından paylaşılan 4 üst düzey oyun UI referansı sentezlenerek hem *Idle Kingdoms R21.6* hem de gelecekteki tüm Roblox oyunları için evrensel standart haline getirildi:

1. **Modüler Parça Kiti Disiplini (Ref 1 — `03 RESOURCE`):** Tek parça statik resim yerine ince altın filigran ayırıcılar (`divider_ornate_gold`), `%8–12` opaklıklı mikro desenli zeminler, pencere arkasında silik arma watermark'ı (`Transparency = 0.95`) ve pahlı geometrik butonlar kullanılır.
2. **Dışa Taşan Fiziksel Ayraç / Kurdele Sekmeler (Ref 2 — Açık Kitap UI):** Kategori sekmeleri (ör. *Koleksiyon*: Tümü, Irklar, Krallar, İşçiler, Askerler, Binalar, Ekipman; *İnşa*: Üretim, Askeri, Savunma, Özel) pencere içine gömülü sıkıcı butonlar yerine pencerenin sağ dış kenarından fiziksel olarak taşan renkli ayraçlar şeklinde yerleştirilir; aktif sekme `+12 px` dışarı uzanır.
3. **Asimetrik Soketli Kart Çerçevesi (Ref 3 — *Echo of Ayllu*):** Sol üstte renk kodlu nadirlik köşe etiketi + yüksek nadirliklerde altından sarkan küçük sancak (`mini-pennant`), sağ üstte çağ/sınıf madalyon yuvası, içte koyu derinlikli portre sahnesi ve radyal element parıltısı.
4. **Geometrik Keskinlik & Alt Kademe Soketleri (Ref 4 — Taktik Kart Kiti):** Kart içinde ince `1 px` parlak iç filigran çizgisi, okunaklı koyu isim şeridi, parlak `RichText` etki/stat satırı ve alt kenarda 3 yuvarlak kademe/çağ soketi (pip); aynı DNA küçük kare envanter/yetenek slotlarına da birebir ölçeklenir.

---

## Bölüm 8 — R21.7 Programatik Katmanlı Yüzey Motoru (`LayeredSurface.luau`) & Dikişsiz Prosedürel Dokular

Düz renkli ("flat solid") panel, sekme, kart ve alt/sağ menü hissini tamamen ortadan kaldırmak için her bileşen artık adreslenebilir, değiştirilebilir ve silinebilir **7 katmanlı** bir yüzey yöneticisi (`LayeredSurface.Attach`) üzerinde çalışır:

| Katman | Rolü | Runtime Kontrol API'si |
|---|---|---|
| `L0_Shadow` | Dış gölge / nadirlik halesi | `GetLayer("L0_Shadow")` |
| `L1_Base` | Ana gradyan dolgu + dış kontur | Kök `Frame` |
| `L2_Texture` | **Dikişsiz `ScaleType.Tile` beyaz+alfa mikro doku** (`tex_dot_grid`, `tex_diamond_mesh`, `tex_diagonal_stripe`, `tex_hex_armor`, `tex_blueprint_grid`) | `surface:SetTexture(key, { colorHex, transparency, tileSize, animateScroll })` / `RemoveLayer("L2_Texture")` |
| `L3_GlowEffect` | **Efekt katmanı** (`RadialGlow` spot ışığı veya animasyonlu `DiagonalSheen` parıltı taraması) | `surface:SetEffect("RadialGlow" \| "DiagonalSheen" \| "None", opts)` |
| `L4_BevelFrame` | İç `1 px` specular parlak çizgi + pahlı iç kenar | `Attach(..., { topGloss = true })` |
| `L5_UnderlayIcon` | **Yazı/içeriğin altında** kalan silik arka plan ikonu / arma watermark'ı | `surface:SetUnderlayIcon(assetId, { colorHex, transparency, size, position, rotation })` |
| `L6_Content` | Ön plan metin, ikon, rozet ve butonlar | Üstte, dokudan ve efektten izole |

**Gelecek oyunlar için prosedürel doku üreticisi:** `tools/generate_ui_textures.py` 2× supersampling ile saf beyaz+alfa dikişsiz PNG'ler üretir; Roblox `ImageColor3` ile her oyunun paletine anında boyanır.
