# Idle Kingdoms V0.5 — R21 Referans Araştırması ve Moodboard

Bu belge, Idle Kingdoms V0.5 **Crownwood — Krallık El İşçiliği** GUI tasarım sisteminin teknik temelini ve görsel referans analizini içerir. Başka oyunların varlıkları, ikonları veya düzenleri kopyalanmaz; yalnızca okunabilirlik, bilgi hiyerarşisi ve katmanlı üretim ilkeleri çıkarılır.

---

## 1. Resmî Roblox UI Teknik İlkeleri

| Kaynak | URL | Alınan Teknik İlke |
| --- | --- | --- |
| Roblox UI/UX Design | https://create.roblox.com/docs/production/game-design/ui-ux-design | Oyun dünyasını merkeze alan kenar HUD yerleşimi, net görsel hiyerarşi, tutarlı geri bildirim durumları. |
| Roblox UI Overview | https://create.roblox.com/docs/ui | `ScreenGui` katmanlama (`DisplayOrder`), `IgnoreGuiInset` ile Roblox üst çubuğu çakışmasını önleme. |
| Roblox 9-Slice Scaling | https://create.roblox.com/docs/ui/9-slice | `ScaleType = Enum.ScaleType.Slice`, `SliceCenter` (`Rect.new`) ve `SliceScale` ile çerçeve köşelerinin farklı çözünürlüklerde bozulmadan korunması. |
| Appearance Modifiers | https://create.roblox.com/docs/ui/appearance-modifiers | `UIStroke` (`Border` vs `Text`, `LineJoinMode`) ve `UIGradient` ile hafif malzeme derinliği ve okunaklı kenarlıklar. |
| Size Modifiers | https://create.roblox.com/docs/ui/size-modifiers | `UIScale`, `UIAspectRatioConstraint`, `UISizeConstraint`, `UITextSizeConstraint` ile 1366×768–2560×1440 arası güvenli ölçekleme. |
| UI Animation | https://create.roblox.com/docs/ui/animation | `TweenService` ile kısa (`0.10–0.20 sn`), kesintiye uğrayabilir, gecikme yaratmayan mikro animasyonlar. |
| ViewportFrames | https://create.roblox.com/docs/ui/viewport-frames | Yalnız gerçek model varsa ve pencere görünürken aktif tutulan kontrollü 3D önizleme (gizli iken 0 maliyet). |
| Styling Compatibility | https://create.roblox.com/docs/ui/styling/compatibility | Proje uyumluluğu nedeniyle merkezi Luau `DesignTokens` + `Theme` + `Components` yaklaşımı (gereksiz yeni framework yok). |
| Studio UI Curriculum | https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/implement-designs-in-studio | Şeffaf katmanlı PNG aktarımı, temiz `ZIndex` düzeni ve dekoratif `ImageLabel` için `Active = false`. |

### Roblox Topluluk Kaynakları
- **UI Design Starter Guide:** https://devforum.roblox.com/t/ui-design-starter-guide/53461 — Kontrast, boşluk (padding) ve görsel gürültüyü azaltma disiplini.
- **Show Off Your UI Designs:** https://devforum.roblox.com/t/show-off-your-ui-designs/311776 — Modern Roblox üst düzey arayüzlerinde malzeme + sade tipografi dengesi.
- **Full Release of the 9-Slice Editor:** https://devforum.roblox.com/t/full-release-of-the-9-slice-editor/1580023 — Piksel bazlı güvenli `SliceCenter` kenar payı ayarı.
- **Medieval Team Battle Game Devlog 6:** https://devforum.roblox.com/t/medieval-team-battle-game-devlog-6/3008480 — Orta çağ ahşap/demir/parşömen katmanlı HUD örnekleri.
- **How to Improve GUI:** https://devforum.roblox.com/t/how-to-improve-gui/1560822 — Hizalama, ikon-metin oranı ve buton durum tutarlılığı.
- **Showcase Experience UI:** https://devforum.roblox.com/t/showcase-experience-ui/3271308 — `CanvasGroup` ile yumuşak pencere açılış/kapanış geçişleri.

---

## 2. Profesyonel Oyun UI ve Moodboard (15 Referans)

