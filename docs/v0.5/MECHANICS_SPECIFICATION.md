# V0.5 — Mekanik sözleşmeleri

**Durum:** Onaylı tasarımın uygulamaya dönük taslağı. Aşağıda `P:` ile başlayan davranışlar önerilen teknik çözüm; kesin sayısal parametreler `BALANCE_PLAN.md`, açık kararlar `DEFERRED_FEATURES.md`. Karar referansları `DESIGN_DECISIONS.md` içindedir. Her istemci emri sunucuda doğrulanır; istemci kaynak, süre, hasar, RNG sonucu veya sahiplik belirleyemez.

## M01 — İlerleme ve erişim (R01, R02)
- Girdi: Merge, Kale seviyesi, Skill Tree, içerik kimliği. Çıktı: izin, kilit nedeni, maliyet, tavan ve sonraki hedef.
- Eski medeniyet `age` alanı yeni oyun erişiminde kullanılmaz. `collectionStage` 1–4 farklı kavramdır. Erişim tablosu sınıflar, bina türleri, beceriler, Demir, karşılaşmalar ve RNG içeriklerinde ortak kullanılır.
- Kale yükseltmesi kendi ön koşullarına, Merge tavanına ve inşaat slotuna bağlıdır. Diğer binalar Kale seviyesini geçemez. Kale kaybedilemez/yıkılamaz.
- P: Mevcut koşulların her biri veri tablosunda tanımlanır. İstemcinin gösterdiği koşullar sunucunun aynı değerlendirmesinden üretilir. Eski Age kontrolünün kalıntıları taranır.

## M02 — Merge işlemi (R01, R03-01, R07-10, R10-01/02/09/11)
1. Önizleme mevcut Merge/Kale, gerekli Altın, korunan ve sıfırlanan alanlar; kullanıcı onayı.
2. Sunucuda geçerli session, beklenen krallık/nesil, talep kimliği, tavan, bedel ve aktif karşılaşma/raid/fetih kontrolü.
3. P: Oyuncu mutasyonlarını dondur; üretim ve inşaatı o ana kadar işle; dünya sahipliklerini ve ödül teslimatlarını mutabık hale getir. Tek güvenli commit ile Altın ücreti + normal kaynak sıfırlama + Merge +1 + NPC reset + 2 işçi + korunacak kayıtlar. Ücret iki kez tahsil edilmez.
4. Eğitim kuyrukları silinir; inşaat işleri, binalar, yerel koordinat, Skill Tree, Shard, koleksiyon, XP, Dungeon, pity, Anıt korunur. Dış dünya sahipliklerinin değiştirilmemesi esastır.
5. NPC neslini artır, eski emir/target/workerId referanslarını geçersiz kıl. Görev şablonlarından iki işçiyi uygun boş slotlara ata; sonraki yeni NPC'ler aynı kurala göre atanır.
6. 10 dk NPC raid koruması ve yeni fetih kısıtı; hisar mülkiyeti düşmez. P: Koruma tekrar girişle yeniden başlamaz; aktif karşılaşmalarla kaçış sağlanmaz.
7. P: `Committed / DefinitiveFailure / Unknown` ayrımı. Belirsiz commit'te oyuncu donmuş kalır, aynı operationId ile yetkili kaydı sorgular. Commit sonrası model üretimi başarısızsa kalıcı kayıttan yeniden oluştur, eski kayda dönme.
- Açık: Bekleyen normal kaynak ödüllerinin Merge politikası, aktif iksir ve eğitim maliyet iadesi, görev önceliği ve koruma süresi içinde mevcut Hisar savunma yarışına katılım. Varsayım yapıp uygulama.

## M03 — Köy tahsisi, bina yerleşimi ve genişleme (R02, R05)
- Rastgele kullanılabilir doğuş noktası, 20×20 rezerv. Kaydedilen bina koordinatları köyün yerel uzayındadır; farklı dünya konumlarına dönüştürülür. Başlangıç 12×12; genişleme açılan kademe ve kaynak ödemesiyle olur.
- P: Sabit merkez referansı, hücre dönüşümü, benzersiz binaId. Alan sınırı/çakışma/ana yol/kapı/korunan alan/işlem nesli doğrulanır. Genişleme var olan binaların koordinatını değiştirmez.
- Bina türü, yerleşim, seviye, varyant ve sahiplik kayıtlanır. Bina sınırı Kale + Skill Tree; yapı yükseltmesi Kale tavanı altında. G9.3 taşıma/yıkma korunur. Kale taşınamaz/yıkılamaz (eski koruma); P: aktif inşaat veya eğitim işi olan bina taşıma/yıkma öncesi açık güvenli politika. Kapasite kaybı NPC'yi silmez, yeni eğitim engellenir.

