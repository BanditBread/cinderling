# Cinderling

A top-down voxel wave survival game. You are a small dragon defending a hoard in the ruins of a castle that fell into a volcano, and you grow larger and stranger after every wave.

### [Download for Windows](https://github.com/BanditBread/cinderling/raw/download/Cinderling-windows.zip)

Unzip and play. No installation, no Godot needed.

![A young dragon breathing fire at an elite archer on wave 32](docs/wave-32.png)

| | |
| --- | --- |
| ![The main menu](docs/menu.png) | ![A hatchling clawing a knight on wave 6](docs/wave-6.png) |
| ![Choosing one of three evolutions](docs/evolution.png) | ![Reaching level 30 and becoming a Young Dragon](docs/new-form.png) |

Version 0.3.0. Made with Godot 4.8 (standard version, GDScript).

## Play on Windows

1. **[Download the game](https://github.com/BanditBread/cinderling/raw/download/Cinderling-windows.zip)** (25 MB zip).
2. Unzip it and double-click `Cinderling.exe`.

That is all you need. There is nothing to install, and you don't need Godot or any of the files listed above.

Windows may say "Windows protected your PC" the first time, because the game isn't signed with a paid certificate. Choose **More info**, then **Run anyway**.

## Open the project in Godot

Only for looking at the code or changing the game.

1. Download the code with **Code > Download ZIP** and unzip it, or clone the repository.
2. Get [Godot 4.8](https://godotengine.org/download), the standard version.
3. In Godot choose **Import**, pick `project.godot`, then press F5 to play.

To build your own `.exe`, choose **Project > Export**, pick the Windows preset and press **Export Project**. Godot offers to download its export templates the first time. If it says the `builds` folder doesn't exist, make one in the project folder.

## Controls

| Control | Action |
| --- | --- |
| W A S D | Move |
| Mouse | Aim. The head follows the mouse, the body follows your feet |
| Left mouse | Claw swipe, hits everything in an arc in front of you |
| Right mouse (hold) | Fire breath. Hurts anyone in it, then burns for 3 seconds. You turn slowly while breathing |
| Space | Lunge, nothing can hit you while it lasts |
| Q | Bite, from level 10. Heavy damage, restores health if it lands |
| E | Wing blast, from level 20. Throws everyone near you back |
| F | Flame wall, from level 40. Raised where you point |
| Esc / F11 | Pause / fullscreen |
| F3 | Show hitboxes |

Every wave you clear is one level. At levels 10, 20, 30, 40 and 50 you molt into a new form: Wyrmling, Juvenile Drake, Young Dragon, Full Dragon, Elder Dragon. Each form is larger, and so is its hitbox and the arena. Each form also has its own battle music.

Stone cover can be broken from level 10, in half as many blows from level 20, and by walking through it from level 30. From level 30 the floor opens onto lava: soldiers walk around it, but anything that knocks them back can throw them in.

**Practice** in the main menu starts you at any of those levels with random evolutions, which is the quickest way to look at late waves while you are changing things.

## Where to change things

| I want to change... | Open |
| --- | --- |
| Dragon speed, damage, fire, lunge | `scenes/dragon.tscn`, then the Inspector |
| A soldier's health, speed, damage, timing | `scenes/enemies/*.tscn`, then the Inspector |
| Wave size, unlock order, difficulty growth | `scripts/world/wave_director.gd` |
| Upgrade names, colours, card text, ranks | `TRACKS` in `scripts/player/upgrade_db.gd` |
| Form names, and the levels that unlock forms, bite and wing blast | top of `scripts/player/upgrade_db.gd` |
| Colours and size of each form | top of `scripts/player/dragon_model.gd` |
| What an upgrade does to the numbers | `recalculate()` in `scripts/player/dragon.gd` |
| What an upgrade does to the body | `scripts/player/dragon_model.gd` |
| How soldiers look and move | `scripts/enemies/soldier_model.gd` |
| An elite's special attack | `_begin_special()` and `_special()` in that soldier's script in `scripts/enemies` |
| How archers and rangers think | `scripts/enemies/bowman.gd` |
| Names of elites, and how much fire hurts each type (`fire_taken`) | `scripts/enemies/enemy.gd` and `scenes/enemies/*.tscn` |
| Walls, cover, gold, arena size per form | `scripts/world/arena.gd` |
| When stone breaks, when lava appears and how much | `BLOWS`, `TRAMPLE_STAGE` and `CHASMS` in `scripts/world/arena.gd` |
| Floor and lava colours, smoke, ink outlines | `shaders/ground.gdshader`, `smoke.gdshader`, `outline.gdshader` |
| Pixel size and camera angle | `scripts/world/camera_rig.gd` |
| Sounds and music | replace the `.wav` files in `assets/sfx`. Battle themes are `music_battle` to `music_battle_6`, one per form |

All models are built from code by `scripts/core/voxel_model.gd`, so there are no 3D files to manage.

## Adding an upgrade

1. Add an entry to `TRACKS` in `upgrade_db.gd`. Each item in `ranks` is one card: what it does, then what it does to the body. A track stops appearing once its last rank is taken.
2. Add a 12 x 12 icon with the same id in `ICONS` in `scripts/ui/ui_kit.gd`.
3. Use its rank in `recalculate()` with `rank(&"your_id")`.
4. Draw it on the body in `dragon_model.gd`.

## Adding an enemy

1. Copy `scripts/enemies/footman.gd` and `scenes/enemies/footman.tscn`, then change `_strike()` or `_think()`.
2. Give it a body in `soldier_model.gd`: add its joints with `_legs()`, `_arms()` and `_add()`, and its poses in `_process()`.
3. Add it to `COST`, `UNLOCK` and `SCENES` in `wave_director.gd`.

## Credits

- Fonts: Jacquard 12, Jacquard 24 and Jersey 10 by The Soft Type Project Authors, Tiny5 by The Tiny5 Project Authors, all under the SIL Open Font License 1.1. The licence files are in `assets/fonts`.
- Engine: [Godot Engine](https://godotengine.org/license), MIT licence.
- Sounds and music were synthesised for this project.

## Reuse

This project has no open licence. You are welcome to play it and read the code. Please ask before reusing any of it in something of your own. The fonts and Godot Engine keep their own licences, listed above.
