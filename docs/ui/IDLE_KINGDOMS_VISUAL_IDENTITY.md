# Idle Kingdoms V0.5 — Özgün Görsel Kimlik: Crownwood (Krallık El İşçiliği)

> **Not:** `Crownwood — Krallık El İşçiliği` yalnızca GUI stil ailesinin çalışma adıdır; oyun markası **Idle Kingdoms** olarak korunur.

---

## 1. Üç Tasarım Konseptinin Karşılaştırması

Aynı 6 bileşen (üst kaynak çubuğu, menü başlık sancağı, Kale bina kartı, asker koleksiyon kartı, ana buton, mini harita arması) üç özgün görsel yönde üretildi:

- **Konsept A — Crownwood:** `assets/ui/screens/concept_a_crownwood.png`
- **Konsept B — Royal Cartography:** `assets/ui/screens/concept_b_royal_cartography.png`
- **Konsept C — Artisan Kingdom:** `assets/ui/screens/concept_c_artisan_kingdom.png`
- **Seçilen Ana HUD Mockup (1920×1080):** `assets/ui/screens/hud_mockup_crownwood_1080p.png`

| Değerlendirme Ölçütü | Konsept A — **Crownwood** *(Seçilen)* | Konsept B — Royal Cartography | Konsept C — Artisan Kingdom |
| --- | --- | --- | --- |
| **Okunabilirlik** | **Çok Yüksek (5/5):** Koyu ceviz (`#30231D`) üzerinde açık krem metin (`#F5EBD8`) ve parşömen (`#E7D7B6`) üzerinde koyu mürekkep kontrastı yüksek. | Yüksek (4/5): Açık parşömen yoğunluğu uzun oturumda parlayabilir; ince altın çizgiler 1366×768'de kaybolma riski taşır. | Orta-Yüksek (4/5): Sıcak renkler canlı ancak nadirlik çerçeveleriyle renk rekabetine girebilir. |
| **Özgünlük** | **Çok Yüksek (5/5):** Standart parlak Roblox Simulator balonlarından tamamen ayrışır; özgün el işçiliği kimliği verir. | Yüksek (4.5/5): Harita ekranında çok güçlü, ancak tüm inşa/ordu/çark ekranlarında tek başına ağır kalır. | Orta (3.5/5): Klasik TD/Tycoon oyunlarına daha yakın. |
| **Temaya Uygunluk** | **Çok Yüksek (5/5):** Idle Tycoon + RNG Koleksiyon + RTS/Kraliyet krallık dengesini tek dilde birleştirir. | Yüksek (4/5): Strateji tarafı güçlü, Tycoon sıcaklığı daha soğuk. | Yüksek (4/5): Köy/Tycoon güçlü, Dungeon/Boss ciddiyeti daha hafif. |
| **Üretilebilirlik (9-Slice & İkon)** | **Çok Yüksek (5/5):** Koyu ahşap + dövülmüş metal + altın köşeler 9-Slice ile her oranda bozulmadan ölçeklenir. | Orta-Yüksek (4/5): İnce çizgili süslemeler küçük butonlarda 9-Slice'ta ezilebilir. | Yüksek (4/5): Taş doku tekrarında ek varyant ister. |
| **Görsel Tutarlılık** | **Çok Yüksek (5/5):** 6 nadirlik rengi ve 3 ırk malzemesi koyu ceviz/parşömen zemin üstünde net ayrışır. | Orta-Yüksek (4/5): Lacivert zemin Rare (mavi) nadirliğiyle çakışabilir. | Orta (3.5/5): Çok renkli zemin nadirlik hiyerarşisini zayıflatır. |

### Seçim Kararı
**Konsept A — Crownwood (Krallık El İşçiliği)** tek ana stil olarak seçilmiştir. Konsept B'nin parşömen haritacılık dili yalnızca **Dünya Haritası** iç harita zemininde Crownwood çerçevesi içinde kontrollü olarak kullanılır; üç stil rastgele karıştırılmaz.

---

## 2. Irk Görsel Kimlikleri (2D İllüstrasyon & R22 Referansı)
*(Mevcut `CollectionCatalogV05` mekanik kimliği ve sahiplik kuralları değiştirilmez.)*

- **İnsan (`Race_Human`):** İşlenmiş açık kesme taş, koyu ceviz ahşap, kraliyet mavisi (`#34566A`) kumaş sancaklar, düzenli simetrik mimari, eskitilmiş altın kenarlar.
- **Cüce (`Race_Dwarf`):** Yoğun kesme granit ve dövme metal plakalar, geniş basık geometrik kemerler, bakır/bronz perçinler, yüksek sağlamlık hissi.
- **Ork (`Race_Orc`):** Kalın yontulmuş ahşap kirişler, kaba taş temeller, deri bağlamalar ve kontrollü asimetrik silüetler, toprak ve koyu orman yeşili tonları.

---

## 3. Altı Nadirlik & Dört Koleksiyon Çağı Ayrımı

| Nadirlik | Ana Renk | Malzeme & Renk Dışı Çerçeve Geometrisi |
| --- | --- | --- |
| **Common** | `#8E959C` | Dövülmüş mat demir düz çerçeve, basit perçinli köşeler. |
| **Uncommon** | `#528C57` | Orman yeşili mine şerit, pahlı köşe çıkıntısı. |
| **Rare** | `#3B7CB8` | Kraliyet mavisi metal kenar, çift oluklu kalkan köşeler. |
| **Epic** | `#8B54B8` | Ametist taşlı sivri gotik köşe kemeri, oyma iç çerçeve. |
| **Legendary** | `#D4A64A` | Eskitilmiş altın kraliyet işçiliği, üst taç filigranı ve kabartma köşe. |
| **Mythic** | `#3DA8A0` + `#E0C070` | Özgün mistik ay-taşı / obsidyen-altın işçiliği, seçkin yıldız-taç arması (**gökkuşağı/neon glow YOK**). |

### Koleksiyon Çağ 1–4 Arma Sistemi (Nadirlikten Bağımsız)
- **Çağ 1:** Tek bronz kalkan arması (`stage_1_bronze`).
- **Çağ 2:** Çift şeritli gümüş arma (`stage_2_silver`).
- **Çağ 3:** Kanatlı eskitilmiş altın arma (`stage_3_gold`).
- **Çağ 4:** Kraliyet taçlı tam arma (`stage_4_crown`).
