# V0.5 — Kabul kriterleri ve doğrulama matrisi

**Durum:** Test planı. Henüz hiçbir yeni kriter yürütülmedi. O = offline/static/fixture veya analitik test; S = Studio canlı; DS = izole gerçek DataStore; M = iki+ istemci/sunucu; UI = manuel/mobil. O uygun aşamada çalıştırılabilir; S/DS/M/UI kullanıcı onayına kadar bekler. Test kimlikleri bu pakete özgüdür.

| ID | Mekanik / faz | Kabul koşulu | Ortam |
|---|---|---|---|
| A01 | R1–R2 / bütün | Baseline korunur; gerçek require grafiği ve API; modülerleşme dış davranış değiştirmez; Rojo, duplicate ve cycle taraması | O,S |
| A02 | R3 / M02 | Eski kayıt 1–7 ve G9.4 fixture yeni şemaya idempotent dönüşür; bilinmeyen içerik ve koleksiyon kaybolmaz | O,DS |
| A03 | R3 / M02 | Aynı oyuncu eşzamanlı oturum, stale write ve eski session emirleri reddedilir; unknown commit yetkili reconciliation | O,DS,M |
| A04 | R3 / ödül | Crash öncesi/sonrası, timeout, tekrar rewardId: çift ödül yok, teslim durumu izlenebilir; F05 için kanıt | O,DS |
| A05 | R4 / M01 | Age artık unlock belirlemez; Merge tavanı, Kale ve içerik kilitleri tutarlı; forged unlock reddi | O,S |
| A06 | R4 / M02 | Merge tavan/bedel/onay/session/aktif savaş kontrolü; ücret bir kez; Merge +1; normal kaynak sıfır, iki işçi, sıfır asker | O,S,DS |
| A07 | R4 / M02 | Bütün onaylı korunan alanlar ve inşa işi aynen kalır; eğitim kuyruğu gider, stale NPC emirleri etkisiz | O,S,DS |
| A08 | R4/R11/R13 | Merge aynı dünyada dış kamp/toprak/Hisar korur; 10 dk koruma, yeni fetih kısıtı; aktif raid/encounter Merge engeli | O,S,M |
| A09 | R5 / M06 | 6 kaynak, IronOre yeni akış yok; çok kaynaklı harcama atomik; negatif/NaN/inf/forged miktar reddi | O,S |
| A10 | R5 / M06 | Her kaynak ayrı cap, Altın/Shard dahil; normal üretim taşması yok olur; özel ödül taşması pending, claim idempotent | O,S,DS |
| A11 | R5 / M07 | Offline 4h %50 / 8h %75, dış kamp yok, tüm erişilebilir normal kaynak, kapasite, tekrar girişte çift kazanç yok | O,DS |
| A12 | R5/R17 | Gıda sıfırda %25 yavaşlama, gıda üretimi hariç; offline iksir etki/süre yok, ekonomik pass dahil | O,S,DS |
| A13 | R5–7 | Sıfır kaynak ve iki işçiyle ilerleme mümkün; Merge ve Shard ücretleri erişilebilir cap altında | O,S |
| A14 | R6 / M04 | İnşa slot/alan/para rezervi; aynı iş iki kez tamamlanmaz; birden fazla işçi hızlandırır, çift görev yok | O,S,DS |
| A15 | R6 / M04 | İnşaat offline ve Merge sonrası korunan kalan iş; yol/çıkış/iptal hatalarında güvenli sonuç | O,S,DS |
| A16 | R7 / M03 | 12×12→20×20 erişim ve ücret; yerel bina koordinatı korunur; çakışma, sınır ve korunan yol reddi | O,S,M |
| A17 | R7 / M05 | Sınıf bazlı kapasite, bina worker slot, geçerli görev; kapasite azalınca mevcut NPC korunur/yeni eğitim yok | O,S |
| A18 | R7 / M05 | Merge görev şablonu korunur, iki işçi ve yeni NPC boş kayıtlı görevi doldurur; başka dünya hedefi sahte atama yapmaz | O,S,DS |
| A19 | R7 / M03 | G9.3 yıkım/taşıma/terhis yeni job ve cap kurallarına uyum; Keep korunur, stale request reddi | O,S |
| A20 | R8 / M08 | 6 rarity, bütün kategoriler stage1–4; ırk kopyası stage, diğer kopya Shard, stage4 ırk Shard | O,S |
| A21 | R8 / M08 | Shard upgrade bir kez bedel, cap4, sahiplik/erişim; ırk ücretsiz safe swap, Kral bağımsız; Keep bonus çift uygulanmaz | O,S,DS |
| A22 | R8/R18 | Set tamamlama kozmetik/bonus bir kez; Merge sonrası koru; Mythic kontrolsüz güç artışı yok (denge kanıtı) | O,S |
| A23 | R9 / M12 | Bonus pipeline context allowlist; Arena sadece base+variant+stage; kalıcı cap, geçici ayrı, ücretsiz heal yok | O,S |
| A24 | R10 / M10 | 8 oyuncu, rastgele ayrı rezerv, yakın kaynak, 20×20 alan, yollar ve erişilebilir merkez; aynı seed tekrarlanabilir | O,S,M |
| A25 | R10 / M10 | Her 10 dk uygun %20, 60sn uyarı, 30sn occupancy, protected/fethedilen/binalı chunk değişmez | O,S,M |
| A26 | R10 / M10 | Generation değişimi eski hedef, yol ve hasarı geçersiz kılar; sis son bilinen/aktif görüş; erişim sızıntısı yok | O,S,M |
| A27 | R11 / M11 | Eşzamanlı fetih tek sahip; kapasite, tarafsız ortak/özel kaynak; dış bina izni | O,S,M |
| A28 | R11 / M11 | Haydut kazanırsa toprak kaybı; muhafız yokluğu otomatik kayıp değil; dış job/kapasite temizliği | O,S,M |
| A29 | R11 / M11 | Aynı sunucu 5dk rejoin, 5dk sonrası kayıp, farklı sunucu yalnız kalıcı köy; çift kaynak üretimi yok | O,S,DS,M |
| A30 | R12 / M12 | Doğru üç karşı sınıf +%25; büyücü splash, LoS, context, cooldown, tek timer/reward | O,S |
| A31 | R12 / M12 | 4 formasyon, birden fazla grup, muhafız ayrı; Stop/Hold/Return çalışır; ölü/stale birim komut alamaz | O,S |
| A32 | R12 / M05 | Açık dünyada asker ölümü gerçek; koleksiyon kalır; otomatik yenileme opt-in/ücret/cap; çift eğitim yok | O,S,DS |
| A33 | R13 / M14 | Sur bütün olarak yükselir, genişlemeyle taşınır, kapı izinleri, hasar/onarım; ana köy yıkılmaz | O,S |
| A34 | R13 / M14 | Raid 30sn, geri çekilme, otomatik savunma; sınırlı kaynak ve gerçek asker kaybı; no offline new raid | O,S,M |
| A35 | R13 / M14 | Merge koruma süresi yeniden girişte çoğalmaz; aktif savaş kaçışı ve tekrarlı raid ödülü yok | O,S,DS |
| A36 | R14 / M13 | Aura yakın kendi birimleri, cooldown/menzil; Kral ölümünde kayıp yok, ordu devam; dungeon ölüm başarısız | O,S |
| A37 | R14 / M13 | XP aktif katkı; GS 3 bileşen, temp ayrı; kaynak/unused item skor şişirmez | O,S |
| A38 | R15 / M15 | Hisar 30dk, en yüksek geçerli katkı, last-hit avantajı yok; Taç ekonomi/kozmetik, Merge korur | O,S,M |
| A39 | R15 / M15 | Boss her 10dk RNG+garanti, ölçekleme kontrollü, unique spawn; katkı/overkill/ek ödül ve dedup | O,S,M,DS |
| A40 | R15/R19 | Ücretli hasar Hisar/düello/Arena hariç, boss cap; hiçbir oyuncu başkasının toprağına PvP saldırısı yapamaz | O,S,M |
| A41 | R16 / M17 | 10 kat, 5 mini/10 ana boss, sırayla açılır, sabit zorluk, ücretsiz sınırsız deneme | O,S |
| A42 | R16 / M17 | Geçici asker kopyası, dünya görevi aynı anda yok, köy çalışır; gerçek asker kaybı/çoğalma yok | O,S |
| A43 | R16 / M17 | FirstClear yüksek bir kez, tekrar azaltılmış, sweep günlük limit ve yalnız tamamlanmış kat, Merge kalıcılığı | O,S,DS |
| A44 | R17 / M18 | Saatlik fiyat server epoch, sınırlı arbitraj, değişen fiyat/replay/forged miktar reddi | O,S |
| A45 | R17 / M18 | 5dk ortak liste kişisel kota, premium yenileme sadece satın alan, sunucu değiştirme kota istismarı yok | O,S,M,DS |
| A46 | R17 / M18 | Özel bina işçisiz üretim, Kale+Skill Tree limit, Merge korur; cap/bedel/yerleştirme doğru | O,S,DS |
| A47 | R17 / M09 | Ayrı çark/pity, hak ve bedel bir kez, odds toplamı, günlük Kraliyet 1 + kazanımlar; stage sonuçları geçerli | O,S,DS |
| A48 | R17 / M19 | İksir 10dk online, aynı kategoride max, farklılar birlikte; offline durur; pass etkisi policy/context uyumlu | O,S,DS |
| A49 | R18 / M20 | Günlük 7 döngü skip korur; Anıt aşamalı/kalıcı; tekrar ödül yok | O,S,DS |
| A50 | R18 / M20 | Kalıcı/haftalık global skorlar ve Dungeon kat/süre/hafta; haftalık ödül bir kez, kozmetik/unvan/çark/sınırlı Shard | O,DS,M |
| A51 | R19 / M16 | Immutable mode, iki bayrak, 1–8/puan referansı, sahiplik/stage, 2 onay, gizli hazırlık; normal düello geriye uyum | O,S,M |
| A52 | R19 / M16 | Arena gerçek ordu gerektirmez; normalize stat/bağlam, gerçek kayıp/ekonomi yok; forfeit ve teknik iptal ayrımı | O,S,M |
| A53 | R19 / M16 | Mod-kapsamlı istatistik bir kez, Merge/rejoin koru; crash kalıcılığı F05; puan/sınıf/stage dengesi | O,S,DS,M |
| A54 | R20 / B1–5 | Ücretsiz vs paid ilerleme, RNG dağılımı, 8 oyuncu yükü, tick/CPU/RAM/network/pathfinding ve DataStore budget raporu | O,S,M,DS |
| A55 | R21 / M21 | Mobil Basit/Komutan, 5 sekme, joystick ve hedef, erişim kilidi/getiri/kapasite/odds gerçek; PC komutları | UI,S |
| A56 | R22 | Irk/stage görünümü işlevsel kimliği değiştirmez; model/animasyon/VFX performans kabulü | UI,S |
| A57 | R23 / M19 | PolicyService, ücretli RNG exact odds, ücretsiz hak, receipt retry/duplicate/crash, bekleyen ödül, ödeme teslimatı | O,DS,S |
| A58 | R23 | F05 ve premium ekonomi testleri geçmeden ürün kapalı; üretim bayrakları kullanıcı onayına kadar kapalı; rollback provası | O,DS,S |

