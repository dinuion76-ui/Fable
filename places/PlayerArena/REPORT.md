# Place report: places/PlayerArena.rbxl

## Overview

- 12176 instances, 5954 parts (130 MeshPart, 0 UnionOperation, 5304 Part, 503 WedgePart)
- 67 Humanoids, 47 scripts (5 Script, 21 LocalScript, 21 ModuleScript), 2 Tools, 90 Animations, 0 Sounds
- 88 PointLights / SpotLights / SurfaceLights
- Workspace: StreamingEnabled = true
- Player avatar type (StarterPlayer.GameSettingsAvatar): Enum.GameAvatarType.R15

## Top-level contents

| Where | Name | Class | Parts | Notes |
|---|---|---|---|---|
| Workspace | Terrain | Terrain | 1 |  |
| Workspace | Baseplate | Part | 1 |  |
| Workspace | LiegeDuel | Model | 2084 | the 250 x 250 duel map from this repo |
| ReplicatedFirst | ApacheProp | Model | 26 | 26 meshparts |
| ReplicatedFirst | ApacheCinematic | ModuleScript | 0 |  |
| ReplicatedFirst | ApacheIntro | LocalScript | 0 |  |
| StarterPlayer | StarterCharacter | Model | 7 | 1 humanoids |
| StarterPack | ApacheRevolver | Tool | 32 | 26 meshparts |
| ServerScriptService | ApacheServer | Script | 0 |  |
| ServerScriptService | DummyService | Script | 0 |  |
| ServerScriptService | ApacheEconomy | ModuleScript | 0 |  |
| ServerScriptService | LiegeAmbience | Script | 0 |  |
| ServerScriptService | LiegeTownsfolk | Script | 0 |  |
| ServerScriptService | AvatarLooks | Script | 0 |  |
| ServerScriptService | ApacheMaps | ModuleScript | 0 |  |
| ServerScriptService | ApacheTutorial | ModuleScript | 0 |  |
| ServerStorage | LiegeDuelGenerator | ModuleScript | 0 |  |
| ServerStorage | DummyTemplates | Folder | 48 | 45 meshparts, 3 humanoids |
| ServerStorage | ApacheRevolver_v2_backup | Tool | 13 | 7 meshparts |
| ServerStorage | ApacheRevolverSource | Model | 26 | 26 meshparts |
| ServerStorage | LiegeNPCs | Folder | 3218 | the NPC templates from this repo (R6), 63 humanoids |
| ServerStorage | FoundryGenerator | ModuleScript | 0 |  |
| ServerStorage | Maps | Folder | 160 |  |
| ServerStorage | TutorialYard | Model | 338 |  |
| TestService | RobloxLSP_Settings | ModuleScript | 0 |  |

## Characters (models with a Humanoid)

