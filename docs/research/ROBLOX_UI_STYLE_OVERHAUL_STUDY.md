# Idle Kingdoms V0.5 — Front-Page Roblox GUI Görsel Stil Yenileme Çalışması

**Tarih:** 2026-12-15  
**Dal:** `development/v0.5` (baz commit `28c45cf`)  
**Kapsam:** Yalnızca görsel stil araştırması, nicel benchmark analizi ve 3 uygulanabilir görsel yön önerisi (bu aşamada Luau kodu, Studio sahnesi veya `assets/ui/` varlıkları değiştirilmemiştir).  
**Kaynaklar:**
- `virality-skills` (`https://github.com/Intelfy-Co/virality-skills`) — çevrimdışı `public-packs.zip` arşivi (**99 üst düzey Roblox oyunu, 920 UI paketi**)
- `intelfy.co/ui-library` (`https://intelfy.co/ui-library`)
- Mevcut oyun tokenları: [`DesignTokens.luau`](../../v05_test_src/Client/CrownwoodUI/DesignTokens.luau) (R21.5-AAA)

---

## 1. Mevcut R21.5 GUI Neden "Modern Roblox" Gibi Hissettirmiyor? (Kök Neden Teşhisi)

Mevcut [`DesignTokens.luau`](../../v05_test_src/Client/CrownwoodUI/DesignTokens.luau) tasarım sistemi şu değerlere dayanıyor:
- **İç yüzeyler:** Açık bej/parşömen (`#FAF0DA`, `#FFFBF0`, `#E6D2AB`, kenarlık `#C4A16A`)
- **Dış çerçeve:** Düşük doygunluklu kahverengi ahşap (`#3B2212`, `#5E381F`, `#8A5632`)
- **Metin:** Koyu kahverengi (`#2B190E`, `#6E5239`)
- **Nadirlik kart dolguları:** Soluk pastel beyazımsı tonlar (`#F4F6F8`, `#EFFAF0`, `#EDF5FF`, `#F7EEFF`, `#FFF8E1`, `#E8FDFB`)

**99 üst düzey Roblox oyunu (920 paket)** ile karşılaştırıldığında bu paletin yarattığı 4 temel görsel sorun:

1. **Parşömen Zemin Renkli İkonları ve Nadirlikleri Boğuyor:** 96 boyalı orta çağ ikonu (altın, yakut, kılıç, kale, zırh, iksir) açık bej zemin üzerinde kontrast kaybediyor; Legendary/Mythic parıltısı algılanmıyor. Modern Roblox oyunlarında koyu obsidyen/gece laciverti iç zeminler, boyalı ikonların ve nadirlik ışıklarının **10× daha canlı parlamasını** sağlıyor.
2. **Düşük Doygunluklu Kahverengi "2012 Tarayıcı/Flash Formu" Hissi Veriyor:** Front-page Roblox oyunları ya parlak canlı aksanlarla çevrili **koyu gece/obsidyen** (`#090515`, `#09090e`, `#1a1921`, `#1b242e`, `#18161f`) ya da **kalın koyu dış hatlı + saf beyaz metinli** yüksek enerjili yüzeyler kullanıyor. Soluk bej + koyu kahve yazı ikilisi Roblox'un parlak 3D dünyasıyla görsel çatışma yaratıyor.
3. **Kalın Konturlu Saf Beyaz Tipografi Eksik:** Üst düzey Roblox oyunlarında ana başlıklar, sayılar ve buton etiketleri neredeyse evrensel olarak **saf beyaz (`#FFFFFF`) + kalın koyu `UIStroke` (2.5–4 px)** ile yazılır. Bu sayede her arka planda anında okunur ve "oyun GUI'si" hissi verir.
4. **Hacimli 3D Buton ve Doygun Renk Geçişi (Gradient) Eksikliği:** Tekdüze mat tonlar yerine üstte parlak yansıma (gloss/highlight), altta kalın 3D dudak (`bottom lip`), belirgin renk geçişi (`UIGradient`) ve canlı aksan renkleri (`#ffef62`, `#ffb618`, `#3ac0fb`, `#00e7ff`, `#df6dff`) front-page kalitesinin temel imzasıdır.