## R20 öncesi raporlama ve bloklayıcılar
- R1 gerçek dosya/test eşlemesi ekler. Her ID için test dosyası/komut, fixture seed, sonuç, commit ve ortam yazılır. `NotRun` ile `Pass` ayrılır. O testi S yerine geçmez.
- P0/P1: veri kaybı, çift ücret/ödül, session çakışması, paid receipt kaybı, cross-world mutasyon, softlock, erişim bypass, savaş izolasyon hatası. Kapatılmadan ilgili özellik üretime açılmaz. P2/P3 açık riskleri kullanıcı kararıyla izlenir.
- Test backlog eski V0.3 kanıtlarıyla korunur; değişen davranış için önceki PASS artık V0.5 PASS değildir. Studio Play izin verilmediği sürece tüm canlı maddeler `RuntimeVerificationPending`.

---

## R20 FINAL — Ortam Bazlı Kabul Durum Özeti (`A01–A54`, 2026-12-14)

| Aralık | Kapsam | OfflineVerified | Studio (`MemoryTest`) | Multiplayer (2P/8P) | RealDataStore (`IsolatedDataStoreTest`) | ProdGate |
| --- | --- | --- | --- | --- | --- | --- |
| `A01–A04` | R3 Persistence, Schema v8, Migration, DurableSettlement, Fencing & Rejoin | **PASS** | `NotRun` | `NotRun` | `NotRun` | `ProductionActivationBlocked` |
| `A05–A08` | R4 Kale İlerlemesi, Age Kaldırma, Kalıcı Merge | **PASS** | `NotRun` | `NotRun` | `NotRun` | `ProductionActivationBlocked` |
| `A09–A13` | R5 6-Kaynak Ekonomi, Depo, Pending Overflow, Offline & Gıda Etkisi | **PASS** | `NotRun` | `NotRun` | `NotRun` | `ProductionActivationBlocked` |
| `A14–A15` | R6 Süreli İnşaat, İşçi Hızlandırma, Offline Tamamlama | **PASS** | `NotRun` | `NotRun` | `NotRun` | `ProductionActivationBlocked` |
| `A16–A19` | R7 12×12→20×20 Genişleme, Kapasite, NPC Eğitim & Görev Şablonları | **PASS** | `NotRun` | `NotRun` | `NotRun` | `ProductionActivationBlocked` |
| `A20–A32` | R8–R12 Koleksiyon, Modifiers, Dinamik Dünya/A*/Fog, Fetih, Ordu/Savaş | **PASS** | `NotRun` | `NotRun` | `NotRun` | `ProductionActivationBlocked` |
| `A33–A53` | R13–R19 Savunma/Raid, Kral/GS, Boss/Hisar, Dungeon, Pazar/Çark/İksir, Meta, Arena | **PASS** | `NotRun` | `NotRun` | `NotRun` | `ProductionActivationBlocked` |
| `A54` | R20-B/C/D Bütünleşik Runtime Güvenlik, 8P İzolasyon, v7→v8→TD01 Round-Trip | **PASS** | `NotRun` | `NotRun` | `NotRun` | `ProductionActivationBlocked` |

> **Kanıt Ayrımı:** `OfflineVerified = PASS` yalnızca deterministik Lune VM + bellek adaptörü testlerini (`1355/1355` assertion) ve statik/Rojo derlemesini kanıtlar; canlı Roblox Studio Play, `workspace:Raycast`, çok oyunculu ağ/FPS ve gerçek DataStore testleri `NotRun` / `RuntimeVerificationPending` olarak korunur. Detaylar: [R20_FINAL_ACCEPTANCE_REPORT.md](R20_FINAL_ACCEPTANCE_REPORT.md).
