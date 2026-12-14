# Idle Kingdoms — R21.1 Virality Skills Araştırması ve Görsel Kalite Geliştirme Raporu

- **İncelenen Dış Proje:** `https://github.com/Intelfy-Co/virality-skills` (geçici izole scratch dizininde incelendi; Idle Kingdoms reposuna **kopyalanmadı**)
- **İncelenen API & Katalog:** `https://intelfy.co/api/public` (`API.md`), `https://intelfy.co/ui-library`
- **Mevcut Proje Referansı:** `https://github.com/WinierKingYT/Kingdom-dle` · Dal: `development/v0.5` · R21 Commit: `93939ca`
- **Tarih:** 2026-12-14 · **Kapsam:** Salt araştırma ve analiz (kod, GUI görseli, R22 modeli, ücretli API çağrısı veya Roblox yüklemesi yapılmadı)

---

## 1. Virality Skills Mimarisi

`Intelfy-Co/virality-skills`, Agent Skills (`SKILL.md`) ve Claude Code plugin (`.claude-plugin/plugin.json`, `marketplace.json`) biçiminde paketlenmiş iki ana beceriden oluşan, Python 3.9+ standart kütüphane tabanlı (isteğe bağlı Pillow) hafif bir araç setidir:

1. **`skills/roblox-ui-packs/` (v0.6+):**
   - Oyun türüne/ekran adına göre 99 popüler Roblox oyunundan ilhamla Intelfy tarafından üretilmiş **920 sürümlü UI paketi** (`assets/public-packs.zip`, `4.74 MB`) sunar.
   - Seçilen oyunun **Simple** (düz renk/sade vektör) ve **Refined** (gradyan/kabartma/vurgulu) ikon varyantlarını yan yana SVG/HTML galeriyle seçtirir (`games.py` → `icons.py` → `packs.py`).
   - Seçilen paketin `pack.json` + `layout.json` + `tokens.json` + `art/*.svg` verisini `remix.py` + `render.js` üzerinden **düzenlenebilir Figma Plugin API JavaScript koduna** derler (`use_figma` veya `local_figma`).
2. **`skills/roblox-thumbnails/` (v0.8+):**
   - Ücretsiz, anahtarsız ve salt-okunur Intelfy Açık API'sini (`https://intelfy.co/api/public`, dakikada 30 istek) kullanarak hedef Roblox nişindeki en çok ve en az oynanan oyunların thumbnail/ikonlarını indirip Pillow iletişim sayfalarına (`top/sheet.jpg`, `bottom/sheet.jpg`) ve `references.md` tablosuna dönüştürür (`find_references.py` + `sheet.py`).
   - Niş bulgularını `reference/what-works.md` (7.882 oyun, 15.673 görsel korelasyon çalışması) ile karşılaştırır, `briefs.json` şeması yazar ve isteğe bağlı ücretli Gemini/Vertex Nano Banana API (`generate_images.py`) ile görsel üretip 1920×1080 JPG / 512×512 PNG olarak dışa aktarır.

---

## 2. İncelenen Dosyalar ve Kaynaklar

### Virality Skills (Geçici Scratch Klonu)
- Kök & Sözleşme: `README.md` (96 satır), `LICENSE` (MIT, 21 satır), `API.md` (125 satır), `.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`.
- `skills/roblox-ui-packs/`: `SKILL.md` (99 satır), `VERSION`, `assets/public-packs.zip` (1.021 giriş; `games.json`, `catalog.json`, `packs/<universeId>/<slug>/v*.zip`), `scripts/check_update.py`, `scripts/packs.py`, `scripts/games.py`, `scripts/icons.py`, `scripts/styles.py`, `scripts/remix.py`, `scripts/render.js`.
- `skills/roblox-thumbnails/`: `SKILL.md` (185 satır), `VERSION`, `reference/what-works.md` (100 satır), `scripts/check_update.py`, `scripts/find_references.py`, `scripts/generate_images.py`, `scripts/sheet.py`.

### Idle Kingdoms R21 (`development/v0.5`, `93939ca`)
- `docs/ui/`: `UI_DESIGN_SYSTEM.md`, `UI_ASSET_MANIFEST.md`, `R21_GUI_ACCEPTANCE.md`, `R22_VISUAL_HANDOFF.md`, `IDLE_KINGDOMS_VISUAL_IDENTITY.md`.
- `v05_test_src/Client/CrownwoodUI/`: `DesignTokens.luau`, `Theme.luau`, `AssetRegistry.luau`, `Components.luau`, `ScreenStateController.luau`, `CrownwoodApp.luau` ve `Screens/*.luau`.
- `assets/ui/`: `manifest.json`, `screens/hud_mockup_crownwood_1080p.png`, `screens/r22_race_architecture_sheet.png`, `screens/r22_units_king_materials_sheet.png` ve örnek kesilmiş PNG'ler (`panels/panel_wood_main.png`, `buttons/btn_primary_gold.png`, `icons/resources/res_gold.png`, `rarity/rarity_legendary_gold.png`).

