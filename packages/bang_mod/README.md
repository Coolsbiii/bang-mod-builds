# Bang-Mod

An adult mod for **Vodka Continued 1.1.x** (GTA VI `1.0.2.1` on PC via VODKA). It runs as a
VISE package: a body studio with jiggle physics for Lucia, sweat and oil looks, and a hot-scene
director that plays positions and dirty talk with Jason, Lucia or any NPC you aim at — including
taking them back to your home spot.

Nothing edits a game file. Every effect goes through VISE's Lua API and the game's own natives.

## What it does

- **Body Studio (Alt+B)** — scale overrides on the player ped's skeleton through
  `vise.anim.pose` (the verified 1.0.2.1 AnimPose pass):
  - bust size, fake / bolt-on mode, ass size, waist; the game's own leaf jiggle bones are
    probed at runtime (`SEC_L/R_Full_Breast`, `BM_L/R_Breast`, `MH_L/R_Butt`, `BM_L/R_Butt`,
    `BM_pelvisRear`) so only the bust and butt actually scale — spine and pelvis are left
    alone, which keeps the legs and head their normal shape;
  - **jiggle physics**: a real spring (stiffness + damping) driven by the ped's vertical
    acceleration and ground speed, applied as a scale pulse on the bust and butt bones, with
    idle breathing as a small upper-spine tilt on top;
  - presets: **Natural** (Alt+1), **Bolt-On** (Alt+2), **Pornstar** (Alt+3), Bubble, Petite.
  - A rig without the leaf bones keeps its natural shape instead of scaling the spine.
- **Looks** — **sweaty** (Alt+W) and **oiled up** (Alt+O) through the game's ped sweat and
  wetness natives, re-applied twice a second so the game's own decay doesn't strip it.
- **Hot scenes (Alt+F)** — with the ped you aim at (Jason, Lucia, or anyone) or the last partner
  you used:
  - the partner is parked on the same spot and heading as you; the paired clip's own root
    keys place both actors;
  - the entire converted pack catalog (25 VISF packs, 196 positions — every clip the packs
    ship, see `scripts/lib/catalog.luau`) plus the two stock tease positions (Twerk Tease,
    Private Dance); Alt+N cycles, auto-cycle walks them on a timer;
  - the clips are `.zcd` dictionaries built from VISF `.panim` packs and streamed by VISE
    from `mods/stream/addon/`; if a dictionary is missing for any reason the position falls
    back to a stock stand-wait scenario so it is never dead air;
  - a heat meter climbs while a scene runs (shown in the HUD); at 100 the scene finishes with a
    line and a sweat spike;
  - dirty talk shows as subtitles (toggleable).
- **Tease any NPC (Alt+T)** — aim at a ped and press Alt+T for the tease poses and lines.
- **Solo dance (Alt+D)** — the twerk tease on the player ped alone.
- **Home** — **Alt+H** saves where you are standing as home; **Alt+Y** takes the ped you aim at
  (or your last partner) back to that spot and starts a scene there.
- **HUD** — a small panel top-right: phase, body state, sweat/oil, heat bar, current position.
- **Studio window** — a **Bang-Mod Studio** window in VISE's overlay menu with real sliders for
  every number (bust, ass, nipples, waist, jiggle strength/speed, sweat, oil, scene speed),
  the body/looks/scene toggles and preset and scene buttons.
- **Climax now (Alt+E)** — jumps the heat meter to the finish.
- **Partner body studio** — the same body studio is applied to the ped you are in a scene with
  (toggleable), so both peds bounce.
- **Aimed body studio (Alt+X)** — the same sliders and presets applied to the ped you aim at
  (Lucia, a story character, any NPC, a summoned guest). The last aimed ped keeps the studio
  and its jiggle until Alt+X goes off or Alt+R resets.
- **Auto-cycle (Alt+A)** — cycles positions on a timer (4–60 s, default 12) and opens a fresh
  round after a finish, hands-free.
- **Summon (Alt+U)** — calls over the next model from the game's own 1.0.2.1 ped catalog
  through VISE's spawn builtin (`VISE::_CREATE_PED`) and finds them at the spot with
  `VISE::_POOL_FIND_NEAREST`: Nudist, Nudist Hippie, Nudist Swinger, Nudist Milf, Beach Babe,
  Sugar Baby, Twerk Tourist, Bikini Car Wash, Dancer, Starlet (exact catalog names and model
  hashes). They spawn in front of you and a scene starts the moment they appear. The last one
  is dismissed with the rest on reset / unload.
- **Reset (Alt+R)** — stops the scene, clears every bone override and look, restores stock
  proportions.

All settings persist through VISE storage (`packages` data file) across restarts. Other scripts
can drive the mod through exports: `bang_mod.scene.start`, `bang_mod.scene.stop`,
`bang_mod.preset`, `bang_mod.heat`.

## Requirements

