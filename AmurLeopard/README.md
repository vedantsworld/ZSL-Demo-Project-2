# Lineage of the Amur: Sanctuary Run

A narrative arcade survival / stealth game for **Godot 3.5+** (built and verified
on 3.6.2). Pure GDScript, **zero external assets** — every sprite, texture and
background is generated procedurally at runtime in [`scripts/Art.gd`](scripts/Art.gd).

Open the folder in Godot 3 and press Play, or:

```sh
godot --path .
```

## Controls

| Key | Action |
|---|---|
| `WASD` / arrows | Move (8-directional) |
| `Shift` | Sprint — drains stamina, and makes you loud |
| `Q` / `E` | Scent vision — reveals prey trails (Act 1) and wire snares (Act 3) |
| `Space` / `F` | Interact — pounce, carry, feed, disarm |
| `Ctrl+R` | Restart the whole run |

## Structure

The run is three un-backtrackable acts capped by a scoring epilogue, wired
through a `GameManager` autoload and a fade router in `Main.gd`.

| Act | Window | Setting | Core loop |
|---|---|---|---|
| I — The First Winter | 0–35 min | Snow, pines, cool blues | Hunt prey, haul carcasses to the den, keep the cub warm |
| II — The Migration | 35–70 min | Greys, caution yellow, mud | Cross highways, dodge logging machinery, slip past searchlights |
| III — The Sanctuary Run | 70–105 min | Deep shadow, border zone | Disarm snares, evade poacher patrols, cross the spotlit river |
| Epilogue | 105–120 min | Spring | Dynamic population tally |

**Act 1** runs exactly 7 in-game days at 5 real minutes per day. Three carcasses
grow the cub one stage; two stages (6 hunts) reach Independent. Prey always
spawns 200–400px from the den, so there is no aimless searching. Warmth drains
faster at night and during the day-3 and day-6 blizzards, and staying near the
den slows the loss — so hunting far and lingering both cost you.

**Act 2** and **Act 3** never end a run on death. Getting hit or caught costs
ground and *time*, and time is the real currency — it feeds the epilogue bonus.

## Scoring

```
Final_Population = 40
                 + (30 * (1 if not cub_mortality else 0))
                 + (traps_destroyed * 5)
                 + Remaining_Time_Bonus
```

`Remaining_Time_Bonus` is minutes left against a **120-minute** budget, capped at 40.
Reaching **150** delists the species.

The 120-minute reference is deliberate: measured against the 105-minute act
total instead, a flawless run that used every act's full timer would score 140
and still lose, making the threshold unreachable for a thorough player. Against
120, a complete 105-minute run lands on 155, while losing the cub (−30) or
leaving ~3 snares armed (−15) is enough to cost the victory. There are several
routes to 150 — fast and sloppy, or slow and thorough — but not one that
ignores the cub.

## Architecture

```
Main.tscn              root; Main.gd is the router (Tween fades, builds acts in code)
scripts/
  GameManager.gd       autoload: current_act, cub_mortality, traps_destroyed,
                       population_score, time_elapsed, scoring, input registration
  Art.gd               every texture, built pixel-by-pixel into ImageTexture
  Palette.gd           the constrained retro palette, banded per zone
  Player.gd            LeopardPlayer — shared KinematicBody2D for all three acts
  Watcher.gd           reusable human threat: patrol/sweep, light cone, detection
  HUD.gd               CanvasLayer: timer, day, objective, detection + stamina meters
  MainMenu.gd  Act1.gd  Act2.gd  Act3.gd  Epilogue.gd
  Act1BG.gd  Act2BG.gd  Act3BG.gd     static ground, drawn once
  Shot.gd              dev-only screenshot harness (see below)
```

Notes worth knowing before editing:

- **Sprites are authored facing right** and rotated by the owning node, so one
  texture covers all 8 directions. `flip_v` keeps them upright when facing left.
- **Depth uses `YSort`, not `z_index`.** Act 2's world is 4300px tall and
  `z_index` clamps at ±4096, so y-based z-indexing errors out. Tree sprites get
  a pivot `offset` so their trunk base is the sort point.
- **A parent `Node2D`'s `_draw` renders *behind* its children.** Overlays that
  must sit on top (scent trails, epilogue panels) either live in their own
  high-`z_index` node or are drawn as textures inside the parent's `_draw`.
- **`draw_string` anchors at the baseline**, not the top — y values are the
  bottom of the text.
- `Art.outline()` collects edge pixels *before* writing any; writing during the
  scan makes each new outline pixel count as solid and floods the sprite.
- Godot 3 gotcha: `abs()` returns a float, so `int(abs(x)) % n`, never
  `abs(x) % n`.

## Dev flags

```sh
godot --path . --act=act2                    # boot straight into an act
godot --path . --shot=/tmp/a.png --shot-after=120   # grab frame 120 and quit
```

`--act` skips replaying earlier acts. `--shot` (via `Shot.gd`) was used to
verify the procedural art without a human at the keyboard; both are harmless in
a normal run.
