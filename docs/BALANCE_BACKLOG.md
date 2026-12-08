# Idle Kingdoms — Oyun Dengesi Envanteri ve Backlog (`BALANCE_BACKLOG.md`)

**Referans Commit:** `cdf2513` · **Politika:** Bu belgede hiçbir oyun değeri değiştirilmemiştir; tüm M1–G8 sayısal değerleri hâlen `provisional = true` olarak işaretlidir.  
**Önemli Ayrım:** Canlı Studio Play ölçümleri (**[Canlı Ölçüm]**) ile offline Python analitik hesaplamaları (**[Offline Analitik]**) her maddede açıkça ayrılmıştır.

---

## 1. Merge İlerlemesi (Merge 1, Merge 2, Merge 3)
1. **İlk Merge Maliyeti & Doğal Süre (`Config.MERGE_TIERS[1]`):**
   - Gereksinim: `Çağ 2` (`120W+60S+60F`), `3` Ev (`80W+20S`), `Taxation Lv.1` (`60W+40S`), `1` Kamp (`40W+15S`), `EnemyCamp` fethi, `100 Gold` eşiği.
   - **[Offline Analitik]:** 3×Lv.1 Ev (`15 Gold/dk`) ile yalnızca `100 Gold` eşiği `~6.7 dk`; tüm hazırlıkla tahmini `~12–20 dk`.
   - **[Canlı Ölçüm]:** Yalnızca hızlandırılmış/seed edilmiş `RunM1PlayableScenario` (`9.36 sn`) yapıldı; **doğal (seed edilmemiş) süre henüz ölçülmedi**.
2. **Merge 2 (`Config.MERGE_TIERS[2]`):** `5` Ev (`HouseCapacity Lv.1`), `Lumber+MiningCamp`, `Stable` (`100W+60S`), `1 Cavalry` (`60W+60F`), `MiningSpeed Lv.2`, `Taxation Lv.1`, `EnemyCamp`, `250 Gold`. Doğal erişim süresi ölçülmedi.
3. **Merge 3 (`Config.MERGE_TIERS[3]`):** `8` Ev (`HouseCapacity Lv.2`), `Lumber+MiningCamp`, `Stable`, `ArcheryRange` (`120W+80S`), `1 ArcherTower` (`80W+60S`), `2 Archer`, `ArcheryDamage Lv.2`, `TowerEngineering Lv.2`, `EnemyCamp`, `500 Gold`.
   - **Denge Sorunu:** Merge 3 gereksinimleri yalnızca `Çağ 2` istiyor; Çağ 3 (Demir Çağı) ile hiçbir bağlantısı yok. Oyuncu Çağ 3'e hiç uğramadan Merge 3'e gidebilir — kasıtlı ayrım (`DEC-044`) olmakla birlikte geç oyun hedef birleşimi gözden geçirilmelidir.

---

## 2. RNG Banner Maliyetleri, Duplicate Shard Arbitrajı ve Nadirlik Değeri **[Offline Analitik]**
*(Kaynaklar Market satış oranıyla Altın eşdeğerine çevrilmiştir: `1W = 0.4G`, `1S = 0.5G`, `1G = 1.0G`; tüm 13 banner tekrarda sabit `+10 Shard` verir.)*

| Banner | Kilit | Roll Maliyeti | Altın Eşdeğeri | 10 Shard Başına Maliyet | Arbitraj Oranı (`KeepVariant` = 1.0×) |
|---|---|---|---|---|---|
| `KeepVariantBanner` | M0 | `30W + 15S` | `19.5G` | **`1.95G/Shard`** | **1.00× (En Ucuz)** |
| `EquipmentBanner` | M0 | `25W + 20S` | `20.0G` | **`2.00G/Shard`** | 1.03× |
| `WorkerBanner` | M0 | `35W + 20S` | `24.0G` | `2.40G/Shard` | 1.23× |
| `KingBanner` | M0 | `40W + 25S` | `28.5G` | `2.85G/Shard` | 1.46× |
| `InfantryBanner` / `HouseBanner` | M0 | `40W + 30S` | `31.0G` | `3.10G/Shard` | 1.59× |
| `LumberCampBanner` / `MiningCampBanner` | M0 | `50W + 30S` | `35.0G` | `3.50G/Shard` | 1.79× |
| `CavalryBanner` / `ArcherBanner` | M1/M2 | `60W + 40S` | `44.0G` | `4.40G/Shard` | 2.26× |
| `ArcherTowerBanner` | M2 | `70W + 50S` | `53.0G` | `5.30G/Shard` | 2.72× |
| `MageBanner` | M3 | `80W + 50S + 30G` | `87.0G` | `8.70G/Shard` | 4.46× |
| `MageTowerBanner` | M3 | `90W + 70S + 40G` | `111.0G` | **`11.10G/Shard`** | **5.69× (En Pahalı)** |