- **Vodka Continued 1.1.x** with **VISE** installed. The launcher can fetch VISE itself
  (Settings → Game → Quit Game in the pause menu turns it on), or install VISE from
  <https://github.com/letilav0/VISE/releases> (`Install-VISE.cmd`, runner bundle).
- The **VISE Menu** plugin (`vise-menu.asi`, part of the standard VISE install) for the in-game
  menu page. Hotkeys, HUD and everything else work without it.

## Install

**Windows, one download:** grab `Bang-Mod.zip` from the public CI mirror and extract it into your
Vodka Continued folder so that `packages\bang_mod` lands beside `vodka-continued.exe`:

<https://github.com/Coolsbiii/bang-mod-builds/releases/latest/download/Bang-Mod.zip>

1. Close the game and the launcher.
2. Extract **everything** from `Bang-Mod.zip` into the runner folder (the one holding
   `vodka-continued.exe`): `packages\bang_mod`, `anim\bang_mod@*.zcd` and `install.ps1`.
   The `anim` files go to `mods\stream\addon\` — the installer does this for you:

   ```powershell
   .\install.ps1 -Runner "F:\Games\VODKA" -Force
   ```

   It copies `packages\bang_mod` into `VODKA\packages\bang_mod` and every `anim\*.zcd` into
   `VODKA\mods\stream\addon\`. Restart the game after adding new clip files; VISE's VFS scans
   `mods\stream` at start.

3. Start `vodka-continued-launcher.exe`, open **Mods**, confirm **Bang-Mod** is switched on,
   then **Play**.
4. In game press **F4** (VISE Menu) → **Extensions & Custom Menus** → **Bang-Mod** for the
   toggles and buttons. Watch the VISE log for `bang_mod:` lines.

## Controls

| Keys | Action |
| --- | --- |
| Alt+B | Body Studio on / off |
| Alt+G | Jiggle physics on / off |
| Alt+1 / Alt+2 / Alt+3 | Presets: Natural / Bolt-On / Pornstar |
| Alt+4 / Alt+5 | Presets: Bubble / Petite |
| Alt+O | Oiled up on / off |
| Alt+W | Sweaty on / off |
| Alt+F | Start / stop a scene with the ped you aim at (or your last partner) |
| Alt+T | Tease the ped you aim at (Alt+D: solo twerk dance) |
| Alt+U | Summon someone (next catalog model) and start a scene |
| Alt+N | Next position (198 of them) |
| Alt+X | Body studio on the ped you aim at (Lucia, anyone) on / off |
| Alt+K | Jump to the next chapter's story flow node (needs free roam) |
| Alt+E | Climax now (jump the heat meter to the finish) |
| Alt+A | Auto-cycle positions on / off |
| Alt+H | Set home here |
| Alt+Y | Take the aimed ped home and start |
| Alt+R | Reset everything |

Aim with the game's own targeting (mouse aim or lock-on) before pressing Alt+F / Alt+T / Alt+Y.

## Adding your own animations

Clip dictionaries are compiled from VISF `.panim` files with `tools/panim2vanim.py`
(+ `tools/stream-anim/zcd_write.py` from VISE):

```powershell
python tools\panim2vanim.py --panim <packs>\<clip>.panim --slug <act> --out <runner>\mods\stream
```

That writes `mods\stream\addon\bang_mod@<act>_0.zcd` (actor 0, the lead) and
`bang_mod@<act>_1.zcd` (actor 1, the partner), each under the ClipStore size cap. Then add an
entry to `Anim.POSITIONS` in `packages/bang_mod/scripts/lib/anim.luau`:

```lua
paired("<act>", 12.0) -- source slug, heat rate per second
```

or a stock-scenario position without `source` (see the two tease entries: `spacing` /
`lateral` / `spacing_z` place the partner in front of the player in the player's frame).
Save the file; VISE hot-reloads the package while the game runs.

## Files

```text
packages/bang_mod/
  vise.mod.json            VISE package manifest ("vise.mod.v1", version 1.7.0)
  scripts/main.luau        entry: tick loop, hotkeys, menu hooks, cleanup
  scripts/lib/core.luau    safe native wrappers, placement math
  scripts/lib/config.luau  defaults, storage, presets, home
  scripts/lib/body.luau    body studio + jiggle springs (leaf jiggle bones only)
  scripts/lib/looks.luau   sweat and oil
  scripts/lib/anim.luau    positions and clip/scenario playback
  scripts/lib/scene.luau   scene director, heat, dirty talk
  scripts/lib/npc.luau     aimed-ped pickup and home spot
  scripts/lib/menu.luau    vise-menu page, overlay studio window, HUD
  tests/bang_mod.test.luau offline tests driven through VISE's fake game
