# F-Perl

Unit frames for World of Warcraft: Forever: player, pet, target, focus, target of target, party, party pets and raid. F-Perl keeps the look of the classic X-Perl unit frames, rebuilt for the Forever client. Three optional raid tools come with it: Raid Admin, Raid Helper and Raid Monitor.

![F-Perl in a raid with the default layout: player, target and target of target along the top, pet, party and the raid groups down the left](https://raw.githubusercontent.com/Zeta0xD/FPerl/main/FPerl/Screenshots/default-layout.jpg)

Changes in each version: https://github.com/Zeta0xD/FPerl/blob/main/CHANGELOG.md

## What F-Perl does differently

- Auras are drawn by the game's own aura display, so buffs and debuffs keep showing in content where the game hides aura details from addons.
- Light on the game: frames update when the game reports a change, not by checking on a timer, and no setting or event redraws every frame when only one part changed.
- A new options window: every option in one place, one tab per frame group, basic options first, search across all tabs, and changes take effect at once (only switching the Player, Pet, Target or Focus frame on or off needs `/reload`).
- Layouts: named sets of positions and settings, shared by all your characters, switched in the options or with `/fperl layout <name>`.
- A new unlock mode: unlocking shows a small toolbar with an alignment grid, snapping and labels, and a click on any frame opens a popup of its common settings. A dragged frame shows a box over all its art and lines where it will snap; labels name every movable frame; Target and Focus show you while unlocked. Changing a frame's scale keeps it where it is.
- Automatic range fading: F-Perl picks your longest-range spells from your spellbook, so out-of-range units fade without any setup for your class.

## Install

1. Install F-Perl with the CurseForge app, or download the zip from CurseForge or from the latest release at https://github.com/Zeta0xD/FPerl/releases.
2. Unpack the zip into `World of Warcraft\_forever_\Interface\AddOns`. You get four folders: `FPerl`, `FPerl_RaidAdmin`, `FPerl_RaidHelper` and `FPerl_RaidMonitor`. `FPerl` is the unit frames; the other three are the raid tools, which need `FPerl` and can be left out.
3. Start the game, or restart it if it was running.

## Use

- Open the options with `/fperl`, a left click on the F-Perl minimap button, or the Open button on F-Perl's page in the game's settings panel. The window has one tab per frame group. It shows the basic options; tick Show advanced options for the rest. The search box finds an option on any tab. An option that has no effect until another is on is greyed. Options cannot be changed in combat. An option that needs `/reload` is marked, with a Reload button. The window remembers its position and tab.
- To move frames, unlock them (`/fperl unlock`, or General > Frames > Unlock frames and hide menu), drag them, then lock them again (`/fperl lock`). While unlocked, click a frame without dragging to open a popup with that frame's basic options, an All settings button that opens its tab, and a Lock button.
- To move a frame's buffs and debuffs, unlock the frames and drag the aura blocks (the blue Buffs and Debuffs boxes), or set Buff X / Y and Debuff X / Y under Show advanced options. Both work on every frame, raid frames included.
- Right-click one of your buffs on the Player frame to remove it.
- Weapon enchants (rogue poisons, oils, sharpening stones) show first in the Player frame's buff line, with time left and charges, and the buffs move over while one is on; right-click one to remove it. Player > Auras > Weapon enchants switches them off. With debuffs set nearer the frame than buffs on the same side, the enchants sit left of the frame instead.
- Hit indicators (the damage and healing numbers on a frame) show with or without the portrait. The Hit text position option puts them on the portrait's spot or on the name.
- The Player, Pet, Target and Focus frames can each be switched off, which leaves Blizzard's own frame in place. The change takes effect after `/reload`. With F-Perl's Party frames off, Blizzard's party frames show after a `/reload`.
- A layout is a named set of positions and settings. Switch layouts in the options or with `/fperl layout <name>`.
- General > Look > Whole numbers shows health, power and experience text as whole numbers (2500) instead of short ones (2.5K).
- Right-drag the minimap button to move it; right-click it for a short menu.

## Slash commands

F-Perl:

| Command | What it does |
|---|---|
| `/fperl` | Opens the options (also `/fperl menu` and `/fperl options`). |
| `/fperl unlock` | Unlocks the frames so they can be dragged. |
| `/fperl lock` | Locks the frames in place. |
| `/fperl layout` | Lists the layouts and marks the current one. |
| `/fperl layout <name>` | Switches to that layout. |

Raid Admin:

| Command | What it does |
|---|---|
| `/rad` or `/fpadmin` | Opens the Raid Admin window. |
| `/rad save [name]` | Saves the raid's group arrangement under that name (the game time if no name is given). |
| `/rad load <name>` | Moves raid members back into the groups of that saved arrangement, one move at a time. A saved player who is not in the raid gives the place to a member of the same class who was not saved. Needs raid leader or assistant, and no combat. |
| `/rad auto` | Turns on or off showing the Raid Admin window when you are raid leader or assistant. |
| `/fpscan` | Opens the Equipment Scan window. |

Equipment Scan checks which raid or party members wear one item. Paste an item link or item id and press Start. Members in inspect range are read; the others show as out of range, in another zone, or offline and are checked again on the next pass. Report sends the result to the channel you pick (raid by default), Report Player sends one member's result. The window is also in the minimap menu.

Raid Helper:

| Command | What it does |
|---|---|
| `/fphelper assists` | Opens the assists view. It shows only while you are in a group, and is off until you open it. |
| `/fphelper raid` | Opens the Raid Helper (main tank targets). |
| `/fphelper alpha raid <value>` | Sets the transparency of the Raid Helper window. |
| `/fphelper alpha assists <value>` | Sets the transparency of the assists view. |

Subcommands can be shortened: `/fphelper as` is `/fphelper assists`.

The Raid Helper main tank list takes its tanks from the raid's main tank and main assist assignments. With none assigned it uses players with the tank role from the group finder, and with none of those it lists every warrior. The warrior list is not used in a battleground. The "- AGGRO -" warning and the red aggro border on frames follow the game's threat state: they show while a mob attacks you, your pet, or the unit.

Raid Monitor:

| Command | What it does |
|---|---|
| `/fpmon` | Shows or hides the Raid Monitor. Outside a raid it turns the monitor on for the next raid. |

Raid Monitor shows cast bars, targets and mana bars of the healing classes (Priest, Druid, Shaman, Paladin). Right-click a member to cast Innervate as a druid or Mana Tide Totem as a shaman. It also opens from the minimap menu.

## Known issues

- The raid tools are reviewed for Forever and tested solo and offline, but not yet in a raid.
- Raid Helper: healer mode, tooltips, and the unit size settings cannot be changed.
- Raid Monitor: the unit size, tooltip, grow direction and class settings cannot be changed.
- Raid Helper: a character that saved the assists window as open keeps it open.
- In a vehicle, a click on the Player frame's name or portrait targets you, not the vehicle.

## Reporting bugs

Open an issue at https://github.com/Zeta0xD/FPerl/issues with what you did, what you saw, and the F-Perl version you downloaded. For a Lua error, turn error display on once with `/console scriptErrors 1` and copy the full error text into the issue.

## Forever-only code

F-Perl is built and tested for the Forever client only. `FPerl.ForeverGame` (`FPerl/FPerl_Core.lua`) holds the Forever-only values no API check detects: the surname separator, the playable classes, and the NPC portrait setting for instances. `FPerl.ForeverAPI` (`FPerl/FPerl_Values.lua`) holds the API checks.

The raid tools (`FPerl_RaidAdmin`, `FPerl_RaidHelper`, `FPerl_RaidMonitor`) are reviewed for Forever but not yet tested in a raid.

## Credits and license

F-Perl is by Zeta0xD, built for World of Warcraft: Forever in 2026. It started from the code of X-Perl UnitFrames | Revived, a continuation of Z-Perl and X-Perl, and has been rebuilt since: the options window, named layouts, frame arranging and the code's structure and names are new. The earlier versions are the work of Ziliya, Resike, Halfdays, Zek and Nymbia; F-Perl is a modified version of their work.

Released under the GNU General Public License v3 (`LICENSE`), with no warranty. Source files that carry code from the earlier versions keep their original author and license lines.