- **Kritik Denge Sorunu (Duplicate Shard Arbitrajı):** Tüm banner'lar sabit `+10` tekrar Parçası verdiği için bir oyuncu `MageTowerBanner` çekmek yerine `KeepVariantBanner` spam'leyerek **5.69 kat ucuza** Shard biriktirip `RoyalMageTower`/`RoyalKing`/`RoyalHouse` doğrudan açabilir.
- **Nadirliklerin Ekonomik Karşılığı:**
  - **[Canlı Ölçüm (G5.4)]:** `MasterWorker` (`%1`, `40W+30S+45F`) 40 sn Farm testinde `StandardWorker`'a göre `+%50` Gıda (`30` vs `20`) üretti. `RoyalKnight` (`%1`, `1.75x` maliyet) aynı `150 HP` Slime karşısında `StandardInfantry`'ye göre **5× kalan can** (`35` vs `7 HP`) korudu.
  - **[Canlı Ölçüm (G5.2)]:** `SwiftLumberjack` (`+%15` odun hızı) kısa mesafeli köy ağaçlarında yürüyüş süresi baskın olduğu için 20 sn pencerede `StandardWorker` ile aynı tur sayısında (`8` vs `8` Odun) kaldı; avantajı uzun sefer/çoklu turlarda ortaya çıkıyor.
  - **[Canlı Ölçüm (M2.2)]:** `LongbowArcher` (`27.5` menzil) ve `RoyalArcher` (`26.4` menzil) Slime aggro menzili (`22`) dışında **0 hasar** alarak kesti (M3.1 `provokedChase` ile kapatıldı ancak canlı doğrulanmadı).

---

## 3. Savaş ve 8v8 Düello Dengesi **[Offline Analitik]**
*(Temel statlar, bölge bonusu yok; kaynak eşdeğeri `1W=0.4G, 1F=0.3G, 1G=1.0G`.)*

| Birim | HP | Tek Hedef DPS | 4-Hedef DPS | Maliyet (Altın Eşd.) | `HP / Altın` | `DPS / Altın` | 8-Slot Toplam HP | 8-Slot Tek-Hedef DPS |
|---|---|---|---|---|---|---|---|---|
| `Infantry` | `70` | `14.00` | `14.00` | `10W+25F` (`11.5G`) | **`6.09`** | **`1.217`** | `560` | `112.0` |
| `Cavalry` | `140` | `13.33` | `13.33` | `60W+60F` (`42.0G`) | `3.33` | `0.317` | **`1120`** | `106.7` |
| `Archer` | `40` | `14.12` | `14.12` | `20W+20F` (`14.0G`) | `2.86` | `1.008` | `320` | **`112.9`** |
| `Mage` | `55` | `8.00` | **`23.00`** | `40W+40F+30G` (`58.0G`) | `0.95` | `0.138` | `440` | `64.0` (`184.0` AoE) |

- **Kritik Denge Sorunu (Eşit Slot vs Eşit Maliyet):**
  - Açık dünya ekonomisinde `Cavalry`, `Infantry`'nin **3.65×** maliyetindedir (maliyet/verim açısından dengeli).
  - Ancak `DuelService` maliyet değil **sabit 8 slot** sınırlaması uyguladığı için `8×Cavalry` (`1120 HP`, `16` hız) offline 8v8 simülasyonunda `8×Infantry` (%50 HP kaldı), `8×Archer` (%74.3 HP), `8×Mage` (%52.1 HP) ve `2-2-2-2` karmasını (%54.8 HP) ezici şekilde yenmektedir.
  - **Öneri (Gelecek Denge Geçişi):** Düello için puan/maliyet bütçesi (örn. `Piyade=1, Okçu=1, Süvari=2, Büyücü=2` puan) veya sınıf karşıtlığı değerlendirilmelidir.

---

