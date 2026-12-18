# Hopstorm

A competitive vertical jumper for Roblox. Bounce up a seeded sky tower, outclimb the rising Squall, and be the last Hopper standing. Skill decides every match: everyone gets the same physics, platforms, hazards and power-ups. Robux only buys looks.

This repo is a [Rojo](https://rojo.space) project. All game code is Luau in `src/`.

## Open it in Roblox Studio

You need Roblox Studio and Rojo 7 (CLI + Studio plugin).

1. Install the Rojo Studio plugin if you haven't: run `rojo plugin install`, or get "Rojo" from the Creator Store.
2. Clone this repo and start Rojo in the repo folder:
   ```sh
   git clone https://github.com/ggyss/SWARMSWARM.git
   cd SWARMSWARM
   rojo serve
   ```
3. In Studio, create a new **Baseplate** place.
4. Open the **Plugins** tab, click **Rojo**, then **Connect**. The scripts appear under ReplicatedStorage, ServerScriptService and StarterPlayer.
5. Press **Play**. You spawn in the lobby; after a 15 s intermission the race starts.

Offline option: `rojo build -o Hopstorm.rbxlx`, then open `Hopstorm.rbxlx` in Studio.

### Saving progress in Studio

DataStores only work in a published place with API access on: **File > Publish to Roblox**, then **Game Settings > Security > Enable Studio Access to API Services**. Without that the game still runs, but profiles live in memory and the HUD tells you nothing will save.

### Testing with several players

**Test** tab > **Clients and Servers** > pick 2 to 4 players > **Start**. Each window is one player. Ranked turns on with 4+ players (and only for accounts at level 10+ and 7+ days old, so test matches stay casual).

## Controls

| | PC | Mobile | Console |
|---|---|---|---|
| Steer | A / D or arrow keys | Hold left / right half of the screen | Left stick or D-pad |
| Action (use Bubble Shield) | Space | Action button | A |
| Spectate next / previous (when out) | E / Q | | R1 / L1 |

You bounce automatically. Falling off the bottom of the screen, touching the Squall, or touching a lethal hazard ends your run.

## How it works

**Authority.** The server picks a fresh 32-bit seed per match. Every client builds the identical tower from that seed (`Maps/TowerGenerator`), so the tower is never replicated. Clients send only inputs: one small number per 60 Hz tick (steer and Action), batched at 20 Hz. The server re-simulates every racer with the same code (`Shared/Sim`), so heights, pickups, eliminations and placements come from the server, never from the client. A client cannot send a position, speed, score or currency.

**Feel.** The client predicts its own Hopper with the same simulation for instant response, keeps an input history, and when a 10 Hz server snapshot disagrees it rewinds to the snapshot and replays its inputs. Other racers are drawn from 10 Hz world packets, interpolated 120 ms back.

**Lag and cheats.** If a client's inputs are more than 0.5 s late, the server fills the gap with the last steer (no Action), so lag-switching can't freeze time. Inputs more than 12 ticks in the future are dropped (speed hacks). Both get corrected on the client by the next snapshot. A version handshake (`PHYSICS_VERSION`) kicks stale clients. Racers are recorded at 10 Hz on the server for replays and evidence.

**Match flow** (`server/MatchService`): Waiting > Intermission (15 s) > Countdown (3 s, input locked) > Racing (3:00 max) > Results (10 s). Placement is elimination order; survivors at the timer are ranked by height; same-tick eliminations are ordered by height. Leaving mid-race counts as elimination at your current height.

## File map

```
default.project.json          Rojo tree
src/shared/                   ReplicatedStorage.Shared
  Config.luau                 match timings, camera, Squall, rewards, DataStore names
  Sim.luau                    deterministic 60 Hz movement, landing, pickups, hazards, Squall
  Remotes.luau                all RemoteEvents / RemoteFunctions
  ProductIds.luau             Robux Developer Product IDs (fill these in)
  Maps/BiomeConfig.lua        physics + biome/platform/hazard tuning   (maps thread)
  Maps/TowerGenerator.lua     seeded tower generator                   (maps thread)
  Competitive/CompetitiveConfig.lua, Rating.lua   ranked tiers, Glicko rating (competitive thread)
  Competitive/Progress.luau   post-match progress report: rank bar, personal bests, near misses
  Competitive/Highlights.luau live moments: lead changes, Final 3, overtakes, clutch escapes
  Cosmetics/Catalog.json      87 cosmetics, crate odds, products       (cosmetics thread)
  Cosmetics/init.luau         catalog lookups, earn rules, crate pools
  Cosmetics/Looks.luau        placeholder colours for skins and effects
src/server/                   ServerScriptService.Server
  Main.server.luau            boot, handshake, report button
  MatchService.luau           match loop, input re-simulation, results, rating, rewards
  DataService.luau            profiles with session lock, pin-until-results for leavers
  ShopService.luau            Sparks shop, equip, Sky Crate, Robux receipts
  LeaderboardService.luau     global boards + small boards (server, friends, country, tier, today)
  LobbyBuilder.luau           placeholder lobby + leaderboard boards
src/client/                   StarterPlayerScripts.Client
  Main.client.luau            wiring
  RaceClient.luau             prediction, reconciliation, interpolation, camera
  TowerView.luau              streams the tower near the camera
  HopperView.luau             Hopper model, trail, puffs, name plate
  Input.luau                  keyboard, touch, gamepad
  UI.luau                     HUD, results, shop, settings
  Celebrations.luau           highlight banners, "Your match" card, rank-up screen, lobby rank card
  Boards.luau                 leaderboards panel (BOARDS button in the lobby)
tests/                        headless simulation test (Luau CLI)
```

The files marked with a thread are owned by those design threads. To update them, copy the new version over the old one; the code reads them as data.

## Tuning

- **Movement:** `Maps/BiomeConfig.lua` > `Physics` (bounce 60, gravity 120, air speed 30, accel 180, width 40). Bump `PHYSICS_VERSION` in `CompetitiveConfig.lua` when you change it.
- **Match:** `Config.Match` (set `MinPlayers = 2` or more before publishing).
- **Squall speed:** `Config.Squall`.
- **Rewards:** `Config.Rewards`.

## Monetization setup (cosmetic only)

1. In the Creator Dashboard, create a Developer Product for each Robux item you want to sell (Storm Pass, Hopper bundle, Starter Pack, and catalog items with a Robux price).
2. Paste each product ID into `src/shared/ProductIds.luau`.
3. Until an ID is set, live servers show "Coming soon" and Studio grants the item for free so you can test the flow.

Receipts are idempotent: each purchase ID is saved in the player's profile before the purchase is confirmed, so a retry can't grant twice. Sky Crates cost Sparks only, never Robux.

## Brainrot vibe and comeback hooks

Design: `/mnt/project-files/retention/RETENTION_DESIGN.md` (project files).

- **Brainrot (client, presentation only):** `src/client/Brainrot.luau`. Gus the Gust's callouts, combo meter, Lord Drizzlebottom's near-miss lines, 100 m milestones, screen shake, confetti, Honk Week honks, Rainbow Squall. Reduce Effects turns off shake, flashes and confetti.
- **Comeback hooks (server):** `src/server/RetentionService.luau` + `src/shared/Retention/RetentionLogic.luau`. Daily streak with Streak Freezes and a soft landing (a broken streak keeps half), 3 daily quests with a free reroll, 5 weekly quests, a 4-week rotating event, first win of the day, welcome-back gift, Sticker Book (24 stickers), in-server friend revenge, and a Daily Tower (every 4th unranked match uses today's worldwide seed).
- **UI:** `src/client/RetentionUI.luau`. Streak badge, QUESTS panel, "Gus's Hype Report" card beside the results, break nudge after 90 minutes.
- **Tuning:** every number and line is in `src/shared/Retention/RetentionConfig.luau`. Voice SFX slots are empty strings until you upload original audio (Creator Dashboard > Audio) and paste the `rbxassetid://` ids.
- Nothing in this layer can be bought. No Robux streak repair, reroll, skip or booster.

## Run the headless test

With the [Luau CLI](https://github.com/luau-lang/luau/releases):

```sh
python3 tests/bundle.py . tests/sim_bot.luau /tmp/out.luau && luau /tmp/out.luau
python3 tests/bundle.py . tests/retention_test.luau /tmp/rt.luau && luau /tmp/rt.luau
```

It checks input encoding, that a full replay of recorded inputs reproduces the exact same state (with a serialize round-trip mid-run), and runs a simple bot up 20 seeds.

## Not built yet

- Lobby place + match place split with a MemoryStore matchmaker (single place for now)
- Sprint, Endless Solo and Daily Climb modes (the generator already supports them)
- Emotes, lobby pets and results poses (buyable and equippable, not drawn yet)
- Real Hopper meshes, sounds, music, and the Basecamp lobby art
- Storm Pass track, daily challenges, saved replays and time-trial verification

## "I could be the best"

Every match should leave a player feeling closer to the top, even a bad one.

- **Your match card** on the results screen: a positive headline (promotion, victory, new personal best, podium, or "You outlasted 3 Hoppers"), an animated RP bar with "12 RP to Gale I", up to three personal-best chips (best height, best finish, longest win streak, peak rank, above your average, best today, closest Squall escape) and near-miss lines ("1.4 m from 2nd", "Outlasted by 0.8 s for 3rd", "3 m off your best").
- **Rank-up screen** on every division promotion and when placements reveal your rank, with confetti (off with Reduce Effects).
- **Live highlights** on the left during a race: lead changes, Final 3 / Final 2, your own overtakes into the top 3, clutch Squall escapes, and "New personal best height!" the moment you pass your record. Results show a **play of the match**.
- **Small leaderboards** (BOARDS button): This server, Friends, your Country, your Tier, Today, World. Each tells you your spot or exactly how far you are from the next one.
- **Lobby rank card**: RP bar to the next division, win streak, today's best, best height.

Logic lives in `Competitive/Progress.luau` and `Competitive/Highlights.luau` (pure, no Roblox APIs). Test them with `pip install lupa && python3 tests/progress_test.py`.