---

## 2. `virality-skills` Nicel Roblox UI DNA'sı (920 Paket / 99 Oyun)

`public-packs.zip` arşivi üzerinde çalıştırılan otomatik analiz (`virality_style_dna.json`) bulguları:

### 2.1 En Çok Kullanılan Fontlar (920 Paket Genelinde)
| Sıra | Font Ailesi | Paket Sayısı | Roblox Karşılığı | Örnek Oyunlar |
|---:|---|---:|---|---|
| 1 | **Fredoka** | **325 / 920** (%35.3) | `Enum.Font.FredokaOne` *(Not: Türkçe `Ğ/Ş/İ` glif testi gerekir; yedek: `BuilderSans` / `GothamBlack`)* | *Pet Simulator 99!* (10/10), *Anime Adventures* (10/10), *Anime Champions X* (10/10), *Toilet Tower Defense* (10/10), *Grow a Garden* (9/9) |
| 2 | **Montserrat** | **222 / 920** (%24.1) | `Font.fromEnum(Enum.Font.Montserrat)` (Tam Türkçe desteği) | *Anime Crusaders X* (8/10), *Adopt Me!* (3/10), *Steal An Egg* (7/19) |
| 3 | **Source Sans 3** | **38 / 920** | `Enum.Font.SourceSansBold` | *Fisch* (5/9), *BedWars* (4/10) |
| 4 | **Roboto Condensed / Roboto** | **65 / 920** | `Enum.Font.RobotoCondensed` | *Blox Fruits* (6/10) |
| 5 | **Fira Sans** | **14 / 920** | `BuilderSans` | *Blade Ball* (7/10), *Creatures of Sonaria* (7/9) |

### 2.2 Benchmark Oyunların Yüzey, Çizgi ve Köşe DNA'sı
| Benchmark Oyun | Dominant Font | Baskın Koyu Zemin / Ink | Baskın Stroke Kalınlığı | Baskın Köşe Yarıçapı (`UICorner`) |
|---|---|---|---|---|
| **Pet Simulator 99!** | `Fredoka` (10/10) | `#1a1921` | `3.0–4.0 px` | `12–16 px` |
| **Anime Adventures** | `Fredoka` (10/10) | Koyu gece / slate | `2.0–4.0 px` | `7–16 px` |
| **Anime Champions X** | `Fredoka` (10/10) | `#090515` | `2.0–3.0 px` | `6–17 px` |
| **Anime Crusaders X** | `Montserrat` (8/10) | `#09090e` | `1.0–3.0 px` | `9–15 px` |
| **Toilet Tower Defense** | `Fredoka` (10/10) | `#18161f` | `2.0–3.0 px` | `12–22 px` |
| **Blade Ball** | `Fira Sans` (7/10) | Koyu cam + `#3ac0fb` aksan | `2.0–3.0 px` | `4–14 px` |
| **BedWars** | `Source Sans 3` (4/10) | Koyu strateji slate | `2.0–4.0 px` | `4–9 px` |
| **Creatures of Sonaria** | `Fira Sans` (7/9) | `#1b242e` | `1.0–3.0 px` | `6–20 px` |
| **Fisch** | `Source Sans 3` (5/9) | `#181a1e` | `1.0–3.0 px` | `2–19 px` |

### 2.3 En Sık Kullanılan Canlı Aksan ve Koyu Zemin Hex'leri (920 Paket)
- **Koyu Zemin / Kontur (Top Inks):** `#090515`, `#09090e`, `#09070d`, `#131118`, `#181518`, `#181a1d`, `#1a1921`, `#1b242e`
- **Canlı Aksanlar (Top Accents):** `#ffef62` (parlak altın), `#ffb618` (sıcak altın), `#ffa73e` (kehribar), `#3ac0fb` (gök camgöbeği), `#00e7ff` (elektrik cyan), `#df6dff` (destansı mor), `#d60086` (mitik magenta)

