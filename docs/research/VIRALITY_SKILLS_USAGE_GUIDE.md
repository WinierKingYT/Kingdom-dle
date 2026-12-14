# Harici Araştırma Kaynağı Kılavuzu: Virality Skills (`Intelfy-Co/virality-skills`)

- **Kaynak Repo:** https://github.com/Intelfy-Co/virality-skills
- **Açık API Belgeleri:** https://github.com/Intelfy-Co/virality-skills/blob/main/API.md (`https://intelfy.co/api/public`, dakikada 30 istek, anahtarsız/salt-okunur)
- **İlgili Rapor:** [R21_1_VIRALITY_SKILLS_RESEARCH.md](R21_1_VIRALITY_SKILLS_RESEARCH.md)
- **Bağımlılık Politikası:** Virality Skills **asla zorunlu çalışma zamanı (runtime) veya build bağımlılığı değildir**; yalnızca geliştirme dışı/öncesi araştırma, kıyaslama ve kalite kontrolü aracı olarak geçici dizinlerde kullanılır.

---

## 1. Hangi Aşamalarda Kullanılabilir?

| Proje Aşaması | Kullanılabilecek Virality Skills Özelliği | Beklenen Katkı |
| --- | --- | --- |
| **UI / GUI Tasarımı (R21+)** | `skills/roblox-ui-packs` (`--bundled` çevrimdışı 99 oyunluk galeri, `tokens.json` / `pack.json` bilgi hiyerarşisi analizi) | Ekran yoğunluğu, grid düzeni, 7 günlük ödül şeridi ve master-detail karşılaştırması. |
| **Niş & Rakip Analizi (R22 / R23)** | `skills/roblox-thumbnails/scripts/find_references.py` (`--genres`, `--q`, `--top`, `--bottom`) | Hedef Roblox türlerinde en çok ve en az oynanan oyunların görsel desenlerini veriyle kıyaslama. |
| **R22 3D Sanat Yönü Doğrulaması** | İletişim sayfaları (`sheet.jpg`) + 2.5D üstten okunabilirlik kontrolü | Karakter silüeti, renk kontrastı ve fraksiyon ayrımının Roblox hedef kitlesinde net okunması. |
| **R23 Mağaza Thumbnail & İkonları** | `reference/what-works.md`, `briefs.json` şeması, 300px okunabilirlik QC, `sheet.py` (`1920×1080 JPG` / `512×512 PNG`) | Jenerik tür yazısı (`TYCOON`/`SIMULATOR`) içermeyen, 1 saniyede okunan mağaza görselleri hazırlama. |

---

## 2. Lisans, Telif ve Güvenlik Kuralları (Zorunlu)
1. **MIT Yalnızca Koda Uygulanır:** `LICENSE` (MIT) yalnızca Python/JS scriptlerini ve `SKILL.md` dosyalarını kapsar; görsel varlıklara otomatik uygulanmaz.
2. **Başka Oyunların Görselleri Kopyalanamaz:** Intelfy API'nin döndürdüğü Roblox thumbnail ve ikonları ilgili oyun geliştiricilerine aittir; yalnızca analiz/öğrenme içindir — **asla üretim varlığı veya img2img girdisi yapılamaz**.
3. **Intelfy UI Paketleri:** `public-packs.zip` içindeki vektörler Intelfy'nin bağımsız tasarımlarıdır; Idle Kingdoms kendi özgün **Crownwood** görsellerini üretir ve harici UI görsellerini kopyalamaz.
4. **Gizlilik & Maliyet:** Çevrimdışı analiz için `--bundled` veya `INTELFY_UI_SEARCH_CONTEXT=0` kullanın; ücretli Gemini API (`generate_images.py`) kullanıcı açık onayı olmadan çalıştırılmaz.
