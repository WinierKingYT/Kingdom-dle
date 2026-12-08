# V0.5 — Aşamalı teknik revizyon yol haritası

**Durum:** Uygulama önerisi; kaynak kodu değişikliği için kullanıcı onayı gerekir. R0.1–R0.10 tasarım onaylı. V0.3 checkpoint `24797e1`, freeze doküman commit'i `7212bc7` raporlanmıştır. G9.5 ve eski kapsamlı QA ertelenmiştir.

## Çalışma politikası

- Önce R1 salt okunur denetim. R1 çıktıları kabul edilmeden R2 başlatılmaz. Her aşamanın alt görevleri gerçek kod ve bağımlılıklara göre hazırlanır; tek büyük rewrite yok.
- Öneri: V0.5 için ayrı geliştirme dalı, baseline tag değişmez; mevcut `main` ve üretim güvenlik bayrakları korunur. Dal adı ve merge stratejisi onaylanacak.
- Her alt görev: kapsam, ilgili karar ID'leri, mevcut dosyalar, testler, geri dönüş noktası, commit. Kaynak kodu değiştiğinde Rojo build, statik duplicate/require/Remote taraması ve uygun offline testler; denge/performans analizi devam eder. Rojo build canlı Luau testi değildir.
- Studio Play, gerçek iki istemci, gerçek DataStore giriş/çıkış, manuel UI, mobil ve görsel geliştirme kullanıcı izin verene kadar ertelenir. Testleri hazırla ve `TEST_BACKLOG.md` ile `RuntimeVerificationPending` kaydet. R20 Studio aşaması ancak bu politikanın açıkça değiştirilmesiyle başlar.
- Rapor: uygulandı / offline doğrulandı / runtime bekliyor / üretim erişimi kapalı. Test eksikliği başarı gibi raporlanmaz. F05 ve Arena kalıcılığı takip edilir.
- Veri şeması, güvenlik ve referans API'ler korunur; eski modların kapanması erişim bayrağıyla, veri silme değil. UI aşamasına kadar yalnız işlevsel minimum arayüz. Kullanıcı onayı olmadan varlık üretimi veya premium satış yok.

## R1–R23 ana plan

| Aşama | Bağımlılık | İş ve teslimat | Çıkış koşulu |
|---|---|---|---|
| R1 — Teknik denetim | Baseline | Gerçek kod envanteri, require/Remote/loop, şema, test backlog, Age/IronOre taraması; değişiklik etki matrisi ve açık kararlar | Kaynak kodu değişmeden kanıtlı dosya/hat eşleme; R2/R3 ayrıntılı plan |
| R2 — Modülerleştirme | R1 | Combat koordinatörü + soldier/guard/enemy/tower + tek attack resolver; HUD/Bootstrap küçük modüller; gerekirse PlayerState iç ayrımı | Dış API/Remote davranışı korunur, döngü yok, statik/fixture regresyon |
| R3 — Kalıcı krallık | R2 | stable kingdomId, kayıt şeması, session fence, migrasyon, reward ledger, F05 ve Arena kalıcılığı çözüm taslağı/uygulaması | Fixture idempotence, unknown/stale/retry; üretim veri yok |
| R4 — Kale ve Merge | R3 | ortak access/cap resolver, Age kaldırma, Merge kısmi reset, iki işçi, görev/queue sözleşmesi | Atomik reset ve korunan alanlar; eski Age kapıları kalmaz |
| R5 — Ekonomi | R3–4 | altı kaynak, IronOre kaldırma migrasyonu, ayrı cap, taşma/pending, offline/gıda | Sıfırdan toparlanma, cap ve offline idempotence |
| R6 — İnşaat | R4–5 | ortak job lifecycle, ücret/rezerv, işçi hız katkısı, slot, offline ve Merge | Çifte ücret/iş yok, Merge inşa korur |
| R7 — Köy yönetimi | R6 | yerel grid, genişleme, sınıf cap, görev şablonları, eğitim ve yıkım/taşıma | 12→20 yerleşim korunur, overcap ve otomatik refill |
| R8 — Irk ve koleksiyon | R3–5 | altı nadirlik, dört çağ, Keep mapping, Shard, set bonusu | Owned/stage güvenliği, kopya politikası, no-loss mapping |
| R9 — Ortak bonus | R5–8 | merkezi Modifier pipeline, context filtresi, tavan ve kalıcı/temporary ayrımı | Tek hesaplama, çift buff yok, normalize arena |
| R10 — Dinamik dünya | R7, R9 | 8 oyuncu, rezerv, chunk gen, 10 dk, %20, sis ve nav | Korunan alan değişmez, erişilebilir harita, stale target iptal |
| R11 — Toprak ve dış bina | R10, R7 | sahiplik, kaynak izinleri, dış kamp/kule/kışla, 5 dk rejoin | Tek owner, no cross-server double production, Merge korur |
| R12 — Savaş ve ordu | R9–11 | sınıf counter, formasyon, grup, gerçek ölüm, otomatik eğitim | Combat context, +%25, grup/muhafız izolasyonu |
| R13 — Savunma/raid | R11–12 | sur/kapı, NPC raid, 30 sn, koruma ve sonuç | Ana köy korunur, no offline new raid, 10 dk Merge |
| R14 — Kral ve GS | R9, R12 | aura, özel yetenek, XP, alt GS | Yakın kendi birimi, ölüm ve bağlam ayrımı |
| R15 — Dünya rekabeti | R10–14 | Hisar 30 dk, boss RNG/garanti, katkı, Taç, etkinlik | No last-hit steal, ödül dedup, paid cap |
| R16 — Dungeon | R12, R14, R3 | tek 10 kat merdiveni, kopyalar, XP, ilk/tekrar/sweep | Gerçek kayıp yok, firstClear idempotent, Merge engeli |
| R17 — Pazar/çark/buff | R5, R8–9 | saatlik trade, 5 dk stok, iki çark/pity, iksir, özel bina | Fiyat/kota/replay, luck odds, offline buff yok |
| R18 — Uzun vadeli | R15–17 | Anıt, set/başarım, 7 gün, global/haftalık skorlar | Tek ödül, merge kalıcılığı, sıralama istismar denetimi |
| R19 — Arena | R8–9, R12, R18 | çağ puanı, sınıf dengesi, mode/istatistik entegrasyonu | Offline denge ve sözleşme, runtime bekler |
| R20 — Bütünleşik QA | R3–19 | kullanıcı onayı sonrası Studio, DataStore, iki oyuncu, RNG, perf, denge | P0/P1 blocker yok; gerçek test kanıtı ve açık risk kararı |
| R21 — UI ve mobil | R20 + kullanıcı onayı | 5 sekme, joystick, komutan, onboarding, cihaz kullanılabilirliği | Manuel ve mobil test; minimum UI değil son deneyim |
| R22 — Görsel | R21 + kullanıcı onayı | ortak stil, ırk/stage modelleri, animasyon, VFX, ses | Var olan işlevler değişmeden görsel/performans kabulü |
| R23 — Gelir ve yayın | R20–22 | policy, receipt, ürün tablosu, fiyat, yayın güvenliği, canary/rollback | Güvenli kayıt, gerçek ekonomi ve uygunluk testleri, kullanıcı onayı |

