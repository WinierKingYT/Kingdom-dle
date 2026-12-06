# Idle Kingdoms — Proje Raporu ve Sonraki Adımlar (`next.md`)

**Son Güncelleme:** 2026-12-06  
**Platform:** Roblox Studio `0.749.0.7491426` (Luau) + `Rojo 7.7.1`  
**Place:** `Kingdom İdle` (`placeId: 87777069132474`)  
**Genel Durum:** **V0.3 — W0 (`b6a8cfe`), W1 (`e15b181`, Tükenebilir Kaynak Prototipi: `ResourceService`) ve V0.3 Ek Tasarım Dokümantasyonu (Civilization Skill Tree, Bina Sınırları, Pasif Altın & P1 planı) tamamlandı.** G3.1/G4/W1 için canlı Studio Play doğrulaması (`rojo serve` → Studio `Plugins → Rojo → Connect`) ve bir sonraki uygulama aşaması (**W2: Ortak Dünya & Kaynak Bölgeleri** veya **P1: Civilization Progression — ilk 3 yetenek**) için kullanıcı onayı bekleniyor.

### V0.2 Tamamlanan Sistemler
- **F0 & F1:** Ortak emir altyapısı (`Move`, `Gather`, `Attack`, `Stop`, `Return`, `HoldPosition`, `ResumeAuto`) + manuel emir koruması.
- **F2:** Çift Kontrol (Basit `Otomatik Dengeli Dağıt` + Gelişmiş RTS kutu seçimi, Shift, sağ tık bağlamsal emirler).
- **F3:** Sunucu otoriteli RNG & Koleksiyon (`Standart`, `Ekonomi`, `Askeri` Ana Bina varyantları + Parça/Shard + ortak modifier).
- **F4:** Playable King (özel 2.5D hükümdar, `K` ile serbest/takip kamera, `WASD` hareket, `E` ile kaynak toplama).
- **F5 & F6:** Piyade + Okçu asker türleri, Squad grupları, fetih → `+25` RNG Shard ödülü ve birleşik F6 oynanabilirlik doğrulaması.

---

## 1. Tamamlanan Aşamalar

| Aşama | Durum | Yapılanlar |
|---|---|---|
| **S0 — Kurulum & Keşif** | Tamamlandı | Studio MCP bağlantısı doğrulandı; `Rojo 7.7.1` + Studio eklentisi + `default.project.json` kuruldu; dar FOV izometrik kamera ve `CharacterAutoLoads = false` kararları alındı. |
| **S1 — Dünya, Plot, Grid & Kamera** | Tamamlandı | 4 plot'lu 2×2 dünya, `12×12` grid (`6` stud/hücre), sunucu hücre doluluk tablosu (`occupiedCells`), masaüstü + dokunmatik izometrik kamera, `ScreenPointToRay` isabetli hover ve hücre seçimi, `StreamingEnabled = false` + `ReplicationFocus` düzeltmesi. |
| **S2 — İnşaat & Ekonomi Temeli** | Tamamlandı | `EconomyService`, `BuildingService`, başlangıç stoğu (`60 Odun, 20 Taş, 40 Gıda`), başlangıç evi (`(5,7)`), `[İnşa]` paneli, canlı yeşil/kırmızı hayalet önizleme, sunucu otoriteli çakışma/maliyet doğrulaması. |
| **S3 — Yaşayan Köy (V0.0.1)** | Tamamlandı | `UnitService`, 2 başlangıç işçisi, `Idle → MovingToResource → Gathering → Returning → Deposit` döngüsü, 3D tıklamayla veya `[İşçiler]` panelinden görev atama, atomik nüfus rezervasyonlu işçi yetiştirme (`5 sn`). |
| **S4 — Kalıcı Gelişim (V0.1)** | Tamamlandı | Gıda kaynağı ve **Tarla (`Farm_1`)**, işçi yetiştirmenin Gıda (`20 Gıda`) maliyetine geçmesi, **Yerleşim Çağı → Krallık Çağı** geçişi (kale görsel yükseltmesi), `PlayerStateService` ile sürümlü DataStore kaydı ve çevrim dışı üretim (maks. 8 saat, %50 verim). |
| **S5 — PvE Savaş** | Tamamlandı | **Kışla (`Barracks`)**, `CombatService`, harita merkezinde 3D **Haydut Kampı (`EnemyCamp`)**, `[Ordu]` paneli, asker eğitimi (`10 Odun, 25 Gıda`), kampa yürüyüş/çatışma ve tek seferlik fetih ganimeti (`+80 Odun, +50 Taş, +50 Gıda`). |
| **V0.0.1 Cilalama** | Tamamlandı | Üst barda canlı üretim hızı (`+X/dk`), işçi/asker yürüyüş yönü (`CFrame.lookAt`) + yürüyüş sekmesi (`bob`), parlak 2.5D gün ışığı (`Lighting`). |