---

## 3. Araçların Çalışma Yöntemleri ve Güvenlik Denetimi

| Script | Dış Bağlantı | Güvenlik & Veri Davranışı | Değerlendirme |
| --- | --- | --- | --- |
| `check_update.py` | `raw.githubusercontent.com/.../plugin.json` | `NoRedirect`, 3 sn timeout, 16 KB tavan, semver doğrulama; uzaktan kod **asla çalıştırmaz**. | Güvenli (salt sürüm okuma) |
| `packs.py` | `https://intelfy.co/ui-packs/*` | `NoRedirect`, 32 MB indirme + 64 MB zip-bomb sınırı, SHA-256 + boyut doğrulaması, katı dosya izin listesi (`pack.json`, `layout.json`, `tokens.json`, `preview.png`, `art/<slug>.svg`), atomik geçici dizin açılımı, `--bundled` ile %100 çevrimdışı. | Çok güçlü veri hijyeni |
| `games.py` & `styles.py` | `https://intelfy.co/ui-packs/*` (yalnız önizleme) | Çevrimiçi aramada beceri sürümü + standart UI kategorisi + offset gönderir (`search_context`). Kullanıcı metni/brief gönderilmez; `INTELFY_UI_SEARCH_CONTEXT=0` veya `--bundled` ile tamamen kapatılır. | Kontrollü telemetri |
| `icons.py` | Yok (%100 çevrimdışı) | `public-packs.zip` içinden Simple ve Refined SVG'leri base64 gömülü `comparison.svg` + `index.html` olarak üretir. | Tamamen çevrimdışı |
| `remix.py` & `render.js` | Yok (%100 yerel) | `pack.json`/`layout.json`/`tokens.json` + SVG'leri derler; `--part`, `--text`, `--color`, `--art`, `--icon`, `--add-icon` destekler. 49 KB üstünde `\uE000-\uE3FF` fragman sıkıştırmasıyla 50 KB bulut Figma çağrı sınırına sığar. | Temiz, veri-odaklı |
| `find_references.py` & `sheet.py` | `intelfy.co/api/public`, `tr.rbxcdn.com` | 30 istek/dk sınırına uygun `429 Retry-After` bekler; `/Webp/` → `/Png/` dönüşümüyle Roblox CDN'den indirip Pillow iletişim sayfası (`sheet.jpg`) ve `references.md` üretir. | Araştırmada güvenle kullanıldı |
| `generate_images.py` | `generativelanguage.googleapis.com` / Vertex AI | `GEMINI_API_KEY` ister, görsel başına ücretlidir (`--dry-run`, `--only` destekler). **Bu araştırmada ÇALIŞTIRILMADI.** | R21.1 kapsamı dışında |

---

## 4. Idle Kingdoms Niş Araştırma Sonuçları (Intelfy Açık API)

- **API Anlık Görüntüsü (`GET /api/public`, 2026-12-14):** **19.113 oyun**, **94.746 görsel**, **60 tür/alt-tür** (`playersReadAt: 2026-12-14T01:54:41Z`).
- **İlgili Roblox Türleri:** `Simulation / Tycoon` (2.658), `Simulation / Incremental Simulator` (2.363), `Strategy / Tower Defense` (243), `RPG / Action RPG` (271), `Simulation / Idle` (132), `Strategy / None` (91), `RPG / Open World & Survival RPG` (42), `RPG / Turn-based RPG` (38).

### 4.1 Niş Sorgu Özeti (En Yüksek vs Görece Düşük Performanslı Oyunlar)

