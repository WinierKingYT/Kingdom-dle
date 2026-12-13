# V0.5 — Kapsam dışı, ertelenen ve açık kararlar

**Durum:** Bu liste kapsamı korur. Açık bir parametre otomatik olarak onaylı varsayılan değildir. R1'de ilgili aşamaya bağlanır ve uygulamadan önce karar istenir.

## 1. Reddedilmiş / ilk sürüm dışı

| Konu | Durum |
|---|---|
| NPC meslek ve yorulma | Reddedildi |
| Genel boş işçi otomatik iş arama | Reddedildi; yalnız kayıtlı görev doldurma onaylı |
| Ordu gıda bakım maliyeti | Reddedildi |
| Bina komşuluk bonusu | Reddedildi |
| Tarla tohumu ve bina mutasyonu | Reddedildi |
| Seferler | Reddedildi (Revision Notes) |
| Ayrı ekipman güçlendirme / enchant / gem | Reddedildi; dört çağ yeterli |
| Eski Age ve IronOre eritme | V0.5'te kaldırılacak, migrasyon korumasıyla |
| Açık dünya oyuncu PvP / köy ve toprak saldırısı | İlk sürüm dışı |
| Pet kasası | İlk sürüm sonrası |
| Dereceli Arena ligleri/global matchmaking | Sonraya; davetli Arena korunur |
| Merge 4+, yeni sınıflar | Sonraya; mevcut dört sınıf |
| Dungeon kat 11–50+ | Sonraya; genişletilebilir 10 kat |
| Yeni kaynak türleri/kereste/kristal para birimi | İlk sürüm kapsamına alınmadı; ayrıca onay gerekir |
| G9.5 ve eski V0.3 kapsamlı QA | Ertelendi, test backlog korunur |
| Nihai UI/mobil, görsel/model, animasyon, VFX/ses | R21–R22; ayrıca kullanıcı onayı |
| Premium ürünlerin fiilen satışa açılması | R23 güvenlik, politika, denge ve kullanıcı onayı sonrası |

## 2. Açık mekanik kararlar ve denge parametreleri