## M04 — İnşaat kuyruğu (R02, R10-02)
- Durumlar önerisi: `Queued → Building → Completed`, `Cancelled`, hata halinde `Recoverable`; yükseltmede eski bina seviyesi tamamlanana kadar korunur. Bir slot başlangıç, Merge veya Robux ek slot.
- P: Kaynak maliyeti iş başlangıcında bir kez rezerve/harcanır, kaplanan alan iş tamamlanana kadar rezerve edilir. `jobId`, `buildingId`, hedef seviye, kalan iş, atanmış işçi şablonu, zaman damgası kaydedilir.
- Daha çok atanmış inşaat işçisi daha hızlı ilerleme. Aynı işçi aynı anda kaynak ve inşaat yapamaz. P: İş miktarı taban süre × taban hız, ilerleme geçen zaman × hesaplanan hız; hız değişiminden önce eski ilerleme işlenir. Yol bulma hatası zamanı sonsuza dek kilitlemez.
- Çevrimdışı ilerleme tasarım niyetidir; P: çıkışta doğrulanmış inşaat hızı ile sınırlı hesap; Merge sırasında işçiler silindiğinde hız tekrar hesaplanır, işin kalan kısmı korunur. Sıfır işçi taban hızı/iptal iadesi/azami hız açık.
- Aynı işin ikinci kez tamamlanması, yeniden kaynak kesilmesi veya aynı slotun eşzamanlı kullanımı engellenir.

## M05 — İşçiler, atamalar ve eğitim (R02, R06, R10)
- Ev kapasitesi işçiyi, askeri bina kendi sınıf kapasitesini belirler. Üretim binası slot, toplama/taşıma bonusu sağlar. Bina başına işçi ataması; görev şablonu kalıcı, gerçek NPC kimliği geçici.
- P: `desiredAssignment` (rol, hedef bina/ordu grup kimliği, sınıf/varyant tercihi, hedef sayı) ile `actualAssignment` ayrı. Görev doldurma Merge sonrası veya yeni eğitimle; başka sunucuya taşınmayan dış bina hedefi çözümsüz kalır ve güvenli askıya alınır, yanlış hedefe atanmaz.
- İşçi durumu: idle, moving, gathering, carrying, delivering, building, retreating; mevcut yol iptal nesli korunur. Gıda sıfırsa çalışma hızı 0.75, gıda üretimi istisna. Depo taşması normal üretimde yok olur; yük birden çok teslim edilmez.
- Eğitim P: istek → erişim/kaynak/kapasite (yaşayan + rezervli eğitim) → bir kez harcama → süre → NPC yaratma. Varyant sahipliği ve çağı sunucudan. Kapasite azalınca NPC korunur, yeni işler engellenir; devam eden eğitimin bitişteki davranışı açık. Terhis/ölüm/iş iptali sınıf ve görev kaydını tutarlı günceller.
- Otomatik yenileme isteğe bağlıdır; kaynak yetersizse bekler; sonsuz ücretsiz NPC veya tekrar eden ücret yok. Merge reseti otomatik yenilemeyi tetikleyerek tüm eski orduyu ücretsiz geri getirmemeli.

## M06 — Ekonomi ve kapasite (R03, R10-04)
- Normal cüzdan: W/S/F/G/Iron; Shard ayrı kalıcı bakiye ama kapasiteye tabi. Tüm miktarlar sonlu, negatif olmayan, tanımlı yuvarlama kurallı. `IronOre` yeni kazanımda yok.
- P: Tek ledger API `TrySpend`, `GrantProduction`, `GrantReward`, `TryTrade`, `ClaimPending`, `GetCapacity`. Çok kaynaklı işlem ya tamamen geçerli ya hiç; kaynak ve ödül transferinin sahibi açık. Normal üretimde `accepted=min(amount, max(0, cap-balance))`; fark silinir. Depo küçülürse eski bakiye silinmemesi önerilir; yeni kazanç dolu sayılır, harcama serbest. Yıkım ve Shard kapasite politikası onay gerektirir.
- Özel ödül (boss/Dungeon/çark/haftalık vb.) taşması bekleyen ödül kaydına girer. P: tekil rewardId, kalan tutar, kaynak, durum, makbuz bağı; kısmi teslim mümkündür, aynı miktar tekrar verilmez. Ücretli hak asla sessizce kaybolmaz. Sınırsız alternatif depoyu önlemek için ücretsiz ödüllerde bekleyen kota ve yeni ödül üretme ön kontrolü; kotası dolu ücretli işlem güvenli teslimata alınır. Kesin limit/son kullanma/claim politikası açık.
- Merge ücretinin ve Shard maliyetinin erişilebilir depo tavanı altında kalması kabul şartı. Sıfır kaynak + iki işçi başlangıcında ücretsiz temel toplama imkanı.