### Erken sözleşme bağımlılıkları
R3–R8 sırasında kapasite, görev ve koleksiyon veri şekli geçici adaptörlerle kurulabilir; R9'da tek Modifier API'ye bağlanır. R3'teki hedef şema R6/R7 job ve assignment ihtiyaçlarını baştan kapsamalı; aksi halde gereksiz şema churn oluşur. R4'te Merge dış sahiplik adapter'ı, R11'e kadar mevcut dünya üzerinde davranış korur; yeni dünya gelmeden bütün son işlevleri tamamlanmış sayılmaz. R13 koruması R4'teki Merge timestamp sözleşmesini kullanır. R17 buff kaynak etiketleri R9 tasarımında, premium receipt R3'te tasarlanır, satış R23'e kadar kapalıdır. Bu bağımlılıklar R1'de gerçek kodla doğrulanır.

## R1 ayrıntılı ilk görev — ajan için

1. `git status`, HEAD, baseline tag/commit ve remote doğrula. Eski dokümanlar ve testleri koru. V0.5 dosyaları ile isim çakışmasını tespit et; entegrasyon diff öner, otomatik üzerine yazma.
2. `src/` altındaki gerçek dosyaları, işlevleri, require grafiğini, server lifecycle/cleanup, Remote kayıt ve doğrulayıcıları, task/tick döngülerini tara. Satır aralığı/commit kanıtı ver.
3. Mevcut her mekanik için `Keep / Adapt / Replace / Retire / New` matrisi oluştur; R0 karar ID ve M01–M21 sözleşme bağlantısı. Kaldırılacak Age ve IronOre etkilerinin bütün çağrılarını listele.
4. PlayerStateService/WorldSessionService/MergeService: kayıt şeması, migrasyon, session locks, transitions, F05, reward receipts ve Arena stats. V0.5 reset/koruma/kuşak planına etki analizi.
5. Combat/HUD/Bootstrap için modülerleştirme sınırları; public API değişmeden nasıl bölüneceğini, hangi testlerin korunacağını göster. Dosya satır sayısı tek başına gerekçe değildir.
6. R2–R3 için küçük alt görev planı, kabul testleri, rollback ve blocker kararları. Denge örneklerini nihai parametre olarak kullanma. Mevcut testleri çalıştırılabilir/offline vs runtime pending ayır.
7. Sonuç: `R1_CODE_AUDIT.md`, `V05_CHANGE_MATRIX.md`, `V05_ACTUAL_DEPENDENCY_MAP.md`, `R2_R3_IMPLEMENTATION_PLAN.md` önerileri. Kullanıcının onayı olmadan src değişikliği, Studio Play veya premium satış yok. Görev bitince dur.
