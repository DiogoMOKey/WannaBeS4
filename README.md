# VOLTLINE

A free-for-all aerial arena shooter in Godot 4.8 (GDScript). You against four bots, five-minute matches.
Characters are built on CC0 base models.

## Getting started (Windows)

The Godot binaries and the built game pack are not in the repository.

1. Clone the repository.
2. Download [Godot 4.8 stable](https://github.com/godotengine/godot/releases/tag/4.8-stable) (standard Windows 64-bit build) and put
   `Godot_v4.8-stable_win64.exe` and `Godot_v4.8-stable_win64_console.exe` in `tools\godot\`.
3. From the project folder, import the assets and build the pack:

       tools\godot\Godot_v4.8-stable_win64_console.exe --headless --path . --import
       tools\godot\Godot_v4.8-stable_win64_console.exe --headless --path . --export-pack Windows voltline.pck

4. Double-click `PLAY.bat`.

To work on the game instead, open `project.godot` in the Godot editor.

## Controls

| Input | Action |
|---|---|
| WASD, mouse | Move, aim |
| W, W (hold the second) | Sprint. Also works in mid-air to recover momentum. 10 SP/s |
| Space | Jump |
| A or D + Space | Dodge, 20 SP. Breaks a stun for 90 SP |
| Space beside a wall | Wall kick, 20 SP, after a brief plant. Hold W into the wall to climb |
| Shift | Ability (press, hold or release, depending on the ability) |
| LMB / RMB | Attack / secondary (combo, launch, dash-stab, guard, zoom) |
| LMB in the air (melee) | Air attack |
| 1 2 3, wheel | Switch weapon |
| R / G | Reload / next ability |
| B or Esc | Loadout and pause |
| Tab / M / F11 | Scores / music / fullscreen |

## Techniques worth learning

- **Bunny hop:** jump again the moment you land. You skip the landing slowdown, so speed carries over.
- **Dodge cancel:** after 0.225 s, a jump, sprint, ability or attack cancels the rest of it.
- **Wave step:** alternate dodge and sprint. Fast, but it eats SP.
- **Air recovery:** knocked over the pit? W, W in the air, then kick off the trench wall or land on the catwalk.
- **Centre hits:** line swords up with the middle of the target; the centre line adds extra damage.
- **Guard:** with the Riposte Blade, a blocked melee hit is answered automatically.
- **Board hop:** press Shift in the air, then Space, to jump off the board.

## Rules

Kill = 2 points, assist = 1. Falling into the shaft credits whoever hit you in the last 6 seconds.
Respawn takes 7 s, followed by 3 s of protection. Weapon changes apply on respawn; ability changes are immediate.

## Code map

| Path | Contents |
|---|---|
| `scripts/fighter.gd` | Movement state machine, HP/SP, hit reactions. Tuning constants are at the top |
| `scripts/combat.gd`, `skills.gd` | Weapons and abilities |
| `scripts/db.gd` | All weapon, attack, ability and character data |
| `scripts/bot_brain.gd`, `nav.gd` | Bots, and the waypoint graph built from the arena's collision |
| `scripts/arena.gd`, `mats.gd` | The map, lighting and PBR materials |
| `scripts/rig.gd` | Characters, gear and procedural animation |
| `scripts/game.gd`, `hud.gd`, `hud_draw.gd`, `player_controller.gd` | Match flow, UI, input and camera |
| `scripts/fx.gd`, `sfx.gd`, `shaders/` | Effects, audio, character shading |
| `tests/autotest.gd` | Automated checks; commands are in its header |
| `tests/model_review.gd` | Renders every weapon and prop to a sheet for review |
| `tools/blender/` | Rebuilds the characters and hard-surface models (Blender 5.3) |
| `tools/gen_audio.py` | Regenerates every sound and the music (needs numpy) |

## Changing the game

`PLAY.bat` runs `voltline.pck`, so rebuild it after editing:

    tools\godot\Godot_v4.8-stable_win64_console.exe --headless --path . --export-pack Windows voltline.pck

Godot writes a `.godot` cache into the project folder. If Windows Controlled Folder Access protects this folder,
either allow the Godot executable in Windows Security or work on a copy somewhere unprotected.

See `docs/RESEARCH.md` for the gameplay tuning notes and `docs/ASSETS.md` for licences.