| Sorgu | Toplam | Öne Çıkan Yüksek Performanslı Örnekler (Peak · Visits · Beğeni) | Görece Düşük Performanslı Karşılaştırma Örnekleri |
| --- | ---: | --- | --- |
| `q=army` | 82 | **Roll Army to Fight!** (`12.0K` · `9.5M` · `%94.9`), **Command An Army** (`8.9K` · `105.3M` · `%94.4`), **Summon a Pet Army** (`8.1K` · `13.4M` · `%89.2`) | `Army Tower Tycoon` (`0` · `1.1M` · `%89.0`), `Army Fighting Tycoon` (`0` · `2.2M` · `%82.7`) |
| `q=medieval` | 28 | **Build a Medieval Army ⚔️** (`2.6K` · `108.7M` · `%91.4`, Tycoon), **Medieval Life [BECOME KING]** (`459` · `10.1M` · `%84.3`, RPG), **MEDIEVAL STRATEGY** (`388` · `88.3M` · `%82.3`, Strategy) | `Lands of Citramaria` (`0` · `1.4M` · `%68.8`), `Medieval Clash! -Perfected-` (`0` · `1.9M` · `%86.7`) |
| `q=kingdom` | 28 | **Kingdom World** (`4.4K` · `167.7M` · `%92.4`), **Clone Kingdom Tycoon** (`954` · `235.9M` · `%86.5`), **Kingdom Architect Tycoon** (`363` · `11.1M` · `%93.7`) | `[🏰NEW] Build a Kingdom` (`0` · `1.8M` · `%88.4`), `Kingdom Hearts: Keyblade Story` (`0` · `1.5M` · `%83.8`) |
| `q=idle` | 143 | **Get Your First Car!** (`7.1K`), **Roll a Username** (`3.7K` · `%92.0`), **Idle Mafia Game** (`2.0K` · `22.2M` · `%87.4`) | `My Cubis Farm` (`0` · `1.4M`), `Cart Ride Into Hazbin Hotel` (`0` · `1.1M`) |
| `q=civilization` | 7 | **Fantasy Civilizations** (`1.1K` · `449K` · `%86.3`), **civilization survival game** (`282` · `32.0M` · `%77.3`) | `RNG Civilization` (`9` · `5.2M` · `%37.7`), `Civilization Simulator` (`0` · `3.0M` · `%72.7`) |
| `q=fantasy` | 13 | **Fantasy Civilizations** (`1.1K`), **Griffin's Destiny** (`144` · `80.8M` · `%92.9`) | `Fantasy Card RNG: Renaissance` (`0` · `2.5M` · `%94.1`), `Fantasy RNG` (`1` · `1.7M` · `%94.1`) |
| `genre=Tycoon` / `Strategy` | 2.645 / 385 | `Steal An Egg` (`5.19M`), `Toilet Tower Defense` (`187K`), `Anime Adventures` (`90.8K`), `Anime Crusaders X` (`69.8K` · `%98.0`) | `Restaurant Tycoon 4` (`0`), `Legends Tower Defense` (`0` · `%57.3`) |

### 4.2 Görsel İletişim Sayfası İnceleme Bulguları (`top/sheet.jpg` vs `bottom/sheet.jpg`)
- **Öne Çıkan Kalıplar (Üst 12):**
  - **Anlık İlerleme Hikâyesi (Sıfır/Az Yazı):** `#11 Build a Medieval Army` (solda yırtık köylü + ahşap kulübe → kalın kırmızı ok → sağda taçlı Kral + zırhlı şövalyeler + taş kale, **0 kelime**) ve `#5 2 Player Army Tycoon` (`DAY 1` vs `DAY 100` kulübe → üs) oyunun Idle/Tycoon + Ordu döngüsünü 1 saniyede anlatır.
  - **Kahraman + Düzenli Ordu Formasyonu:** `#2 Command An Army` (0 kelime, atlı lider + arkasında kırmızı kalkanlı düzenli ordu hattı), `#7 Build an Army!`, `#10 Army Commander Tycoon` düşük/orta kahraman açısından net birim sıraları ve parlak gün ışığı kullanır.
  - **RNG & Boss Odağı:** `#1 Roll Army to Fight!` (`1 in 7,325,843` nadirlik ödül anı) ve `#3 Summon a Pet Army` (dev boss merkezde + etrafında küçük birimler, 0 kelime).
- **Zayıf Kalıplar (Alt 6):**
  - `#4 [NEW] Build a Kingdom` ve `#5 Medieval Clash! -Perfected-`: Ham, ışıksız oyun içi ekran görüntüsü; `#4`'te ekran üstüne yapıştırılmış `$1/S -> +$9,531,421/S` yazısı; `#1 Army Tower Tycoon`'da oyun içi HUD (`Area 4 %75/%100`, `E Attack`) thumbnail'a sızmış; `#2 Lands of Citramaria`'da düşük kontrastlı gri/çamurlu palet 300 px genişlikte silüeti yok ediyor.
- **Metodolojik Uyarı (`what-works.md` ile uyumlu):** Bu bulgular **korelasyondur, kesin nedensellik kanıtı değildir**. Oyun içi kalıcılık, güncelleme sıklığı ve reklam bütçesi oyuncu sayısını doğrudan etkiler; görsel ilkeler yalnız yüksek okunabilirlik varsayılanı olarak kullanılmalıdır.