### 2.4 `intelfy.co/ui-library` Canlı Görsel Arketip Özeti (99 Oyun Kataloğu)
Canlı `https://intelfy.co/ui-library` incelemesinde 4 ana Roblox görsel arketipi ayrıştırılmıştır:
1. **Glossy Pop / Simulator** (*Pet Simulator 99*, *Grow a Garden*): Kalın `3–5 px` siyah dış hat, parlak dikey gloss gradyanları, yüksek enerjili lime/pembe/altın butonlar (→ **Stil B**).
2. **Dark Fantasy / Strategy-RPG** (*Anime Crusaders X*): Derin obsidyen iç zemin (`#08090C`–`#0B0C10`), ikon arkasında radyal nadirlik parıltısı, ince metalik iç çizgi + parlak nadirlik çerçevesi (→ **Stil A**).
3. **High-Contrast Action / Gacha** (*Blade Ball*): Çelik-lacivert gövde, çapraz yarı saydam cam parlaması (diagonal sheen), çift konturlu (koyu dış + buz-mavisi/altın iç) strateji çerçeveleri (→ **Stil C**).
4. **Sleek Modern Dark** (*Fisch*): Mat koyu kömür zemin, ince `1 px` çizgiler, alttan yukarı yumuşak nadirlik geçişi (daha minimal/yetişkin PC-RPG tonu).

---

## 3. Üç Özgün Görsel Stil Önerisi (Karşılaştırma)

Karşılaştırma panosu: [`style_comparison_board.jpg`](./roblox_style_candidates/style_comparison_board.jpg)

| Özellik | **Stil A — Royal Obsidian Fantasy** | **Stil B — Glossy Roblox Pop** | **Stil C — High-Contrast Epic Strategy** |
|---|---|---|---|
| **Önizleme Görseli** | [`style_a_royal_obsidian.jpg`](./roblox_style_candidates/style_a_royal_obsidian.jpg) | [`style_b_roblox_pop.jpg`](./roblox_style_candidates/style_b_roblox_pop.jpg) | [`style_c_epic_strategy.jpg`](./roblox_style_candidates/style_c_epic_strategy.jpg) |
| **İlham / DNA** | Modern Fantastik Roblox RPG + Kraliyet Camı (*Anime Crusaders X* × *Clash* premium) | Front-Page Roblox Simulator / Tycoon (*Pet Sim 99!* × *Anime Defenders* × *TTD*) | Rekabetçi Orta Çağ Strateji (*BedWars* × *Clash Royale* × *Blade Ball*) |
| **Ana Panel Zemini** | Derin gece laciverti / obsidyen cam (`#111526` → `#1A2038`, `%92` opaklık) | Koyu kömür-lacivert yuvarlatılmış çerçeve (`#181B2C` → `#232842`) | Zırhlı koyu çelik-lacivert (`#121A29` → `#1C2A40`) + ince altın köşe şeritleri |
| **Başlık Şeridi** | Parlak safir mavi şerit (`#1E6BFF` → `#1240A8`) + dövme altın kenarlık (`#FFD452`) | Eğimli canlı altın-camgöbeği kurdele (`#FFD633` → `#FF9900`, cyan arka uçlar) | Geniş kraliyet mavisi header bar (`#1F78D1` → `#134A8C`) + keskin metalik çerçeve |
| **Kart Tasarımı** | Koyu iç kuyu (`#192038`) + parlayan renkli nadirlik çerçevesi (Mavi/Mor/Teal/Altın) | Tam renkli canlı nadirlik gradyanı + kalın parlak çerçeve + yıldız rozetleri | Keskin zırhlı kart + üstte nadirlik etiketi + stat satırı + çift aksiyon (`Yükselt` / `Seç`) |
| **Aksiyon Butonları** | Parlak 3D zümrüt yeşil (`#3BE04E` → `#1E9B31`) ve altın (`#FFD447` → `#D98A12`) | Çok kalın konturlu, parlak oyuncak-benzeri 3D yeşil (`#42EE4E`) ve sarı (`#FFCF33`) | Net, okunaklı altın-kehribar (`#F7B731`) ve çelik-mavi butonlar, kompakt strateji düzeni |
| **Tipografi** | `Montserrat` ExtraBold / `BuilderSans` ExtraBold, saf beyaz + `2.5 px` koyu kontur | `FredokaOne` / `BuilderSans` ExtraBold, kalın `3–3.5 px` siyah kontur + parlak beyaz | `Montserrat` Bold / `GothamBlack`, keskin `2 px` kontur, yüksek veri yoğunluğu |
| **Idle Kingdoms Temasına Uyumu** | **Çok Yüksek (9.5/10)** — Krallık & orta çağ kimliğini korurken tamamen modern Roblox görünümü verir | **Yüksek (8.5/10)** — Roblox genç kitlede en yüksek CTR ve "hemen tıkla" enerjisi; orta çağ ciddiyeti biraz daha çizgi-filmleşir | **Çok Yüksek (9/10)** — Ordu/RTS/Kale strateji mekaniklerini en net okutan düzen; daha "taktiksel" durur |
| **96 Mevcut PNG İkonla Uyum** | **Mükemmel (0 yeniden yükleme gerekir)** — Koyu zemin mevcut boyalı ikonları anında parlatır; yalnızca `DesignTokens` + `Components` güncellenir | **Çok İyi** — Mevcut ikonlar koyu/renkli kartlarda parlar; sadece panel 9-slice yerine kod tabanlı `UIGradient + UIStroke` geçilir | **Mükemmel (0 yeniden yükleme gerekir)** — Mevcut 96 ikon doğrudan koyu strateji kartlarına oturur |
| **Uygulama Maliyeti (R21.6)** | **Düşük–Orta** (1–2 saat: `DesignTokens.luau` + `Components.luau` + ekran renk/kart revizyonu) | **Orta** (2 saat: eğimli ribbon header, yuvarlak glossy kartlar, parlak sağ ray ve alt dock) | **Düşük–Orta** (1–2 saat: çelik-lacivert panel, üst rarity pill, stat/aksiyon kartları) |