| ID | Konu | Netleştirilecek | Hedef aşama |
|---|---|---|---|
| U01 | Kale/Merge | M0–M3 tavanı, gereksinim ve Altın bedeli, her seviye getiri | R4 |
| U02 | Eski kayıt | **Onaylandı (R3.1 — bkz. `MIGRATION_POLICY.md` #1–#8):** Age→Kale (`1→1,2→3,3→5`), Age 3 legacy demir entitlement, `IronOre` `3→1` `ceil`, `IronSmelter` + `SmeltingEfficiency`/`SmelterCapacity` tam iade, tüketilmiş/OutputPending 1× teslim, `Standard→İnsan / Economy→Cüce / Military→Ork` (stage 1), BattleTower 1:1 hedef (R16 doğrulaması açık) | R3.2 (uygulama) / R8 & R16 (doğrulama) |
| U03 | Merge | **Onaylandı (R3.1 — bkz. `MIGRATION_POLICY.md` #9–#12):** Bekleyen normal kaynak sıfırlanır (Shard/koleksiyon/paid/migrasyon tazminatı korunur), buff envanteri & aktif iksir kalan süre korunur, eğitim kuyruğu iadesiz sıfırlanır / inşaat korunur, görev refill önceliği `Gıda→Odun→Taş→Demir→Diğer` | R3–R4 (uygulama) |
| U04 | Depo | Her kaynak cap eğrisi, yıkım/kapasite düşüşü mevcut bakiye politikası, Shard cap | R5 |
| U05 | Ödül kuyruğu | **Onaylandı (R3.1 — bkz. `MIGRATION_POLICY.md` #13):** Normal özel ödüller 50 kota, süre aşımı yok, güvenli kısmi teslim; ücretli haklar normal kotadan ayrı ve kaybolmaz *(dayanıklı teslimat/yer ayırma motoru R3.3)* | R3.3–R5 (uygulama) |
| U06 | Offline | Gıda eşiğinin zaman hesabı, inşa tamamlanınca üretim artışı, NPC eğitimi offline; aura/Hisar hariç tutma | R5–6 |
| U07 | İnşa | Taban hız, sıfır işçi ilerlemesi, işçi katkı eğrisi, hız cap, slot sayısı, iptal iadesi | R6 |
| U08 | Köy | Genişleme eşiği/ücreti, kapasite/işçi/asker sınırı; inşa halindeki bina taşıma/yıkma | R7 |
| U09 | Koleksiyon | Irk listesi, diğer item ilk Shard unlock, çağ fiyatları/bonus eğrisi, set tamamlama ve Mythic uzmanlık | R8 |
| U10 | Özel bina | Fiziksel bina ile koleksiyon planı/çağı ilişkisi, Pazar binası gerekip gerekmediği | R8/R17 |
| U11 | Bonus | Kalıcı tavan değeri, toplama/çarpma sırası, aura/range ve temp buff cap | R9 |
| U12 | Dünya | Harita ölçüsü, chunk boyutu, doğuş adaleti, %20 yuvarlama ve sıra, node/respawn oranı, Streaming | R10 |
| U13 | Toprak | Her tür için uygunluk, savaş katkısı ve eşitlik, terk etme, kayıp job/iade ve görev şablonu davranışı | R11 |
| U14 | NPC cap | Overcap mevcut eğitim tamamlanması/iptal, aynı sınıf kapasite paylaşımı ve forward base | R7/R11 |
| U15 | Savaş | Stat, sayaç, grup limitleri, formasyon spacing, NPC bütçesi, yenileme fiyatı | R12 |
| U16 | Raid | Başlangıç koruma, sıklık/dalga/gece, kayıp tavanı, aktif raid disconnect sonucu | R13 |
| U17 | Kral/GS | XP eğrisi, özel yetenekler, aura değerleri, GS ağırlıkları, respawn süresi | R14 |
| U18 | Hisar | Eşitlik/boş tur, eski sahip yeni yarışa katılımı, Merge koruması sırasında mevcut Hisar savunması, Taç oranı | R15 |
| U19 | Boss | RNG/garanti eşiği, ölçekleme, minimum katkı, ödül ve birincilik, ücretli hasar cap/normalize katkı | R15 |
| U20 | Dungeon | Kat tipi, stat/tema, ödül tabloları, tekrar limitleri, sweep sayısı, buff rekor ayrımı | R16 |
| U21 | Çark | Gerçek item ağırlıkları, pity eşiği/reset, günlük hak reset, şans kapsamı, free/paid ledger, item pool | R17 |
| U22 | Pazar | Fiyat dalga/limit, kişisel stok scope, cross-server kota, special building stok ve fiyat | R17 |
| U23 | İksir | Aynı güç süre uzatma/yenileme, farklı güç sona erince fallback, ücretsiz/ücretli buff bağlamı | R17 |
| U24 | Anıt/günlük | Aşama, yıkım sonrası bonus, günlük/haftalık UTC veya başka gün sınırı, ödül | R18 |
| U25 | Sıralama | Kesin kalıcı/haftalık metrikler, beraberlik, reset, alt hesap ve duel farm önlemi | R18 |
| U26 | Arena | 100p/8 birim referans, çağ ve rarity maliyeti, fight sim ve stat kalıcılığı | R19 |
| U27 | Premium | Ürün bazında gerçek güncel Roblox politikası, fiyat, makbuz, ücretli stok ve luck, yaklaşık 2x denge | R23 |

## 3. Tarihsel notlardan gelen, kapsamı ayrıca netleştirilecek fikirler
- Kral'a özel haftalık boss avı (Revision Notes §5): genel dünya bossu/Dungeon ile aynı içerik olup olmayacağı belli değil; ayrı sistem kendiliğinden açılmasın.
- Gece-gündüz ve geceleri artan raid ihtimali (§16): görsel döngü ile oyun kuralının kapsamı R13'te netleştirilsin.
- Eğitim/tutorial, günlük görevler, köy ziyareti, ortak raid savunması, daha geniş sosyal ve sezon etkinlikleri: V0.4'te sonraya; temel onboarding R21 dışında yeni mekanik açılmaz.
- Taç/aksesuar ekipman yuvaları, ikmal noktası, ilave boss ırkları ve dungeon temaları sohbet örnekleridir; onaylı ilk sürüm içerik listesi değildir.
- 100 puanlı Arena ve 50 seviyeli Kral V0.3 başlangıç referansıdır. Yeni denge sonucu kesin değer belirlenir.