## M07 — Çevrimdışı üretim ve zaman (R03, R09, R10)
- `elapsed=min(max(now-lastAccountedAt,0), capSeconds)`; cap 4 saat, Skill Tree 8; verim %50→%75. Yalnız ana köyde geçerli üretim ve pasif gelir, erişilebilir normal kaynaklar; Shard normal üretim değil. Dış kamp üretimi yok. Kapasiteye kadar teslim edilir.
- Ekonomik Game Pass dahil; süreli iksir etkisi ve süre tüketimi yok. P: Kralın konumsal aurası, Hisar ve sunucu dış dünya bonusları hariç. Çıkış üretim snapshot'ı doğrulanmış kayıt üzerinden; gerçek kaynak düğümlerini çevrimdışı eksiltme yok.
- P: Gıda etkisi, üretim ve tamamlanan inşaatlar için deterministik, zaman parçalı hesap veya açık sabit snapshot yaklaşımı; aynı geçmiş süre yeniden uygulanmaz. Tamamlanan işler/offline gelir ve `lastAccountedAt` tek atomik kayıt. Game Pass sahipliği belirsizse güvenli yeniden doğrulama. Çevrimdışı eğitim ve gıda eşiğinin hassas simülasyonu açık.

## M08 — Koleksiyon, ırk ve çağ (R04, R10-03/08)
- Katalog immutable itemId, category, rarity, enabled, minMerge, stageBonus, ownership ve görünüm referansı. Sahiplik `itemId → stage(1..4)`. Bilinmeyen eski kimlikler korunur, etkin kullanılmaz. Ücretsiz standartlar erişim koşuluna göre sağlanır.
- Irk kazanımı: yeni → 1; kopya, stage<4 → +1; stage4 → Shard. Diğer kategoriler yeni → 1; kopya → Shard. Diğer çağlar Shard ile gelişir. Irk da Shard ile açılır/yükselir. Dört çağ bütün kategorilerde; koleksiyon kaybı yok.
- P: Shard ile diğer varyantların garantili ilk edinimi mevcut sistemden korunması önerilir; fiyat ve erişim ayrı onay. Stage yükseltme sunucu kontrolü, bir kez bedel, üst sınır 4. Canlı NPC stat güncellemesi ücretsiz tam iyileşme üretmez.
- Tek aktif ırk; tek bağımsız Kral. Güvenli köyde ücretsiz ırk değişimi. Keep etkileri ırk ile çift uygulanmaz. Set ödülleri bir kez; katalog genişlediğinde eski set ödülünün geri alınmaması için set sürümü önerilir.

## M09 — RNG çarkları ve pity (R04, R09)
- Altın çarkı ve Kraliyet çarkı ayrı tablolar, ayrı pity. Günlük 1 Kraliyet hakkı + kazanılan haklar, koşullu premium. Free/paid hak kökeni P: ayrı ledger alanları. Sonuçlar ve geçerli ihtimaller oyuncunun erişimlerine, pity ve şansa göre hesaplanır.
- P: Ön kontrol (oturum, uygunluk, ücret/hak, bekleyen ödül kapasitesi, tablo sürümü), tek sunucu RNG sonucu, sahiplik/Shard/ödül/pity/hak bir atomik mutasyon, benzersiz işlemId. Tekrar istek aynı sonucu döndürür. Client seed veya sonuç belirlemez. Pity sadece ilgili çarkın geçerli çekilişiyle ilerler; reset eşiği ve garanti nadirliği açık.
- Açık: Mythic dağılım, şans etkisi, exact payout, hak yığılma sınırı, günlük reset saat dilimi. Ücretli çekiliş ve şans ürünü yayın öncesi resmi kurallarla doğrulanır; kısıtlanan kullanıcı ücretsiz haklarını kaybetmez.