| Path | Rig | Parts | Ours? | Animate script | Animations inside |
|---|---|---|---|---|---|
| StarterPlayer.StarterCharacter | R6 | 7 | no | yes | nil nil nil nil |
| ServerStorage.DummyTemplates.Dummy3 | R15 | 16 | no | yes | nil nil nil nil |
| ServerStorage.DummyTemplates.Dummy2 | R15 | 16 | no | yes | nil nil nil nil |
| ServerStorage.DummyTemplates.Dummy1 | R15 | 16 | no | yes | nil nil nil nil |
| ServerStorage.LiegeNPCs.Hostile.ApacheGunman_2 | R6 | 49 | yes | no |  |
| ServerStorage.LiegeNPCs.Hostile.ApacheGunman_1 | R6 | 48 | yes | no |  |
| ServerStorage.LiegeNPCs.Hostile.ApacheLookout_2 | R6 | 52 | yes | no |  |
| ServerStorage.LiegeNPCs.Hostile.ApacheLookout_1 | R6 | 52 | yes | no |  |
| ServerStorage.LiegeNPCs.Hostile.ApacheBrawler_2 | R6 | 55 | yes | no |  |
| ServerStorage.LiegeNPCs.Hostile.ApacheBrawler_1 | R6 | 54 | yes | no |  |
| ServerStorage.LiegeNPCs.Hostile.ApacheKnife_2 | R6 | 54 | yes | no |  |
| ServerStorage.LiegeNPCs.Hostile.ApacheKnife_1 | R6 | 57 | yes | no |  |
| ServerStorage.LiegeNPCs.Named.Bourgmestre | R6 | 55 | yes | no |  |
| ServerStorage.LiegeNPCs.Named.ChefDeGare | R6 | 46 | yes | no |  |
| ServerStorage.LiegeNPCs.Named.AbbeSaintPaul | R6 | 62 | yes | no |  |
| ServerStorage.LiegeNPCs.Named.Patronne | R6 | 51 | yes | no |  |
| ServerStorage.LiegeNPCs.Named.Commissaire | R6 | 57 | yes | no |  |
| ServerStorage.LiegeNPCs.Named.ProofMaster | R6 | 47 | yes | no |  |
| ServerStorage.LiegeNPCs.Named.LouisDolne | R6 | 58 | yes | no |  |
| ServerStorage.LiegeNPCs.Bosses.BossApacheKing | R6 | 62 | yes | no |  |
| ServerStorage.LiegeNPCs.Bosses.BossFounder | R6 | 69 | yes | no |  |
| ServerStorage.LiegeNPCs.Bosses.BossButcher | R6 | 69 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.CitadelAndPolice.Gendarme | R6 | 63 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.CitadelAndPolice.PoliceAgent_2 | R6 | 48 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.CitadelAndPolice.PoliceAgent_1 | R6 | 45 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.CitadelAndPolice.Officer | R6 | 62 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.CitadelAndPolice.Soldier_2 | R6 | 60 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.CitadelAndPolice.Soldier_1 | R6 | 57 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.River.Bargeman_2 | R6 | 48 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.River.Bargeman_1 | R6 | 51 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.Barmaid_2 | R6 | 50 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.Barmaid_1 | R6 | 50 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.Laundress_2 | R6 | 54 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.Laundress_1 | R6 | 54 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.RailwayPorter_2 | R6 | 44 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.RailwayPorter_1 | R6 | 43 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.Hiercheuse_2 | R6 | 47 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.Hiercheuse_1 | R6 | 47 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.CoalHeaver_2 | R6 | 45 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.CoalHeaver_1 | R6 | 45 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.FoundryWorker_2 | R6 | 43 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.FoundryWorker_1 | R6 | 43 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.GunsmithJourneyman_2 | R6 | 50 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.EastBank.GunsmithJourneyman_1 | R6 | 50 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Coachman | R6 | 50 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Nun | R6 | 37 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Beggar_2 | R6 | 35 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Beggar_1 | R6 | 38 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Lamplighter | R6 | 49 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Urchin_2 | R6 | 40 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Urchin_1 | R6 | 40 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Newsboy_2 | R6 | 46 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Newsboy_1 | R6 | 46 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Student_2 | R6 | 45 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Student_1 | R6 | 43 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Lady_3 | R6 | 55 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Lady_2 | R6 | 55 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Lady_1 | R6 | 55 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Gentleman_3 | R6 | 49 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Gentleman_2 | R6 | 51 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Gentleman_1 | R6 | 50 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.MarketWoman_2 | R6 | 54 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.MarketWoman_1 | R6 | 54 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Botteresse_2 | R6 | 58 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.Botteresse_1 | R6 | 58 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.MarketVendor_2 | R6 | 57 | yes | no |  |
| ServerStorage.LiegeNPCs.Ambient.WestBank.MarketVendor_1 | R6 | 57 | yes | no |  |

## Tools

| Path | Handle | Parts | Scripts |
|---|---|---|---|
| StarterPack.ApacheRevolver | yes | 32 | 0 |
| ServerStorage.ApacheRevolver_v2_backup | yes | 13 | 0 |

## Lighting

- Technology = Enum.Technology.ShadowMap
- Brightness = 3
- Ambient = 0.27450982, 0.27450982, 0.27450982
- OutdoorAmbient = 0.27450982, 0.27450982, 0.27450982
- FogEnd = 100000
- GlobalShadows = true
- EnvironmentDiffuseScale = 1
- Children: Sky (Sky), SunRays (SunRaysEffect), Atmosphere (Atmosphere), Bloom (BloomEffect), DepthOfField (DepthOfFieldEffect), Liege1860Grade (ColorCorrectionEffect)

## Scripts