---

## 2. Elimizdeki Dosya & Sistem Envanteri

### Kaynak Kodlar (`src/` — Rojo ile `103.267` bayt hatasız derleniyor)
- **Paylaşılan (`src/ReplicatedStorage/Shared/`):**
  - `Config.luau` — Dünya, kamera, yapılar (`Keep`, `House`, `Barracks`), işçi, asker, kaynak düğümleri, çağlar, çevrim dışı oranlar.
  - `GridMath.luau` — `cellKey`, `isInsideGrid`, `isFootprintInside`, `gridToWorld`, `footprintToWorld`, `worldToGrid`.
- **Sunucu (`src/ServerScriptService/`):**
  - `Bootstrap.server.luau` — Tüm servislerin yaşam döngüsü, oyuncu giriş/çıkış, `BindToClose` ve 7 Remote sözleşmesi (`PlotAssigned`, `StateUpdated`, `RequestPlotInfo`, `RequestState`, `PlaceBuilding`, `AssignWorker`, `RecruitWorker`, `AdvanceAge`, `TrainSoldier`, `AttackCamp`).
  - `Services/PlotService.luau` — 4 plot, 12×12 grid, `occupiedCells`, başlangıç objeleri, çağ kale görseli, çıkışta temizlik.
  - `Services/EconomyService.luau` — Sunucu otoriteli Odun/Taş/Gıda cüzdanı ve atomik harcama.
  - `Services/BuildingService.luau` — Ev/Kışla yerleşimi, kapasite hesabı, kayıt serileştirme.
  - `Services/UnitService.luau` — İşçi simülasyonu, toplama/taşıma, yetiştirme kuyruğu.
  - `Services/PlayerStateService.luau` — Sürümlü DataStore (`IdleKingdoms_V1`), çevrim dışı üretim, çağ atlama.
  - `Services/CombatService.luau` — Haydut Kampı, asker eğitimi, PvE çatışma ve tek seferlik ödül.
- **İstemci (`src/StarterPlayer/StarterPlayerScripts/`):**
  - `CameraController.client.luau` — Dar FOV (`26°`) izometrik `Scriptable` kamera (fare/klavye/dokunmatik).
  - `InputController.client.luau` — Grid hover, hücre/işçi seçimi, 3D görev atama, yeşil/kırmızı hayalet inşaat önizlemesi.
  - `HUDController.client.luau` — Üst kaynak/hız/çağ barı, `[İnşa]`, `[İşçiler]`, `[Ordu]`, `[Çağ Atla]`, `[Köye Dön]` panelleri.

### Doküman & Yapılandırma
- `default.project.json` — Rojo proje haritası.
- `README.md` — Kurulum ve Studio test yönergeleri.
- `Idle_Kingdoms_Proje_Tasarimi_V0.1.md` — Ana tasarım dokümanı.
- `docs/DECISIONS.md` — Teknik kararlar (ADR).
- `docs/PROJECT_STATUS.md` — Aşama ve test günlükleri.
- `next.md` — Bu rapor ve sıradaki işler listesi.

---

## 3. Bilinen Sınırlamalar & Manuel Kontroller
- **DataStore (Studio):** Canlı kayıt testi için Studio'da `Home → Game Settings → Security → Enable Studio Access to API Services` açılmalıdır (kapalıyken oyun çökmez, sadece kayıt yazmaz).
- **Studio Kaydı:** Canlı MCP değişikliklerinin kalıcı olması için Studio'da `Ctrl+S` ile kaydedilmelidir.
- **Henüz Manuel Test Edilmemişler:** 2 oyunculu eş zamanlı PvE/inşaat testi (`Clients and Servers → 2 Players`), mobil emülasyon (`Test → Device`) ve 2 → 10 işçi uzun denge testi (T09/T15).

---

## 4. Sıradaki Adımlar (`Next`)

1. **S6 — Arkadaş Rekabeti:**
   - Oyuncu karşılaştırma tablosu (Çağ, Nüfus, Asker sayısı, Ekonomi hızı).
   - Başka oyuncunun köyünü izleme / ziyaret etme kamerası.
   - Kayıpsız arkadaş düellosu veya ortak bölge sahipliği.
2. **Görsel & Sanat Yükseltmesi:**
   - Placeholder küp binaların/ağaçların/işçilerin stilize 3D modellere veya 2D piksel sprite'lara yükseltilmesi.
   - Ses efektleri (inşa, odun/taş kesme, çağ atlama, savaş).
3. **Denge & Kabul Testleri:**
   - 2 oyunculu × 10 işçi performans testi ve ekonomi hızlarının ince ayarı.
   - Git reposu başlatılıp ilk sürüm commit'inin alınması.