---

## 5. Crownwood GUI Karşılaştırma Raporu

`assets/ui/public-packs.zip` içindeki 920 paket incelendi; özellikle **BedWars** (`upgrade-shop`, `inventory`, `achievements`, `Simple` vs `Refined` HUD), **Blade Ball** (`daily-login`, `high-value-item`), **Toilet Tower Defense** (`daily-quests`, `listing-item`) ve **Ability Craft** (`abilities`, `crafting`) referans alındı.

### 5.1 R21 Crownwood Varlık & Kod Denetiminde Yakalanan Gerçek Kusurlar
1. **`assets/ui/panels/panel_wood_main.png` alt kenar kesilmesi:** `tools/process_ui_assets.py` içindeki sabit `3×4` eşit ızgara bölmesi nedeniyle ahşap ana panelin alt kenar çerçevesi hafifçe kırpılmıştır (buna karşılık `btn_primary_gold.png` ve `res_gold.png` son derece temizdir). Sabit ızgara yerine bağlantılı bileşen / beyaz boşluk vadisi (projection profile) algılaması gerekir.
2. **`assets/ui/rarity/rarity_legendary_gold.png` 9-Slice taç esnemesi riski:** Üstteki altın taç filigranı 9-Slice çerçeve PNG'sine gömülüdür; kart yatay büyütüldüğünde `ScaleType = Slice` üst tacı genişletecektir. Taç/köşe arması ayrı bir ortalama katman (`Active = false`) olarak ayrıştırılmalıdır.
3. **Kodlanmış ekranlarda metin yoğunluğu (`v05_test_src/Client/CrownwoodUI/Screens/*.luau`):** `hud_mockup_crownwood_1080p.png` çok güçlü görsel hiyerarşi sunmasına rağmen mevcut Luau ekranlarının çoğu (`VillageAndBuildScreens`, `KeepMergeSkillScreens`, `WorldRaidBossDungeonScreens`) tek blok çok satırlı `TextLabel` kullanmaktadır; 85 PNG henüz Studio'ya yüklenmediği için (`0/85`) görsel slot/grid yoğunluğu tam yansımamaktadır.

### 5.2 Ekran Bazlı Karşılaştırma Matrisi

| Ekran / Bileşen | Mevcut Crownwood Tasarımı | Dış Referans (`virality-skills`) | Alınabilecek Tasarım İlkesi | Mevcut Crownwood Avantajı | Geliştirilmesi Gereken Nokta | Önerilen Değişiklik |
| --- | --- | --- | --- | --- | --- | --- |
| **Ana HUD & Kaynak Çubuğu** | Üst 6 kaynak + sol/sağ ray + alt 5 sekme (`MainHudView.luau`) | `BedWars` Simple/Refined HUD (`1080×316`, 8 ikon, kısayol rozeti) | Kısa sayı + ikon + isteğe bağlı kısayol rozeti (`hotkey`), metin etiketlerini azaltma | Merkez %70+ açık dünya, Gıda-0 uyarısı, gerçek sunucu hızı (`+/dk`) | Üst çubukta 128px kutular dar ekranda sıkışabilir; metin etiketi (`Odun:`) yer kaplıyor | Kaynak adını tooltip'e alıp kutuda yalnız ikon + `1.2K/4K` + doluluk çubuğu göster |
| **Köy / İnşa / Yükseltme** | Liste tabanlı kartlar (`VillageAndBuildScreens.luau`) | `BedWars upgrade-shop` (`1443×723`, 35 parça) & `Ability Craft crafting` | 2 sütunlu grid + sağda seçili öğe sabit ayrıntı/karşılaştırma sütunu | 6 kategori, gerçek maliyet/süre, yıkım onay modalı | Uzun dikey liste, seçili bina öncesi/sonrası fark çubuğu eksik | Sol 2-3 sütun kart gridi + sağda seçili bina yükseltme fark paneli (master-detail) |
| **Envanter & İşçi** | Dikey görev satırları (`+ İşçi Ata`) | `BedWars inventory` (`1276×461`, 51 parça) | Net kare yuva ızgarası + tek tık kategori filtresi + boş yuva göstergesi | 9 işçi durumu ve kalıcı şablon ayrımı | `−` azaltma ve aktif işçi sayacı satır içi eksik | Her kaynak satırına `[−] [atanan/kapasite] [+]` kompakt kontrolü ekle |
| **Koleksiyon Kitabı & Nadirlik Kartları** | Dikey `CreateRarityCard` listesi (`CollectionBookScreen.luau`) | `Blade Ball high-value-item` (`810×525`) | Görsel portre odaklı 3-4 sütunlu kart ızgarası, nadirlikte net merkez parlaklık | 6 renk-dışı nadirlik şekli + bağımsız 4 Çağ arması | Dikey liste kitap hissini zayıflatıyor; taç 9-Slice'ta esneyebilir | 3-4 sütunlu parşömen grid + üst taç armasını ayrı non-stretch `ImageLabel` katmanı yap |
| **Pazar & Çarklar** | Sekmeli metin ağırlıklı kartlar (`MarketWheelBuffScreens.luau`) | `Toilet TD listing-item` (`1203×675`) & `confirm-purchase` | Alış/satış fiyat sütunu + anlık toplam önizleme + sade onay modalı | Altın vs Kraliyet Çarkı kimlik ayrımı, ayrı pity, sunucu RNG | Çark görseli (`wheel_gold_frame` / `wheel_royal_frame`) henüz dönen katman olarak bağlı değil | `AssetRegistry` yüklendiğinde dönen çark + sabit üst ibre (`wheel_pointer_crest`) katmanını bağla |
| **Günlük Ödül & Başarımlar** | Tek özet kart (`MetaArenaSettingsScreens.luau`) | `Blade Ball daily-login` (`994×660`, 32 parça) & `BedWars achievements` | 7 günlük yatay/grid takvim (Gün 7 büyük vurgu kartı) + başarımda ilerleme çubuğu | Sunucu otoriteli UTC `dayKey` ve seri takibi | 7 gün görsel olarak ayrı kutular halinde çizilmiyor | 6 küçük + 1 büyük (7. gün) Crownwood kart şeridi ekle |
| **Panel & Buton Sistemi** | `Components.luau` (`CanvasGroup` + 9-Slice + `UIStroke`) | `tokens.json` + `pack.json` part grupları | Durum token'ları (`surface`, `heading`, `confirm`, `danger`) ve tutarlı iç boşluk | Sıfır framework yükü, 10 katmanlı `DisplayOrder`, çift-tık kilidi | `panel_wood_main.png` alt kenar kırpığı | `tools/process_ui_assets.py` akıllı bbox kesimine geçirilip yalnız kırpık paneller yenilenmeli |