## 4. Ortak Demir Cevheri Arzı, 4 Oyunculu Talep & Demir Ekonomisi **[Offline Analitik]**
- **Arz vs 4 Oyunculu Talep:** `IronMine` (`6` düğüm × `40` kap / ort `120 sn`) = teorik **`120.0 IronOre/dk`** (gerçek yürüyüş/toplama/respawn sapmaları fiili arzı düşürür).
  - 1 gelişmiş oyuncu (`4× IronSmelter`, `SmeltingEfficiency Lv.5` = `6.67 sn/çevrim`): **`108.0 IronOre/dk`** (`%90` arz).
  - 4 gelişmiş oyuncu toplamı: **`432.0 IronOre/dk`** (**`3.60×` arz kıtlığı**).
- **Demir Üretim & Tüketim Dengesi:**
  - `SmeltIron` (`3 IronOre + 2 Wood → 1 Iron`) için Market girdi alımı `6.40G`, `1 Iron` satışı `2.00G` (`-4.40G`, sıfır arbitraj).
  - Ham girdi satışı (`3×0.8 + 2×0.4 = 3.20G`) işlenmiş `1 Iron` satışından (`2.00G`) yüksektir; üstelik `Iron` şu an yalnızca `SmeltingEfficiency` (toplam `75 Iron`) ve `SmelterCapacity` (`30 Iron`) için harcanıyor — sonrası için tüketim havuzu (sink) henüz yok.

---

## 5. Dungeon, BattleTower ve Dünya Bossu Ödül & Zorluk Dengesi **[Offline Analitik]**

| İçerik | Döngü Süresi (Tahmini) | Kaynak / dk | Shard / dk | XP / dk | Not |
|---|---|---|---|---|---|
| `BanditHideout` (Tekrar) | `~2.5 dk` (`120 sn` CD) | `24W/16S/12F/10G` | **`6.00`** | `40.0` | **En yüksek tekrar Shard hızı (arbitraj riski)** |
| `BattleTower` (Tekrar, 5 Kat) | `~2.75 dk` (`120 sn` CD) | `26.9W/22.5S/22.5F/18.2G` | `1.82` | **`49.5`** | İlk temizleme `+40 Shard` + garantili ekipman |
| `StoneGolem` (Solo %100 Kral) | `~10.5 dk` (`600 sn` CD) | `30W/20S/15F/10G` | `3.00` | `20.0` | Asker katkısı `0 XP` |
| `StoneGolem` (4 Oyuncu %25) | `~10.1 dk` (`600 sn` CD) | `7.5W/5.0S/3.75F/2.5G` | `0.75` | `≤ 5.0` | Farm patlaması yaratmıyor |

- **`StoneGolem` Oyuncu Sayısına Göre Zorluk:** `2500 HP` solo başlangıç Kralında `~100.8 sn`, solo orta Kral + 4 Piyadede `~26.8 sn`, 4 orta seviye oyuncuda (`~350 DPS`) yalnızca **`~7.1 sn`** sürüyor (4 oyunculu geç oyunda çok hızlı kesilip geç kalan oyuncunun `%5` katkıyı kaçırmasına yol açabilir).
- **`BanditHideout` Başlangıç Ekipmanı Solo Denge:** Aşama 1–2 spawn mesafeleri kademelendirildi (`DEC-041`), ancak `WoodenSword + LeatherArmor` ile gerçek oynanabilirlik henüz canlı Studio Play'de ölçülmedi.

---

## 6. Savunmasız Kamplar, AFK vs Aktif Farkı & Modifier Birleşimi
- **Savunmasız Üretim Kampları **[Canlı Ölçüm (W5)]**:** `CampRaiderQuarry` altında savunmasız `MiningCamp` `59/60 sn` üretim dışı kaldı (`0 Taş`), buna karşın muhafızlı+kuleli `LumberCamp` `+216 Odun` üretti. Merge 0 köy üretiminin kilitlenmediği (`C16`) doğrulandı; ancak yeni oyuncular için kesinti oranı sert olabilir.
- **AFK vs Aktif Gelişim Farkı **[Offline Analitik]**:**
  - *AFK (Çağ 2, 3×Lv.2 Ev + 6 işçi):* `~30 Gold/dk`, `~180` ham kaynak/dk, **`0` Shard/dk**, **`0` XP/dk**.
  - *Aktif (Kral + Zindan/Kule/Boss + Karakol):* Ek `+6.0 Shard/dk`, `+40–49.5 XP/dk`, ekipman düşüşü ve `+%10` karakol bonusu — aktif oyun anlamlı avantaj sağlıyor ama AFK köyü kilitlemiyor.
