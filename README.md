# Idle Kingdoms (Roblox / Luau)

2.5D çok oyunculu köy kurma ve medeniyet geliştirme oyunu prototipi.

- **Tasarım Dokümanı:** `Idle_Kingdoms_Proje_Tasarimi_V0.1.md`
- **Güncel Aşama:** S0 & S1 (Dünya, Plot, Grid ve İzometrik Kamera)
- **Hedef İlk Teslim:** V0.0.1 — World, Camera & Living Village

## Geliştirme Ortamı ve Çalıştırma

- **Platform:** Roblox Studio `0.749.0.7491426` (Luau)
- **Senkronizasyon:** Canlı Roblox Studio MCP entegrasyonu (`Kingdom İdle`, `placeId: 87777069132474`). Rojo kurulu değildir; Luau kaynak kodları hem Roblox Studio içinde çalışır hem de referans/sürüm takibi için yerel `src/` klasöründe tutulur.

### Studio'da Test Etme

1. Roblox Studio'da `Kingdom İdle` projesini açın.
2. **Tek oyuncu testi:** `Play (F5)` ile başlatın.
   - Oyuncu otomatik olarak boş bir plot'a atanır; avatar doğmaz (`CharacterAutoLoads = false`).
   - **Kamera:** Sağ tık / orta tık sürükleme veya `WASD` / ok tuşları ile pan; fare tekerleği ile zoom; `H` tuşu veya `[Köye Dön]` butonu ile kendi köyüne odaklanma.
   - **Seçim:** Plot üzerindeki herhangi bir grid hücresine sol tık/dokunma ile hücre seçimi (kendi plot'unda yeşil, diğer plot'larda turuncu vurgu).
3. **İki oyunculu test:** `Test` sekmesinden `Clients and Servers` → `2 Players` → `Start` ile iki istemcinin ayrı plot'lara atandığını ve birbirinin arazisini görebildiğini doğrulayın.
4. **Mobil emülasyon:** `Test` → `Device` üzerinden bir telefon seçerek dokunmatik sürükleme, pinch zoom ve UI etkileşimini deneyin.

## Proje Yapısı

```text
ReplicatedStorage/
  Shared/
    Config          # Dünya, plot, grid ve kamera sabitleri
    GridMath        # Yerel grid <-> dünya koordinat dönüşümleri
  Remotes/          # PlotAssigned, RequestPlotInfo
ServerScriptService/
  Bootstrap         # Sunucu başlangıç ve oyuncu yaşam döngüsü
  Services/
    PlotService     # 4 plot oluşturma, tahsis, sahiplik ve temizleme
StarterPlayer/StarterPlayerScripts/
  CameraController  # Dar FOV izometrik Scriptable kamera (masaüstü + mobil)
  InputController   # Grid hücre seçimi ve görsel vurgu
  HUDController     # Minimal S1 arayüzü (plot bilgisi, seçili hücre, Köye Dön)
```

## Dokümanlar

- [DECISIONS.md](docs/DECISIONS.md) — Alınan teknik kararlar ve gerekçeleri
- [PROJECT_STATUS.md](docs/PROJECT_STATUS.md) — Aşama durumu, değişiklikler ve test kanıtları