---

## 6. Alınabilecek Teknikler (Crownwood Mimarisiyle Karşılaştırma)

| Teknik | Virality Skills Yaklaşımı | Crownwood Mevcut Durum | Karar & Gerekçe |
| --- | --- | --- | --- |
| **Sürümlü UI paket + SHA-256** | `packs.py` (`version`, `sha256`, `bytes`) | `assets/ui/manifest.json` (`version: R21-V1`) | **AL (Hafif):** `manifest.json`'a her PNG için `sha256` ve `bytes` alanı ekle; `r21_gui_system_tests.luau` doğrulamasını güçlendirir. |
| **`pack.json` / `tokens.json` / `layout.json`** | 3 ayrı JSON dosyası | `DesignTokens.luau` + `AssetRegistry.luau` + `manifest.json` | **KISMEN AL:** Yeni JSON layout motoru kurma (gereksiz framework!); yalnız `tokens` + `manifest` senkronizasyonunu koru. |
| **Düzenlenebilir görsel katmanlar** | `layout.json` ayrı `FRAME`/`ART`/`TEXT` düğümleri | `Components.luau` gömülü `CreatePanel` + `TextLabel` | **AL:** Nadirlik üst tacı ve çark ibresini 9-Slice çerçeveden ayrı `ImageLabel` katmanı olarak ayır. |
| **Simple vs Refined ikon varyantları** | Her oyunda 2 ayrı ikon seti (`icons.py`) | Tek el boyaması Crownwood ikon seti | **HEDEF BAZLI AL:** İki komple ikon seti üretme; yalnız `24px` küçük HUD/komut ikonları için sadeleştirilmiş yüksek kontrastlı silüet kuralı uygula. |
| **Görsel karşılaştırma galerileri** | `sheet.py` (`contact_sheet`) + `comparison.svg` | Yok (tekil PNG dosyaları) | **AL (Yüksek Değer):** `tools/process_ui_assets.py` içine 85 PNG'yi tek `assets/ui/preview_sheet.jpg` iletişim sayfasında gösteren QC çıktısı ekle — `panel_wood_main.png` gibi kesim hatalarını anında yakalar! |
| **Referans seçme (`games.py`/`icons.py`)** | Etkileşimli 3 oyunluk galeri | Sabit Crownwood kimliği seçildi | **ALMA (R21 için gereksiz):** Idle Kingdoms stili zaten kilitli; yalnız gelecek yeni oyunlarda (Eleven Game Factory) kullan. |
| **Figma Plugin API üretimi (`remix.py`/`render.js`)** | Figma'da düzenlenebilir katman oluşturma | Doğrudan Roblox Luau + Rojo | **ALMA (R21 için gereksiz):** Ek Figma→Roblox aktarım yükü oluşturur; R21 Luau bileşenleri zaten doğrudan Roblox'ta çalışır. |
| **Otomatik görsel boyutlandırma (`sheet.py export`)** | Merkez crop + `1920×1080 JPG` / `512×512 PNG` | `process_ui_assets.py` (`128×128` / `256×256`) | **AL (R23 için):** R23 mağaza görsellerinde `sheet.py` merkez-kırpma dışa aktarım kalıbını kullan. |
| **Görsel QC & 300px okunabilirlik kontrolü** | `SKILL.md` 7 maddelik red listesi + 300px küçültme testi | Yalnız PNG magic + boyut testi | **AL (Yüksek Değer):** Her yeni ikon/thumbnail için 32px (ikon) ve 300px (thumbnail) okunabilirlik + kenar kırpık kontrolü ekle. |
| **Hedefli revizyon (`--only id`)** | `generate_images.py --only t3` | Tüm sheet yeniden üretim riski | **AL:** `process_ui_assets.py` tekil varlık yeniden işleme (`--only panel_wood_main`) desteklemeli. |
| **Thumbnail `briefs.json` şeması** | `game` bağlamı + `images[{id, aspect, refs, prompt, text}]` | Yok | **AL (R23 için):** R23 tanıtım görselleri için doğrudan benimsenebilir. |