- **Modifier Birleşimleri (`ModifierService`) **[Offline Analitik]**:**
  - Tüm bonuslar toplamsal ve üst sınırlıdır (`gather cap 2.5`, `gold cap 5.0`, `soldier dmg cap 4.0`, fiziksel tabanlar `Wood 0.6s`, `Stone 0.8s`, `IronOre 1.0s`, `Smelt 2.0s`).
  - Maksimum istiflemede G8 karakol bonusları (`+%10`) üssel patlama oluşturmaz (Odun `-%5.0`, Demir Cevheri `-%3.8`, Pasif Altın `+%6.1`, `RoyalKnight` hasarı `20→21`).
  - **Savunma Yoğunluğu Notu:** `ArcherTower (2)` + `MageTower (2)` = toplam `4` kule; ileride küresel savunma limiti (`GlobalDefenseCap`) değerlendirilmelidir.

---

## 7. Gelecek G9.4 RNG Arena Puan Bütçesi Referans Notları **[Offline Analitik — Kod Uygulanmadı]**

*(G9.2/G9.3 kapsamında RNG Arena kodlanmamıştır; yalnızca mevcut `Config.SOLDIER_TYPES` statlarından türetilen analitik puan bütçesi referans tablosudur.)*

| Temel Birim | HP | Tek-Hedef DPS | Etkin DPS (`AoE` dahil) | Menzil | Bileşik Güç İndeksi (`√(HP×EffDPS)×RangeF`) | Referans Puan (`Infantry = 10`) |
|---|---:|---:|---:|---:|---:|---:|
| `Infantry` | `70` | `14.0` | `14.0` | `8.0` | `33.65` | **10 pt** |
| `Archer` | `40` | `14.1` | `14.1` | `22.0` | `33.86` | **10 pt** |
| `Mage` | `55` | `8.0` | `15.2` | `20.0` | `39.76` | **12 pt** |
| `Cavalry` | `140` | `13.3` | `13.3` | `8.0` | `46.45` | **14 pt** |

- **Önerilen Varyant Ek Puanları (Gelecek Tasarım Referansı):** Standart `+0 pt`, Nadir (`Rare`) `+2 pt`, Destansı/Kraliyet (`Epic`/`Royal`) `+3..+4 pt`; örnek `80–100 pt` arena kadro bütçesiyle `8×Cavalry` (`112 pt`) slot üstünlüğü doğal olarak dengelenir (`6×Cavalry = 84 pt` vs `8×Infantry/Archer = 80 pt` veya karma kadrolar).
- **Uzun AFK `ProductionService` Bellek Notu (`F04` Analitik):** `2× IronSmelter` (`3.33 sn` tavan hız) için 24 saatlik AFK oturumunda eski sınırsız `deliveredJobIds` tablosu `~6.075 KB/oyuncu` büyürken G9.2-D `64`'lük FIFO halka `7.50 KB/oyuncu` sabit kalır (`810×` azalma; 72 saatte `2.430×`).

---

## 8. G9.4 Collection-Based RNG Arena Analitik Denge Simülasyonu **[Offline Python — Gerçek Roblox Savaş Sonucu Değildir]**

*(Geçici G9.4 puan kuralıyla: `100p` bütçe, `1..8` asker, `Inf=10, Arc=10, Cav=14, Mag=12`, nadirlik çarpanları `1.00 / 1.10 / 1.20 / 1.35 / 1.50`; `scratch/g94_arena_verify.py` deterministik 2D simülasyonu, `0.1 sn` adım, `180 sn` sınır; açık dünya asker statları değiştirilmemiştir.)*

