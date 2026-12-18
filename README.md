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
   git switch hopstorm-sky-garden
   rojo serve
   ```
3. In Studio, create a new **Baseplate** place.
4. Open the **Plugins** tab, click **Rojo**, then **Connect**. The scripts appear under ReplicatedStorage, ServerScriptService and StarterPlayer.
5. Press **Play**. Explore the lobby for as long as you like. Choose **Join Race** for multiplayer or **Solo** to start your own run.

Offline option: `rojo build -o Hopstorm.rbxlx`, then open `Hopstorm.rbxlx` in Studio.

### Saving progress in Studio

DataStores only work in a published place with API access on: **File > Publish to Roblox**, then **Game Settings > Security > Enable Studio Access to API Services**. Without that the game still runs, but profiles live in memory and the HUD tells you nothing will save.

### Testing with several players

**Test** tab > **Clients and Servers** > pick 2 to 4 players > **Start**. Each window is one player. Ranked turns on with 4+ players (and only for accounts at level 10+ and 7+ days old, so test matches stay casual).

### Public races

* **Join Race** adds you to this server's queue. The second player starts the timer. Leaving the queue cancels the timer if fewer than two players remain.
* **Invite** opens the Roblox friend picker where supported. Friends still choose whether to queue.
* **Solo** leaves the public queue and starts a separate run. Toggle Daily Summit first to try the daily course alone.
* Results return you to the lobby. **Join next public race** opts you in for the next group after results.
* Each server can host several races. Only the players in a heat receive its simulation packets. The live board in the garden shows the highest active climber.

To test isolation, start four clients. Leave one in the shop, start a solo run on the second, and queue the other two. Check that the shop stays open while the two groups race. Disconnect one queued player before launch and verify that the countdown stops. Join again to restart the timer.

## Daily Summit and Sky Rush

Turn on **Daily Summit** in the lobby to vote for today's unranked tower. A strict majority of entrants in your heat selects it. A tie starts a standard race. Your vote persists until you toggle it off or leave. The seed refreshes at 00:00 UTC. A race crossing midnight keeps its original course.

* Beat the gold marker to set a record. Daily races use your best for that day. Up to three friends in the same race can have flags on the left.
* Replay the daily course to race your best run from this session. The translucent ghost hides during overlap and with reduced effects. Only scores are saved across sessions.
* Land on successively higher platforms to build Sky Rush. Five, ten and fifteen landings unlock Glowbud, Dawnwing and Starcrest. Equip them in the shop. No purchase is required.
* Weather warnings start at 25 seconds. Updraft raises jumps, Feather mist slows falls, and Moon tide changes both. Each event lasts ten seconds after four seconds of warning.
* The red floor advances after four seconds. The camera never earns points.

## Controls

| | PC | Mobile | Console |
|---|---|---|---|
| Steer | A / D or ← / → | Hold left / right half of the screen | Left stick or D-pad |
| Look up / down | W / S or ↑ / ↓ | — | Right stick or vertical D-pad |
| Action (use Bubble Shield) | Space | Action button | A |
| Spectate next / previous (when out) | E / Q | | R1 / L1 |

You bounce automatically. Falling off the bottom of the screen, touching the Squall, or touching a lethal hazard ends your run.

## How it works

**Authority.** The server selects a fresh seed for regular races and a shared UTC seed for Daily Summit. Every client builds the identical tower from that seed (`Maps/TowerGenerator`), so the tower is never replicated. Clients send only inputs: one small number per 60 Hz tick (steer and Action), batched at 20 Hz. The server re-simulates every racer with the same code (`Shared/Sim`), so heights, pickups, eliminations and placements come from the server, never from the client. A client cannot send a position, speed, score or currency.

**Feel.** The client predicts its own Hopper with the same simulation for instant response, keeps an input history, and when a 10 Hz server snapshot disagrees it rewinds to the snapshot and replays its inputs. Other racers are drawn from 10 Hz world packets, interpolated 120 ms back.

**Lag and cheats.** If a client's inputs are more than 0.5 s late, the server fills the gap with the last steer (no Action), so lag-switching can't freeze time. Inputs more than 12 ticks in the future are dropped (speed hacks). Both get corrected on the client by the next snapshot. A version handshake (`PHYSICS_VERSION`) kicks stale clients. Racers are recorded at 10 Hz on the server for replays and evidence.

**Match flow.** Two players start a 12-second public queue timer. Eight fill a heat immediately. Each group gets a three-second countdown and up to three minutes to race. Placement follows elimination order. Height decides ties and the order of survivors. Leaving mid-race counts as elimination at your current height.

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
  Cosmetics/Catalog.json      87 cosmetics, crate odds, products       (cosmetics thread)
  Cosmetics/init.luau         catalog lookups, earn rules, crate pools
  Cosmetics/Looks.luau        placeholder colours for skins and effects
src/server/                   ServerScriptService.Server
  Main.server.luau            boot, handshake, report button
  MatchService.luau           opt-in lobby and concurrent race groups
  Heat.luau                   isolated simulation, results, rating and rewards
  DataService.luau            profiles with session lock, pin-until-results for leavers
  ShopService.luau            Sparks shop, equip, Sky Crate, Robux receipts
  LeaderboardService.luau     global boards (wins, best height, RP)
  LobbyBuilder.luau           floating garden + leaderboard boards
src/client/                   StarterPlayerScripts.Client
  Main.client.luau            wiring
  RaceClient.luau             prediction, reconciliation, interpolation, camera
  TowerView.luau              streams the tower near the camera
  HopperView.luau             Hopper model, trail, puffs, name plate
  Input.luau                  keyboard, touch, gamepad
  UI.luau                     HUD, results, shop, settings
tests/                        headless simulation test (Luau CLI)
```

The files marked with a thread are owned by those design threads. To update them, copy the new version over the old one; the code reads them as data.

## Tuning

- **Movement:** `Maps/BiomeConfig.lua` > `Physics` (bounce 60, gravity 120, air speed 30, accel 180, width 40). Bump `PHYSICS_VERSION` in `CompetitiveConfig.lua` when you change it.
- **Match:** `Config.Match` (set `MinPlayers = 2` or more before publishing).
- **Squall speed:** `Config.Squall`.
- **Rewards:** `Config.Rewards`.

## Monetization setup (cosmetic only)

1. In the Creator Dashboard, create a Developer Product for each Robux item you want to sell (the cosmetic starter pack and selected catalog items). The pass and Hopper bundle are disabled.
2. Paste each product ID into `src/shared/ProductIds.luau`.
3. Until an ID is set, live servers show "Coming soon" and Studio grants the item for free so you can test the flow.

Receipts are idempotent: each purchase ID is saved in the player's profile before the purchase is confirmed, so a retry can't grant twice. Sky Crates cost Sparks only, never Robux.

## Run the headless test

With the [Luau CLI](https://github.com/luau-lang/luau/releases):

```sh
for test in sim_bot progression scroll summit queue; do
  python3 tests/bundle.py . tests/$test.luau /tmp/out.luau && luau /tmp/out.luau || exit 1
done
```

It checks input encoding, that a full replay of recorded inputs reproduces the exact same state (with a serialize round-trip mid-run), and runs a simple bot up 20 seeds.

## Not built yet

- Lobby place + match place split with a MemoryStore matchmaker (single place for now)
- Sprint, Endless Solo and Daily Climb modes (the generator already supports them)
- Emotes, lobby pets and results poses (buyable and equippable, not drawn yet)
- Playtest the procedural Hopper art and adaptive soundtrack across devices
- Storm Pass track, daily challenges, saved replays and time-trial verification