---

## 7. Önerilen GUI Geliştirmeleri (Crownwood Kimliğini Koruyarak)

1. **`tools/process_ui_assets.py` Akıllı Kesim + İletişim Sayfası QC (P0):** Sabit `cols×rows` kesimi yerine projeksiyon/bağlantılı bileşen kesimi kullanarak `panel_wood_main.png` alt kenar kırpığını gider ve tüm 85 varlığı tek bakışta denetleyen `preview_sheet.jpg` üret.
2. **Nadirlik Taç/Arma Katman Ayrımı (P0):** `rarity_legendary_gold` ve `rarity_mythic_astral` üst armalarını 9-Slice gövdeden ayrı, esnemeyen merkezli `ImageLabel` olarak bağla.
3. **Master-Detail & Grid Düzeni (P1):** `VillageAndBuildScreens` (İnşa), `CollectionBookScreen` (Koleksiyon) ve `MetaArenaSettingsScreens` (7 Günlük Ödül) ekranlarını metin ağırlıklı dikey listeden 3-4 sütunlu Crownwood kart ızgarasına geçir; işçilerde `[−] [sayı] [+]` kontrolü ekle.
4. **Üst Kaynak Çubuğu Sıkılaştırması (P1):** `1366×768` ekranlarda rahat nefes alması için kaynak isimlerini tooltip'e taşıyıp kutuda yalnız ikon + `miktar/tavan` + ince doluluk çubuğu bırak.
5. **Dönen Çark Katman Bağlantısı (P2):** `MarketWheelBuffScreens` içinde `wheel_gold_frame` / `wheel_royal_frame` + `wheel_pointer_crest` görsellerini `TweenService` ile sunucu sonucuna oturan gerçek katmanlı çarka bağla.

---

## 8. R22 Modelleme ve Sanat Yönü Önerileri

`assets/ui/screens/r22_race_architecture_sheet.png` ve `r22_units_king_materials_sheet.png` ile Roblox niş liderleri (`Build a Medieval Army`, `Command An Army`, `BedWars`) karşılaştırıldığında kritik bir **2.5D üstten okunabilirlik kuralı** ortaya çıkmaktadır:

> **Ana R22 Bulgusu:** `r22_race_architecture_sheet.png` mimari silüet olarak 2.5D kameraya çok uygundur. Ancak `r22_units_king_materials_sheet.png` **7.5 kafa gerçekçi yetişkin oranları ve koyu gri metal zırh** kullanmaktadır; bu oranlar 35–60 stud yukarıdaki 2.5D kamerada ince gri çubuklara dönüşüp okunmaz. R22 3D karakter modelleri Crownwood malzemelerini korurken **daha tok, geniş omuzlu, büyük silah/kalkan/taç silüetli ve parlak fraksiyon kumaşlı stilize Roblox oranlarına** uyarlanmalıdır.