### A. Eşit Bütçe (`≤100p`, `≤8` Birim) 12-Arketip Turnuva Özeti
| Takım Arketipi | Birim | Puan | G–B–M | Not |
|---|---:|---:|---|---|
| `7×StandardCavalry` (Common Süvari) | 7 | `98p` | **11–0–0** | Bütçeye rağmen hâlâ 1. sırada |
| `8×StandardMage` (Common Büyücü) | 8 | `96p` | **9–0–2** | 4-hedef AoE kalabalık takımlara güçlü |
| `2Inf+2Cav+2Arc+2Mag` (Karma Common) | 8 | `92p` | **9–0–2** | Dengeli yüksek performans |
| `8×ShieldGuard` (Ucuz Kalabalık Uncommon) | 8 | `88p` | **8–0–3** | Yüksek HP/puan verimi |
| `2RoyalKn+2RoyalCav+1RoyalArc+1StdInf` (Legendary Karma) | 6 | `97p` | **7–0–4** | Karma Efsanevi orta-üst seviye |
| `6×RoyalKnight + 1×StdInf` (Merge 0 En İyi) | 7 | `100p` | **7–0–4** | Merge 0 oyuncusu rekabetçi olabiliyor |
| `8×StandardInfantry` (Common Piyade) | 8 | `80p` | `4–0–7` | 8 slot sınırı 20 puanı harcatmıyor |
| `4×RoyalCavalry` (Az Sayıda Güçlü Legendary) | 4 | `84p` | `4–0–7` | 1.50× nadirlik vergisi sayı dezavantajı yaratıyor |
| `8×SwiftArcher` (Ucuz Okçu Sürüsü) | 8 | `88p` | `3–0–8` | 40 HP yakın temasta hızlı eriyor |
| `6×RoyalKnight` (Legendary Piyade) | 6 | `90p` | `3–0–8` | 10p artıyor; sayıca eziliyor |
| `5×RoyalMage` (Az Sayıda Güçlü Büyücü) | 5 | `90p` | `1–0–10` | 18p/birim yüksek maliyetli |
| `8×StandardArcher` (Common Okçu) | 8 | `80p` | `0–0–11` | En zayıf bütçe/slot verimi |

### B. Eşit Bütçe (`7×Cav = 98p`) vs Eşit Slot (`8×Cav = 112p`, Arenada Yasak)
| Rakip | Eşit Bütçe (`7×Cav` Kalan HP) | 8v8 Eşit Slot (`8×Cav` Kalan HP) | Bütçe Etkisi |
|---|---:|---:|---|
| `6×RoyalKnight + 1×StdInf` (`100p`) | **`%26.7`** | `%45.5` | `-18.8` puan düşüş |
| `Mixed_Com` (`92p`) | **`%39.2`** | `%57.0` | `-17.8` puan düşüş |
| `LegHeavy_Mix` (`97p`) | **`%42.4`** | `%58.0` | `-15.6` puan düşüş |
| `ComInf_8` (`80p`) | **`%40.0`** | `%50.0` | `-10.0` puan düşüş |
| `ComMag_8` (`96p`) | **`%43.7`** | `%52.1` | `-8.4` puan düşüş |

### C. Temel Bulgular, Merge 0 Erişimi & `arenaCostOverride` Önerileri
1. **Süvari Üstünlüğü Azaldı ama Bitmedi:** 100p bütçe `8×Cavalry`'yi yasaklayıp `7×Cavalry`'ye indirerek kalan HP üstünlüğünü `8–19` puan düşürdü; ancak `StandardCavalry` `140 HP` için yalnızca `14p` (`1.4×` Piyade) olduğundan `7×Cavalry` hâlâ yenilgisiz kaldı.
2. **Nadirlik Vergisi (Çok Ucuz > Az Güçlü):** `Legendary = 1.50×` puan alırken `+20–30%` stat verdiği için (`Power/Pt`: `StandardInfantry 3.13` vs `RoyalKnight 2.70`; `StandardMage 2.41` vs `RoyalMage 1.75`) kalabalık Common/Uncommon takımları az sayılı Legendary takımları yeniyor.
3. **Merge 0 vs Gelişmiş Koleksiyon:** `Merge 0` `5/20` varyanta (yalnızca `Infantry`), `Merge 1` `10/20`, `Merge 2` `15/20`, `Merge 3` `20/20` varyanta erişir. `Merge 0` en iyi takımı (`6×RoyalKnight + 1×StdInf`, `100p`) 7W–4L ile orta-üst sırada yer alarak başlangıç oyuncusuna gerçek şans tanıyor.
4. **Sonraki Denge Geçişi İçin Önerilen `arenaCostOverride` / Ayar Adayları (Henüz Uygulanmadı):**
   - `Cavalry` temel puanı `14 → 17–18` (veya `StandardCavalry.arenaCostOverride = 18`, maks `5` Common Süvari = `90p`).
   - `Epic`/`Legendary` nadirlik çarpanları `1.35 / 1.50 → 1.25 / 1.35` (veya `RoyalKnight = 13`, `RoyalArcher = 12`, `RoyalMage = 15`, `RoyalCavalry = 20` `arenaCostOverride`) — nadir RNG çekmenin Arena'da ödüllendirici olması için.
   - `Archer` temel puanı `10 → 8–9` (veya `LongbowArcher = 10`, `Sharpshooter = 11`, `RoyalArcher = 12` `arenaCostOverride`).
