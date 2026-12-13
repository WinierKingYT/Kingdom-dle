# Idle Kingdoms V0.5 — R22 3D Modelleme Görsel Devir Teslim Kılavuzu

> **Kapsam Notu:** Bu belge yalnızca 2D stil ve oran referansıdır. R22 3D modelleme, rig, animasyon ve VFX üretimi henüz başlatılmamıştır.

## 1. Üretilen 2D Referans Sayfaları (`assets/ui/screens/`)
1. **Irk Mimarisi & Kale Gelişim Sayfası:** `assets/ui/screens/r22_race_architecture_sheet.png`
   - **İnsan (`Race_Human`):** Açık kesme kireçtaşı, koyu ceviz ahşap, kraliyet mavisi (`#34566A`) sancaklar, eskitilmiş altın kenarlar, simetrik Kale kademeleri.
   - **Cüce (`Race_Dwarf`):** Yoğun kesme granit, dövme bronz/demir plakalar, basık geniş geometrik kemerler, perçinli ağır yapı.
   - **Ork (`Race_Orc`):** Kalın yontulmuş kirişler, kaba taş temeller, deri bağlamalar, koyu orman yeşili/toprak tonlarında kontrollü asimetri.
2. **Asker Silüetleri, Kral & Malzeme Kartelası:** `assets/ui/screens/r22_units_king_materials_sheet.png`
   - 4 asker sınıfı silüet ayrımı (Piyade kalkan+kılıç, Süvari zırhlı binek, Okçu kapüşon+uzun yay, Büyücü asa+cübbe) + Kral Aurelius (eskitilmiş altın taç, kraliyet mavisi pelerin).
   - 6 temel Crownwood malzeme örneği (koyu ceviz, dövme demir, eskitilmiş altın, kesme kale taşı, sıcak parşömen, kraliyet kumaşı) ve 6 nadirlik motif yönü (gökkuşağı/neon glow YOK).

## 2. GUI–3D Tutarlılık Kuralları (R22 İçin)
- **Işık & Perspektif:** 2.5D üstten 3/4 bakışta silüet netliği önceliklidir; GUI bina ve asker ikonlarıyla aynı renk sıcaklığı (`#30231D` – `#C5A05F` – `#34566A`) korunmalıdır.
- **Koleksiyon Çağları:** Çağ 1–4 ilerlemesi 3D modellerde renk patlaması yerine kademeli arma/zırh/taç detayı artışı ile yansıtılmalıdır.
- **ViewportFrame Hazırlığı:** R22 gerçek Kral ve bina modelleri üretildiğinde, `ArmyAndKingScreens` ve `VillageAndBuildScreens` mevcut pencere görünürlük kurallarına bağlı olarak bunları doğrudan önizleyebilir.