| Model Ailesi | Silüet & 2.5D Kamera Okunabilirliği | Malzeme & Renk Yönü (Crownwood) |
| --- | --- | --- |
| **İnsan / Cüce / Ork Mimarisi** | Çatı silüeti üstten 1 sn'de ayrışmalı: İnsan sivri kraliyet mavisi çatı + kuleler; Cüce basık geniş granit blok + bronz şerit + sıcak ocak ışığı; Ork sivri kazık çit + asimetrik koyu yeşil tente. | İnsan: `#D8CEB8` kireçtaşı + `#34566A` mavi; Cüce: `#6A6F75` granit + `#B8783E` bronz; Ork: `#5C402B` kaba kütük + `#4B633C` orman yeşili. |
| **Kale Seviye İlerlemesi (Lv.1–20)** | 4 belirgin kademe (Lv.1–5 gözetleme kulesi → Lv.6–10 avlulu küçük kale → Lv.11–15 çok kuleli kale → Lv.16–20 taç sancaklı büyük hisar). | Seviye arttıkça altın kenar şeridi ve mavi/ırk sancağı oranı artar (`Day 1 → Day 100` görsel tatmini). |
| **Ev & Üretim Binaları** | Çatı üstü işlev simgesi (Çiftlik altın buğday + değirmen kanadı, Oduncu kütük yığını, Taş Ocağı vinç, Demir Madeni koyu tünel + vagon, Depo varil/sandık). | Parlak doğal kaynak rengi çatı çevresinde odak noktası oluşturur. |
| **İşçi** | Geniş şapka/önlük + elde büyük okunabilir alet (çekiç/balta/kazma/sırt çuvalı). | Sıcak parşömen/kahve kumaş; askerden sade silüetle hemen ayrılır. |
| **Piyade / Süvari / Okçu / Büyücü** | **Üstten anlık sınıf ayrımı:** Piyade büyük kalkan + kılıç; Süvari belirgin at gövdesi + uzun mızrak; Okçu parlak orman yeşili kapüşon + büyük yay; Büyücü mor cübbe + parlayan kristal başlı asa. | Koyu gri metal yerine omuz/pelerin/kalkanda yüksek kontrastlı sınıf renk bloğu. |
| **Kral** | Askerlerden %25–30 daha iri, büyük altın taç, geniş kraliyet mavisi omuz pelerini ve yerde hafif altın aura halkası. | Eskitilmiş altın (`#C5A05F`) + Kraliyet mavisi (`#34566A`); savaş kalabalığında anında bulunur. |
| **Kaynak Düğümleri** | Odun (küme çam/kütük), Taş (katmanlı açık kaya), Gıda (altın buğday tarlası), Demir (koyu metalik damarlı kaya); tükenince düşük profilli boş silüet. | Zemin çimeninden (`#6E9B4C`) belirgin değer kontrastı. |
| **Sur & Kuleler** | 3 görsel aşama (ahşap kazık → kesme taş → mazgallı kale suru); Okçu Kulesi ahşap siper, Büyü Kulesi üstte kristal küre. | Köy sınırında kesintisiz geometrik hat; kapı kemeri belirgin. |
| **Dış Üretim Yapıları** | Ana köy binalarından farklı olarak geçici çadır/sancak + koruma kazıkları (sahiplik rengi bayraklı). | Kolay ayırt edilen sınır karakolu silüeti. |
| **Boss & Dungeon Temaları** | Dünya Bossu normal birimlerin 3–4× ölçeğinde, yüksek kontrastlı boynuz/kanat/silah silüeti; Dungeon Kat 5 Mini-Boss & Kat 10 Ana Boss farklı taş/meşale renk sıcaklığı. | Çamurlu karanlık yerine sıcak meşale + soğuk taş kontrastı (düşük parlaklıkta dahi okunur). |

---

## 9. Gelecek Kullanım Alanları (Yalnız Not — Değişiklik Yapılmadı)

- **Brain Eleven:** `roblox-thumbnails` niş veri çekme (`intelfy.co/api/public`) + `what-works.md` korelasyon kuralları, pazar araştırması ve görsel A/B hipotez motoru için yeniden kullanılabilir.
- **Eleven Game Factory:** Yeni oyun prototiplerinde `games.py` / `icons.py` çevrimdışı 99 oyunluk UI stil karşılaştırma galerisi ve `pack.json`/`tokens.json`/`layout.json` veri sözleşmesi hızlı konsept doğrulaması sağlar.
- **AI Asset Studio:** `packs.py` SHA-256 + boyut + dosya izin listesi doğrulama kalıbı, `sheet.py` iletişim sayfası + otomatik yeniden boyutlandırma ve `generate_images.py` `--dry-run` / `--only` hedefli revizyon iş akışı doğrudan uyarlanabilir.
- **Idle Kingdoms R23 Tanıtım Görselleri:** `find_references.py` niş kıyaslaması + `briefs.json` şeması + 300px okunabilirlik QC ile 5–6 farklı konsept (1: köylü → Kral+Kale ilerleme ikilisi, 2: Kral + düzenli ordu formasyonu, 3: Dünya Bossu tehdidi, 4: Kadim Hisar kuşatması, 5: 1:1 sade Kral/Kale ikonu — sıfır `TYCOON`/`SIMULATOR` yazısı) hazırlanabilir.