## M10 — Dinamik dünya ve navigasyon (R05)
- Sunucu dünyaId, chunkId ve generation. Çevresel tip/kaynak/engel/düşman değişebilir. Sabit yollar, güvenli halkalar, 20×20 rezervler, Hisar ve fetihler korunur. 8 oyuncu.
- P: Her 10 dk uygun adayların %20'si (yuvarlama/adil sıra açık) seçilir; 60 sn uyarı; son 30 sn varlık ve sahiplik kontrolü yeniden yapılır. Varlık kilidi veya aktif savaş varsa ertele. Değişiklik batch ve navigation version artışı ile uygulanır. Eski generation taşıyan emir/target/reward iptal; yeni rota hesaplanır. Korunan alanlar veya giriş yolu kopmaz; aday üretim hatasında eski chunk kalır.
- Sis: görülmemiş / son bilinen / aktif görüş; aktif görüş dışındaki yenilenme bilgisi sızdırılmaz. Sunucu sahiplik ve etkileşim izinleri sisin istemci görünümünden bağımsız.
- P: Deterministik seed ve generation testleri, fiziksel NPC sayısı bütçesi, bölgesel indeksleme, StreamingEnabled ile uzak NPC modeli yokken de sunucu otoritesi. Büyük harita ölçüsü ve chunk boyutu benchmark sonrası.

## M11 — Toprak, dış bina ve yeniden giriş (R01, R05, R07)
- Tarafsız uygun bölge fethe açılır; NPC'ler yenilir; kapasite doğrulanır; sahiplik atomik sunucu mutasyonuyla kazanılır. Eşzamanlı iki kazanan yok. Fetih katkısı/tie kuralı (Hisar dışı) açık.
- Fetih sahibi tek kaynak erişimi; dış kamp/kule/ileri kışla izni; NPC karşı saldırısı kaybedilirse sahiplik düşer. Sadece muhafız yokluğu otomatik kayıp değil. P: kayıp sırasında yeni toplama, eğitim ve hedef emirleri engellenir; dış yapı kaldırma ve çalışan NPC yeniden konumlandırma atomik temizleme. Hayatta kalan asker korunur ve sınıf overcap uygulanır. İptal edilen işler/iade açık.
- Merge aynı dünyadaki sahipliği değiştirmez. Disconnect ilk 5 dk dış varlık rezervi; üretim yok, yeni raid yok. P: Eski session dondurulur, aynı sunucu dönüşü yeni oturum nesline bağlanır; başka sunucu yetkili oturumu alırsa eski rezerv mutasyon yapamaz ve temizlenir. 5 dk veya kapanışta dış sahiplik biter. Ana köy kalıcı kaydı korunur.

## M12 — Savaş, formasyon, bonus (R06)
- `CombatContext`: World, Encounter, ArmyDuel, CollectionArena ve etkinlik alt bağlamı. Hedef sahipliği, generation, menzil, LoS, safe plot/raid kuralı, canlılık ve cooldown kontrolü. Tek saldırı motoru/timer. Gerçek hasar overkill hariç; tek öldürme ödülü. Düşman bölge sabit güç; özel etkinlikler kontrollü ölçeklenir.
- Karşı sınıf +%25: Infantry→Cavalry, Cavalry→Archer, Archer→Infantry; diğerleri nötr; Mage alan hasarı. P: sınıf katsayısı bonus tavanından ayrı denge parametresi. Formasyon konumlandırmadır; grup emri muhafızı istemeden sökmez. Standart emirler Move, Attack, Capture, Defend, Hold, Return, Stop, ResumeAuto.
- Merkezi ModifierService stat kaynağı: base, varyant çağı, aktif ırk, Kral/aura, skill, set/Anıt, bölge, geçici buff, Game Pass. P: context allowlist + kalıcı bonus tavanı + ayrı geçici çarpan; aynı etki iki kez uygulanmaz. Arena yalnız base + varyant + çağ ve sınıf/formasyon kuralları. Can artışı mevcut canı ücretsiz doldurmamalı. Kesin toplama/çarpma sırası ve tavan açık.

