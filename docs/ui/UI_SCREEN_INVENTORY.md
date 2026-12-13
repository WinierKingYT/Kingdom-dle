# Idle Kingdoms V0.5 — R21 Ekran Envanteri

Tüm ekranlar `v05_test_src/Client/CrownwoodUI/CrownwoodApp.luau` tarafından 10 katmanlı `ScreenGui` düzeninde yönetilir ve gerçek `V05GameRuntime:BuildClientSnapshot` + `V05TestRemotes` (`DispatchAction` / `SnapshotUpdated`) hattına bağlıdır.

| # | Ekran / Modül | Dosya | Gerçek Veri Kaynağı (Snapshot) | Aksiyon Bağlantısı (`DispatchAction`) |
| --- | --- | --- | --- | --- |
| 1 | Ana HUD & 6 Kaynak Çubuğu | `Screens/MainHudView.luau` | `resources`, `shards`, `economy`, `progression`, `construction`, `village`, `defense`, `worldEvents`, `king` | Sekme/pencere geçişi, bağlamsal seçim |
| 2 | Köy Yönetimi & Genişletme | `Screens/VillageAndBuildScreens.luau` | `keepLevel`, `plotSize`, `village`, `defense` | `ExpandPlot`, `UpgradeKeep`, `GatherResource`, yıkım onay modalı |
| 3 | İnşa Kataloğu (6 Kategori) | `Screens/VillageAndBuildScreens.luau` | `mergeCount`, `ConstructionConfigV05` | `BuildOrUpgrade` |
| 4 | İşçi Yönetimi (`+/−`) | `Screens/VillageAndBuildScreens.luau` | `village` | `AssignWorker` |
| 5 | Kale & Merge Merkezi (+ Çift Onay) | `Screens/KeepMergeSkillScreens.luau` | `keepLevel`, `mergeCount`, `progression` | `UpgradeKeep`, `ExecuteMerge` (modal onaylı) |
| 6 | Skill Tree (5 Dal) | `Screens/KeepMergeSkillScreens.luau` | `progression` | Görsel bağımlılık ve bonus özeti |
| 7 | Ordu, 4 Formasyon & 8 RTS Komutu | `Screens/ArmyAndKingScreens.luau` | `mergeCount`, `army` | `TrainNpc`, `MoveKing` |
| 8 | Kral & Ekipman RPG Sayfası | `Screens/ArmyAndKingScreens.luau` | `king` | `MoveKing`, `SwapRaceOrKing` |
| 9 | Koleksiyon Kitabı (6 Kategori) | `Screens/CollectionBookScreen.luau` | `collection`, `shards` | `SwapRaceOrKing` |
| 10 | Kaynak & 5 Dk RNG Pazarı | `Screens/MarketWheelBuffScreens.luau` | `market` | `MarketOrWheelOrPotion` (`Trade`) |
| 11 | Altın & Kraliyet Çarkı | `Screens/MarketWheelBuffScreens.luau` | `market` (`goldWheelPity`, `royalWheelPity`) | `MarketOrWheelOrPotion` (`Spin`, ücretli satış KAPALI) |
| 12 | İksir / Buff & Bekleyen Ödül Sandığı | `Screens/MarketWheelBuffScreens.luau` | `market`, `pendingRewardCount` | `MarketOrWheelOrPotion` (`UsePotion`), `ClaimPendingReward` |
| 13 | Dünya Haritası & Fetih (3 Sis) | `Screens/WorldRaidBossDungeonScreens.luau` | `kingChunkId`, `villageChunkId`, `world`, `territory` | `ExploreMove` (1 adım), `BuildExternal` |
| 14 | Raid & Savunma | `Screens/WorldRaidBossDungeonScreens.luau` | `defense` | Sunucu durumu gösterimi |
| 15 | Dünya Bossu & Kadim Hisar | `Screens/WorldRaidBossDungeonScreens.luau` | `worldEvents` | `BossOrCitadelAction` |
| 16 | Dungeon (10 Kat & Sweep) | `Screens/WorldRaidBossDungeonScreens.luau` | `dungeon` | `DungeonAction` (`Start`, `Sweep`) |
| 17 | Arena & Düello (Army / Collection) | `Screens/MetaArenaSettingsScreens.luau` | `arena` (gizli rakip kadrosu hariç) | `ArenaAction` |
| 18 | Günlük Ödül, Başarım, Anıt & Sıralama | `Screens/MetaArenaSettingsScreens.luau` | `meta` | `DailyReward` |
| 19 | PC Arayüz Ayarları & Bildirimler | `Screens/MetaArenaSettingsScreens.luau` + `Components.luau` | `ScreenStateController.state.settings` | Yerel PC ölçek/bildirim/animasyon/tooltip ayarı |