| Path | Class | Lines | Uses |
|---|---|---|---|
| Workspace.LiegeAmbience.AmbienceCore | ModuleScript | 278 | Lighting, Apache, Ambience, CollectionService |
| ReplicatedFirst.ApacheCinematic | ModuleScript | 349 | TweenService, Apache |
| ReplicatedFirst.ApacheIntro | LocalScript | 292 | TweenService, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheCombo | LocalScript | 110 | TweenService, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheWeapons | ModuleScript | 747 | Humanoid, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheMeleeFx | LocalScript | 193 | Raycast, TweenService, RemoteEvent, Humanoid, NPC, Apache, CollectionService |
| StarterPlayer.StarterPlayerScripts.ApacheSaveNotice | LocalScript | 68 | TweenService, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheTutorial | LocalScript | 443 | Raycast, TweenService, RemoteEvent, Humanoid, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheScoreboard | LocalScript | 218 | TweenService, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheCrates | ModuleScript | 489 | TweenService, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheMapClock | LocalScript | 78 | TweenService, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheTextStyle | LocalScript | 49 | Apache |
| StarterPlayer.StarterPlayerScripts.ApacheAudio | LocalScript | 138 | TweenService, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheCooldowns | LocalScript | 290 | TweenService, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheTownsfolkClient | LocalScript | 58 | RemoteEvent, Humanoid, Apache, CollectionService |
| StarterPlayer.StarterPlayerScripts.ApacheAmbienceClient | LocalScript | 56 | Lighting, Ambience, CollectionService |
| StarterPlayer.StarterPlayerScripts.ApacheJournal | LocalScript | 406 | TweenService, RemoteEvent, Apache |
| StarterPlayer.StarterPlayerScripts.ApachePerf | LocalScript | 71 | Ambience, CollectionService |
| StarterPlayer.StarterPlayerScripts.ApacheMouseLock | LocalScript | 70 | Humanoid, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheMovement | ModuleScript | 368 | Raycast, RemoteEvent, Humanoid, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheUI | ModuleScript | 2216 | TweenService, RemoteEvent, Lighting, Humanoid, Boss, Arena, Apache |
| StarterPlayer.StarterPlayerScripts.ApacheClient | LocalScript | 1737 | Raycast, TweenService, RemoteEvent, Humanoid, NPC, Boss, Apache, CollectionService |
| StarterPlayer.StarterCharacter.Animate | LocalScript | 586 | Animator, LoadAnimation, Humanoid |
| ReplicatedStorage.Apache.Poses | ModuleScript | 75 | Apache |
| ReplicatedStorage.Apache.WeaponGuide | ModuleScript | 67 | Apache |
| ReplicatedStorage.Apache.TutorialSteps | ModuleScript | 42 | Apache |
| ReplicatedStorage.Apache.MapData_Foundry | ModuleScript | 45 |  |
| ReplicatedStorage.Apache.Maps | ModuleScript | 12 | Apache |
| ReplicatedStorage.Apache.Keybinds | ModuleScript | 92 | Apache |
| ReplicatedStorage.Apache.MapData | ModuleScript | 90 | Apache |
| ReplicatedStorage.Apache.Config | ModuleScript | 489 | DataStore, NPC, Boss, Apache, LiegeNPCs |
| ServerScriptService.ApacheServer | Script | 1847 | PathfindingService, Animator, LoadAnimation, ProximityPrompt, Raycast, GetPartBoundsInBox, RemoteEvent, Humanoid, NPC, Boss, Apache, LiegeNPCs, CollectionService, SetNetworkOwner |
| ServerScriptService.DummyService | Script | 36 | Humanoid |
| ServerScriptService.ApacheEconomy | ModuleScript | 500 | RemoteEvent, DataStore, Humanoid, NPC, Boss, Apache |
| ServerScriptService.LiegeAmbience | Script | 126 | Lighting, Apache, Ambience, CollectionService |
| ServerScriptService.LiegeTownsfolk | Script | 143 | Animator, LoadAnimation, ProximityPrompt, RemoteEvent, Humanoid, NPC, Boss, Apache, LiegeNPCs, CollectionService |
| ServerScriptService.AvatarLooks | Script | 30 | Humanoid |
| ServerScriptService.ApacheMaps | ModuleScript | 158 | Humanoid, Apache |
| ServerScriptService.ApacheTutorial | ModuleScript | 455 | RemoteEvent, Humanoid, Apache |
| ServerStorage.LiegeDuelGenerator | ModuleScript | 991 | Apache, Ambience |
| ServerStorage.FoundryGenerator | ModuleScript | 181 |  |
| ServerStorage.LiegeNPCs.NPCCatalog | ModuleScript | 816 | NPC, Boss, Arena, Apache |
| ServerStorage.ApacheModPanel.ModPanelClient | LocalScript | 181 | TweenService, Apache |
| ServerStorage.DummyTemplates.Dummy3.Animate | LocalScript | 972 | Animator, LoadAnimation, Humanoid |
| ServerStorage.DummyTemplates.Dummy2.Animate | LocalScript | 972 | Animator, LoadAnimation, Humanoid |
| ServerStorage.DummyTemplates.Dummy1.Animate | LocalScript | 972 | Animator, LoadAnimation, Humanoid |
| TestService.RobloxLSP_Settings | ModuleScript | 7 |  |