## M13 — Kral ve GS (R06, R08)
- Kralın konumu/aura yalnız yakındaki kendi NPC'lerini etkiler. Standart 5 yetenek + nadir krallara özel yetenek; sunucu cooldown ve hareket doğrulaması. Dünya ölümü kayıpsız köyde respawn, ordu sürer. Encounter ölümü başarısızlık. Kral XP aktif katkıya bağlı, öldürme/ödül idempotent.
- GS ordu, savunma, kral bileşenleri; P: kalıcı stat snapshot'ları üzerinden hesap, süreli etkiler ayrı. Savaş tavsiyesi (Dungeon) yalnız ilgili Kral/ordu skorunu kullanır, kule gücünü yanlış eklemez. Katsayılar `BALANCE_PLAN.md` ile belirlenecek.

## M14 — Raid ve Merge koruması (R05–R07, R10)
- NPC raid ana köy, dış kamp, fethedilmiş toprak; 30 sn uyarı, otomatik işçi çekilmesi ve savunma. Ana köy kaybı yok; sur hasarı, gerçek asker kaybı, sınırlı kaynak kaybı. Dış bölge karşı saldırı kaybı halinde düşer. Geceleri raid artışı ham notta, kapsamı açık.
- P: `Scheduled → Warning → Active → Won/Lost/Cancelled`; her raid benzersiz, ödül/kayıp bir kez. Çevrimdışı yeni raid yok; aktif raid çıkışında güvenli sonuçlandırma politikası onay bekler, bağlantı kesme istismarı ve haksız offline kayıp dengelenir. Merge koruması 10 dk, yeni saldırı yok, yeni fetih kısıtlı. Aktif raid/fetih sırasında Merge yasak.

## M15 — Hisar, dünya bossu ve etkinlikler (R07)
- Hisar her 30 dk yarış; en yüksek geçerli katkı sahibi olur. Taç ekonomi + kozmetik, savaş bonusu yok. Merge mülkiyeti düşürmez. P: eski sahip yeni tur sonuçlanana kadar kalır; eşitlik/boş tur ve koruma katılımı açık. Sunucu gen ve benzersiz yarışId. Ücretli hasar hariç.
- Her 10 dk boss RNG, çıkmama garantisi; tekil spawnId, boss türü/katılımcı sayısına göre savaş başında kontrollü ölçekleme. Aktif bossu yenileme silmez. Katkı gerçek efektif hasar üzerinden, geçersiz/safe/context dışı saldırı yok. Minimum katkı ve birincilik ek ödülü açık. P: ödül havuzu ve ek ödül ayrı; ödül toplamı hesaplanabilir, çift teslim yok; ücretli bonus sınırı veya ayrı normalize katkı hesaplaması dengeyle belirlenir.

## M16 — Arena ve düello (R07, R06, R04)
- Mevcut DuelService/SocialService ortak motor, kabul edilmiş immutable mode daveti. Üretim kapıları kapalı kalır. Normal düello gerçek ordu snapshot; CollectionArena sahip olunan, erişilebilir SoldierVariant + stage; gerçek ordu gerekmez. Geçici birim, gerçek kayıp/ekonomi/XP yok. G9.4 100 puan ve 1–8 slot başlangıç referansı; yeni güç/stage bütçesi yeniden hesaplanacak.
- İki taraf onayı, sunucu bütçe/sahiplik/generation recheck; rakibin hazırlığı gizli. Başlangıçtan sonra takım değişmez. P: 180 sn, yaşayan/normalize HP oranı ve beraberlik mevcut kurallarını koru; gönüllü forfeit ve teknik iptal ayrı; teknik iptal istatistik yazmaz. Ücretli hasar yok; Arena kalıcı bonus hariç. Mode-scope resultId, dedup ve kalıcı istatistik; F05 çözülmeden üretim yok.

## M17 — Dungeon (R08)
- Tek kat kataloğu, 1–10, her 10 tematik blok; 5 mini boss, 10 ana boss. Kat tipi Kral/ordu, sabit stat ve zorluk, önceki kat şartı. Ücretsiz ve sınırsız deneme. İzole karşılaşma runId, Kral context; ordu snapshot geçici kopyalar, asıl birimler dünya görevine katılamaz. Köy normal çalışır, Merge kilitli.
- P: `Preparing → Active → RewardPending → Completed/Failed/Cancelled`; ödül ve firstClear birlikte atomik. Teknik iptal yeni kat açmaz. Kral ölürse başarısız. Temizlemede NPC ve Kral context eski güvenli göreve döner, canlı kayıp yok. Gerçek birim snapshot'ı ücretsiz iyileştirme/çoğaltma yaratmaz.
- İlk ödül bir kez, tekrar azaltılmış, bekleme/ödül limitleri açık. Sweep sadece daha önce tamamlanmış kat ve günlük limit; yeni firstClear/rekor yok. XP aktif katkı. En yüksek kat, tamamlama zamanı, haftalık performans; buff kullanılan rekor ayrımı öneri. Eski Tower ilerlemesi/firstClear migrasyonu `DATA_MIGRATION_PLAN.md`.