---

## 4. Ortak Teknik Kazanım (Hangi Stil Seçilirse Seçilsin)

Seçilen stil hangisi olursa olsun, bir sonraki uygulama adımında (`R21.6 — Style Overhaul`) aşağıdaki 5 teknik kural uygulanacaktır:
1. **Parşömen (`#FAF0DA`) ve soluk ahşap (`#5E381F`) tamamen kaldırılacak**; yerine seçilen stilin yüksek kontrastlı koyu iç zemini + canlı gradyan katmanları gelecek.
2. **Tüm başlık, sayı ve buton metinleri saf beyaz (`#FFFFFF`) + kalın koyu `UIStroke`** olacak (sıfır kahverengi düşük kontrastlı metin).
3. **Mevcut 96 onaylı Roblox PNG ikonu korunacak** — kaynak, bina, birim, ekipman ve iksir ikonları yeni koyu kart/yuva zemininde hiçbir ekstra yükleme maliyeti olmadan parlayacak.
4. **Panel gövdeleri esneyen bulanık wood PNG yerine net `Frame + UIGradient + UIStroke + UICorner` (çift kontur: dış koyu + iç parlak bevel)** ile çizilecek; 1080p ve 720p'de sıfır bulanıklık olacak.
5. **Türkçe karakter (`ÇĞİÖŞÜçğıöşü`) tam desteği** için seçilen fontun Roblox Studio içinde canlı render kontrolü yapılacak (`Montserrat` / `BuilderSans` öncelikli, `FredokaOne` kullanılırsa glif doğrulaması zorunlu).

---

## 5. Karar Noktası

Kullanıcı aşağıdaki seçeneklerden birini onayladığında `R21.6` uygulama fazına geçilecektir:
- **Stil A — Royal Obsidian Fantasy**
- **Stil B — Glossy Roblox Pop**
- **Stil C — High-Contrast Epic Strategy**
- **Hibrit** (ör. *Stil A'nın obsidyen-altın çerçevesi + Stil B'nin parlak yeşil/altın butonları* veya *Stil C'nin kart düzeni + Stil A'nın header'ı*)