anim/                      compiled clip dictionaries (installed to mods/stream/addon)
tools/panim2vanim.py       VISF .panim -> VISE .zcd clip dictionary converter
tools/stream-anim/         VISE's zcd_write.py (clipStore RSC8 writer)
.github/workflows/mod-tests.yml  CI: vise-mod-test + strict Luau validator
install.ps1                copies the package and clip dictionaries into a runner folder
```

## Tests

`packages/bang_mod/tests/bang_mod.test.luau` drives the real package entry through VISE's
offline fake game (`vise-mod-test`): load, placement math, Alt+B body toggle, Alt+W sweat
reaching `PED::SET_PED_SWEAT` then clearing, presets and their storage persistence, Alt+D dance,
Alt+A auto-cycle, Alt+F scene start against an aimed ped, Alt+N cycling the position, Alt+E
finish, Alt+H/Alt+Y home, and scene stop. The workflow in `.github/workflows/mod-tests.yml`
runs them with `letilav0/VISE/.github/actions/mod-test` and runs the strict Luau validator
against the 1.0.2.1 native catalog (the package is staged as a flat scripts folder with VISE's
`menu_bridge` beside it, because the validator does not resolve `@/` package requires).

## Notes and limits

- Built against the VISE Luau API (`vise.anim.pose`, `vise.anim.play`, `vise.subtitle`,
  `vise.storage`, `vise.input`, `vise.ui`, `vise.menu`) and the GTA VI `1.0.2.1` native catalog.
  It was written without a Windows machine to run it on: the first launch is the first test.
- The body studio scales only the skeleton's leaf jiggle bones (`SEC_L/R_Full_Breast`,
  `BM_L/R_Breast`, `MH_L/R_Butt`, `BM_L/R_Butt`, `BM_pelvisRear`); scaling a spine or pelvis
  would scale the whole limb chain under it (that was the "legs going sideways" bug in 1.6).
  If a rig has none of those names the probe logs `bones: bust=0/0 ass=0/0` and leaves it alone.
- Clip positions need `mods\stream\addon\bang_mod@*.zcd` (copy the `anim` folder with the
  package) and one game restart after they are added, because VISE's VFS scans `mods\stream`
  at start. Missing dictionaries fall back to a stock stand-wait scenario and the log line
  `position <id>: stock / stock` says so.

## First-run checklist (on your PC)

1. Close the game and the launcher. Install VISE if you have not (the launcher can fetch it, or
   use <https://github.com/letilav0/VISE/releases>).
2. Extract `Bang-Mod.zip` into the runner folder (the one holding `vodka-continued.exe`). Check
   that `packages\bang_mod\vise.mod.json` is there.
3. Start `vodka-continued-launcher.exe` → **Mods** → Bang-Mod is switched on → **Play**.
4. In the VISE log look for `bang_mod: Bang-Mod loaded.` and the body-studio probe line
   `bang_mod: bones: bust=.. ass=.. nip=.. waist=..` (or `vise.anim.pose unavailable`).
5. Stand in the open and press **Alt+U** — a catalog model spawns in front of you, a scene
   starts, subtitles talk and the HUD shows the heat bar.
6. **Alt+N** next position, **Alt+E** climax, **Alt+O** oil, **Alt+W** sweat, **Alt+1/2/3**
   presets, **Alt+G** jiggle, **Alt+R** reset.
7. Aim at someone (mouse aim) and press **Alt+F** (scene) or **Alt+T** (tease); **Alt+H** sets
   home, **Alt+Y** takes them there.
8. Open **F4 → Extensions & Custom Menus → Bang-Mod** for the toggles, or the VISE overlay menu
   for the **Bang-Mod Studio** slider window.
9. If a body/pose feature does nothing, the log line tells you why: `bones: bust=0` means the
   rig had none of the candidate names and it fell back; `vise.anim.pose unavailable` means the
   VISE build is older than the anim pose service.

## Changelog

- **2.0.0** — every clip in the 25 VISF packs compiled (196 positions across 25 packs, 392
  `.zcd` dictionaries, `scripts/lib/catalog.luau` names + heat per position); aimed body
  studio (Alt+X) for Lucia/any NPC; menu toggle + slider window entry for it; converter keeps
  going when a pack ends a few bytes short.
- **1.7.0** — 36 real paired clip positions compiled from VISF `.panim` packs into VISE `.zcd`
  dictionaries (`anim/`, installed to `mods/stream/addon`); body studio moved to the game's
  real leaf jiggle bones so legs and spines no longer distort; scene director parks clip
  actors on one origin and keeps them placed.
- **1.6.0** — Summon (Alt+U) through VISE's tracked spawn with 10 catalog models (nudist,
  beach, dancer...).
- **1.5.0** — a running scene raises sweat with the heat meter on both peds.
- **1.4.0** — Lap Dance and Reverse Cowgirl positions; 11 positions total.
- **1.3.0** — solo dance (Alt+D); tests cover storage persistence.
- **1.2.0** — partner body studio and per-ped body state; auto-cycle (Alt+A).
- **1.1.0** — overlay Studio window with sliders; Alt+4/5 presets; Alt+E climax;
  exports; offline tests and CI.
- **1.0.0** — first release: body studio, jiggle springs, looks, scenes, NPC
  pickup, home, menu page, HUD, hotkeys.

## License

MIT. See `LICENSE`.