## M18 — Kaynak pazarı ve RNG stok (R09, R10-10)
- Kaynak fiyatları saatlik kontrollü RNG; satın/sat farkı, sınırlandırılmış kâr. P: priceEpoch + sabit tohum, server quote, geçersiz fiyat/replay reddi, çoklu kaynak atomik değişim; epoch değişiminde fiyat tekrar onayı.
- RNG stok 5 dk ortak liste, kişisel alım kotası. P: `stockEpoch`, `stockVersion`, `personalQuota`, `personalRefreshId` kaydedilir; kişisel premium yenileme diğerlerini etkilemez; yeni sunucu ile kota istismarı engellenir. Ücretsiz/ücretli yenileme kapsamı ve global ortak stock seed kararı açık. Epik+ duyuru, fiyat/stok gerçek gösterilir.
- Özel üretim binaları Altınla; işçisiz otomatik üretim, Kale+Skill Tree kapasitesi, Merge'de koru. P: satın alınan plan/yerleştirilen fiziksel bina/variante sahiplik ayrılır; kapasite ve envanter kontrolü; bedel bir kez. Yeni kaynak türü eklemek kapsam dışı.

## M19 — Buff ve premium (R09, R10)
- Her kategori en güçlü etkisi; ayrı kategoriler birlikte çalışır. İksir 10 dk çevrimiçi; offline etki yok, süre durur. P: aynı güç yeniden kullanım süre uzatır, farklı güçlü etkiler ayrı süreyle saklanır; kesin süre birleştirme kararı açık. Game Pass sahipliği sunucu doğrulaması, offline ekonomik etkiler dahil.
- Ücretli hasar Hisar/ArmyDuel/CollectionArena hariç, dünya bossu sınırlı. P: kaynağı etiketle, ücretli vs ücretsiz iksirlerin bağlam politikasını açık tanımla; normal PvE hasar bağlamı kontrolü. Altın/Shard doğrudan Robux ile yok.
- Premium gate: politika uygunluğu, gerçek olasılık tablosu (pity/şans etkisiyle), makbuz benzersiz, entitlement kalıcı, teslimat ancak dayanıklı kayıt sonrası. Ücretli sonuç tekrar RNG çekilmez. F05/arena kalıcılığı ve ekonomi testlerinden önce satış yok. Roblox kuralları yayın anında doğrulanır.

## M20 — Günlük, Anıt, sıralamalar (R07, R09)
- 7 günlük giriş döngüsü kaçırılan gün sıfırlanmaz. Günlük ücretsiz çark ayrı hak. P: server dayKey, bir kez teslim, tekrar giriş veya saat değişimiyle hak çoğalmaz.
- Anıt çok aşamalı inşa, kalıcı bonus; Merge korur. P: aşama işId ve tamamlanma bitleri, bonus yalnızca tamamlanmış şartla bir kez uygulanır. Bina yıkımı/bonus korunumu açık.
- Sunucu tablosu; kalıcı ve haftalık global sıralama, Dungeon ölçüleri. P: server authoritative, sezon/weekId, gecikmiş/tekrar kayıt denetimi ve bir kez haftalık ödül; arena farm, buff süre rekoru ve alternatif hesap istismarı incelenir. Global leaderboard birincil kayıt değildir; kalıcı profil kaynak gerçekliktir.

## M21 — Basit/Komutan ve UI sözleşmesi
- Basit mod mobil varsayılan, tek dokunma, +/− işçi, hedef seçimi, otomatik formasyon/savunma. Komutan gruplar, formasyon, ayrıntılı GS ve RTS emirleri. İkisi aynı sunucu API'si. Beş sekme, hedef çubuğu, fiyat/süre/getiri, gerçek kapasite/ödül olasılığı. Erişim kilidi sebebi görünür.
- İlk teknik fazlarda yalnız minimum işlevsel UI/Remote ve test arayüzü. Nihai mobil/PC görsel ve manuel QA ertelenir. Model/animasyon görünüm verisi oyunun stat/kimlik sözleşmesinden ayrıdır.