---

## 10. Lisans, Maliyet ve Teknik Riskler

1. **Lisans Ayrımı (Kritik):**
   - `LICENSE` (MIT) **yalnızca Virality Skills kaynak kodlarını** (`scripts/*.py`, `render.js`, `SKILL.md`) kapsar.
   - `intelfy.co/api/public` üzerinden dönen Roblox oyun thumbnail ve ikonları **ilgili oyun geliştiricilerine aittir** (`API.md` son satır); yalnızca niş analizi ve öğrenme amaçlıdır, **asla üretim varlığı veya img2img girdisi olarak kullanılamaz**.
   - `assets/public-packs.zip` içindeki vektör/UI varlıkları Intelfy tarafından üretilmiş bağımsız tasarımlardır (Intelfy'ye atıf gerektirir); MIT kod lisansının bu görsel paketlere otomatik uygulandığı **varsayılmamalıdır**. Idle Kingdoms kendi özgün **Crownwood** görsellerini ürettiği için telif riski taşımaz.
2. **Maliyet:** Intelfy API ve `public-packs.zip` ücretsizdir; `generate_images.py` Google Gemini/Vertex AI üzerinden görsel başına faturalandırılır (bu aşamada kullanılmadı).
3. **Teknik & Gizlilik Riskleri:**
   - Intelfy API dakikada 30 istek sınırı uygular ve veriler haftalık güncellenir (`peakPlayers` yaklaşık anlık okumadır, kesin zirve değildir).
   - `games.py` / `styles.py` çevrimiçi modda kategori bazlı `search_context` gönderir (`INTELFY_UI_SEARCH_CONTEXT=0` veya `--bundled` ile kapatılabilir).
   - `remix.py` bulut Figma çağrısında 50 KB sınırına sahiptir; Figma MCP bağlantısı olmadan canlı Figma katmanı üretilemez.

---

## 11. Öncelik Sıralı Değişiklik Önerileri (Kullanıcı Kararı Bekleniyor)

| Öncelik | Aşama | Önerilen Değişiklik | Etki |
| --- | --- | --- | --- |
| **P0** | R21.2 (Hızlı Onarım) | `tools/process_ui_assets.py` akıllı bbox kesimi + `preview_sheet.jpg` QC + `manifest.json` SHA-256 alanları + `panel_wood_main.png` alt kenar onarımı | Bozuk 9-Slice kenarını ve görünmez kesim hatalarını kapatır |
| **P0** | R21.2 (Hızlı Onarım) | `rarity_legendary_gold` / `rarity_mythic_astral` üst armalarını 9-Slice gövdeden ayrı esnemeyen katman yapma | Kart ölçeklemesinde taç bozulmasını önler |
| **P1** | R21.2 (GUI Polish) | İnşa, Koleksiyon ve 7 Günlük Ödül ekranlarını metin listesinden Crownwood kart ızgarasına geçirme; İşçi `[−]/[+]` kontrolü ve sadeleştirilmiş kaynak kutuları | Mockup (`hud_mockup_crownwood_1080p.png`) ile gerçek Studio ekranı arasındaki kalite farkını kapatır |
| **P1** | R21 Studio QA | `IdleKingdoms_V05_MemoryTest.rbxlx` üzerinde 85 PNG Bulk Import + canlı `1366×768`..`2560×1440` ekran görüntüsü doğrulaması | `RuntimeVerificationPending` maddelerini kapatır |
| **P2** | R22 Hazırlık | R22 karakter üretiminde `r22_units_king_materials_sheet.png` gerçekçi oranlarını 2.5D üstten okunabilir tok/stilize Roblox oranlarına uyarlama | 2.5D kamerada birim ve sınıf okunabilirliğini dramatik artırır |
| **P3** | R23 Pazarlama | `briefs.json` + 300px okunabilirlik testi + `sheet.py` 1920×1080 / 512×512 dışa aktarım hattıyla sıfır-jenerik-yazılı 5 thumbnail + 1 ikon üretimi | Mağaza tıklanma ve dönüşüm kalitesini yükseltir |