| # | Oyun / Portfolyo | Platform | Referans URL | Alınan Tasarım İlkesi |
| --- | --- | --- | --- | --- |
| 1 | **Age of Empires IV** (Kevin Hustler UX) | PC RTS | https://kevinhustler.me/aoe4 | Altın hairline vurgular, sade üst/alt RTS yerleşimi, yüksek okunaklı kaynak & birim komut çubuğu, düşük görsel yorgunluk. |
| 2 | **Matthew Rohani — Fantasy UI I** | Portfolyo | https://matthewrohani.artstation.com/projects/L4lJe0 | Katmanlı çerçeve inşası (zemin + iç doku + metal kenar + köşe arması) ve tutarlı üst-sol ışık yönü. |
| 3 | **Matthew Rohani — Fantasy UI II** | Portfolyo | https://matthewrohani.artstation.com/projects/K3L4Yy | Nadirlik kartlarında renk dışı köşe geometrisi ve temiz parşömen bilgi alanı. |
| 4 | **Game UI Database** | Referans Arşivi | https://www.gameuidatabase.com/ | Ekran türüne göre (HUD, Envanter, Yetenek Ağacı, Harita, Modal) endüstri standartlı bilgi hiyerarşisi. |
| 5 | **Vesteria** | Roblox RPG | https://www.roblox.com/games/2376885433/Vesteria | Orta çağ fantastik parşömen/ahşap sıcaklığı, çocuk ve genç oyuncular için erişilebilir ikon dili. |
| 6 | **Dungeon Quest** | Roblox RPG | https://www.roblox.com/games/2414851778/Dungeon-Quest | Üst-sol kompakt durum barı, net nadirlik renk kodu, ekipman/kozmetik sekmeli envanter düzeni. |
| 7 | **World // Zero** | Roblox RPG | https://www.roblox.com/games/2727067538/World-Zero | Hızlı okunan sınıf/yetenek kısayolları, parlak fakat kontrollü aksiyon geri bildirimi. |
| 8 | **Empire Clash** | Roblox Strateji | https://www.roblox.com/games/9905660154/Empire-Clash | Kaynak, tüketilebilir ve askeri ekipman sekmelerinin katı ayrımı; büyük makro yönetimde temiz grid. |
| 9 | **Rise of Nations** | Roblox Strateji | https://www.roblox.com/games/2569453732/Rise-of-Nations | Geniş harita görünürlüğünü koruyan dar kenar bilgi şeritleri ve bölgesel fetih özet panelleri. |
| 10 | **The Survival Game** | Roblox Orta Çağ | https://www.roblox.com/games/11156779721/The-Survival-Game | Ahşap/taş üretim ve inşa kartlarında maliyet + gereksinimlerin tek bakışta okunması. |
| 11 | **Spellbound RPG** | Roblox Fantastik | https://www.roblox.com/games/17185696901/Spellbound-RPG | Büyü/yetenek ikonlarında belirgin silüet ve düşük çözünürlükte dahi seçilebilir kontrast. |
| 12 | **Northgard** | PC Strateji | https://store.steampowered.com/app/466560/Northgard/ | Bölge (chunk) tabanlı strateji haritası, kaynak hızı (`+/dk`) gösterimi ve sakin el boyaması ahşap/taş HUD. |
| 13 | **Kingdom Rush** | Strateji / TD | https://store.steampowered.com/app/246420/Kingdom_Rush/ | El boyaması orta çağ kartları, sıcak parşömen ansiklopedi (Koleksiyon Kitabı) ve güçlü karakter silüetleri. |
| 14 | **Against the Storm** | PC Şehir Kurma | https://store.steampowered.com/app/1336490/Against_the_Storm/ | Karmaşık üretim ve işçi atama ekranlarında `+/−` hızlı işçi kontrolü, depo doluluk uyarısı ve net durum rozetleri. |
| 15 | **Stronghold / Warcraft III / Clash of Clans / Kingdom Two Crowns** | Klasik Strateji | https://www.gameuidatabase.com/ | Kalıcı Kale ilerleme odağı, 4 formasyon şematik ikonları, Altın/Kraliyet çark ayrımı ve sadeleştirilmiş açık merkez dünya. |

---

## 3. Çıkarılan Temel Idle Kingdoms GUI İlkeleri
1. **Merkez %70+ Açık Dünya:** 2.5D köy ve harita asla gereksiz sürekli açık pencerelerle kapatılmaz.
2. **Katmanlı El İşçiliği (Düz Kutu Yok):** Her ana panel 9-Slice ahşap/demir/altın çerçeve + iç parşömen/koyu ceviz yüzey + başlık sancağı + dinamik Roblox metin katmanlarından oluşur.
3. **Renk Dışı Nadirlik & Çağ Ayrımı:** 6 nadirlik farklı çerçeve geometrisi/köşe armasıyla; 4 Koleksiyon Çağı ayrı kademeli rozetle (Bronz → Gümüş → Altın → Taç) gösterilir.
4. **Sıfır Gömülü Metin:** Üretilen tüm PNG varlıklarda yazı/sayı yoktur; tüm Türkçe etiketler ve canlı sayılar Roblox `TextLabel` ile üretilir.
