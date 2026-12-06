# Changelog

## 1.6.0 (2026-12-05)

- New: a spinning ring marks the buffs you can steal on the Target and Focus frames. The "Stealable animation" option on each tab turns it off.
- Fixed: combo points on the Target frame update at once, also when switching targets.
- Fixed: with F-Perl's Focus frame off, Blizzard's focus frame shows. Switching F-Perl's Focus frame on or off takes effect after `/reload`.
- Fixed: with F-Perl's Party frames off, Blizzard's party frames show after a `/reload`.
- Fixed: a raid anchored at the bottom stacks its members upward.
- Fixed: the threat text color, which was red at 0% threat and green near aggro.
- Fixed: the incoming heal glow showed the whole highlight image.
- Fixed: the about-to-expire flash on a HoT or shield kept running after a recast.
- Fixed: for Warriors and Hunters, "Curable only" highlighted every debuff.
- Fixed: a non-Rogue with Curse of Tongues faded as out of range.
- Fixed: ready check icons on F-Perl's frames.
- Fixed: the raid custom highlight icon on raid frames shown in a party, at UI scales other than 1, and after its raid frame hides.
- Fixed: the raid buff helper tooltip counted the wrong members when raid frames sort by class.
- Fixed: raid frames in a party lost the saved AFK, DND and resurrection state.
- Fixed: the reputation bar below Neutral.
- Fixed: the class text on a player target showed the class token ("WARRIOR"), and vanished when the target leveled or was renamed.
- Fixed: party target and party pet frames faded twice when out of range; the party target's health bar stayed faded with the range fader off; the role icon after a loot method change.
- Fixed: the pet frames stayed half-transparent after the pet preview closed.
- Fixed: "Class icon" portraits showed the 3D model after switching from 3D.
- Fixed: the target of target frame's health after it loses its unit.
- Fixed: errors when resizing the Raid Helper tank list or the Raid Monitor, and for druids and priests on entering a vehicle or a loading screen.
- Less memory churn while the options window is open.

## 1.5.0 (2026-11-29)

- New: General > Look > "Whole numbers" shows health, power and experience text as 2500 instead of 2.5K.
- New: Raid Admin's Equipment Scan (`/fpscan`, or the minimap menu) shows which raid or party members in inspect range wear an item, and reports the result to raid, officer, guild, party, say or a chat channel.
- New: `/fpmon` shows or hides the Raid Monitor.
- Raid Helper: the main tank list takes the raid's main tank and main assist assignments first, then group-finder tank roles, then warriors (not in battlegrounds).
- Raid Helper: the aggro warning and glow follow the game's threat state and show while a mob is attacking you.
- Raid Helper: the Assists window is off for new characters and shows only in a group.
- Raid Admin: roster load moves members into their saved groups (raid leader or assistant, out of combat); a saved player who is not in the raid is replaced by a member of the same class.
- Raid Admin: Item Check is removed; nothing on Forever answers its queries. Equipment Scan replaces its item check.
- Raid Monitor: the mana totals are removed; they always showed 100% and 0.
- Fixed: Raid Helper's tank list after a tank joins during combat, and its tooltips' side of the screen at UI scales other than 1.
- Fixed: Raid Monitor after a `/reload` in combat, and its row sizes.
- Fixed: Raid Admin errors from raid members without a name; Roster Text took keyboard focus; roster load matches saved names regardless of case.

## 1.4.0 (2026-11-20)

- New: F-Perl works with the game's Edit Mode.
  - F-Perl's frames unlock while Edit Mode is open and lock again when it closes.
  - They show Edit Mode's blue highlight boxes with their names.
  - F-Perl and Blizzard frames snap to each other, to Edit Mode's grid, and to the screen's edges and center.
  - General > Frames > "Blizzard frames snap to F-Perl frames" turns off Blizzard frames snapping to F-Perl's.

## 1.3.0 (2026-11-20)

- New: in unlock mode, a dragged frame shows a box over all of its art and lines where it will snap; it snaps by its nearest edges.
- New: a Labels toggle in unlock mode names every movable frame. The Raid Admin, Raid Helper and Raid Monitor anchors can be dragged by their labels.
- New: in unlock mode, Target, Focus and their target frames show you, so they can be placed without a target.
- Fixed: the alignment grid in unlock mode is centered on the screen, and frames snap to it.
- Less memory churn while the options window is open.

## 1.2.0 (2026-11-18)

- Raid target marks show on F-Perl's frames.
- Fixed: the Ctrl setting for tooltips now shows the tooltip only while Ctrl is held.
- Focus has its own out-of-range icon option (off by default). Its range icon and hit text follow the Focus options, not the Target options.
- Fixed: the out-of-range icon on the Target frame showed for units in range.
- Fixed: frames could fade as out of range in combat.
- Fixed: Raid > class None turned the classes back on at the next login.
- Fixed: the buff tooltip's list of players without the buff did not refresh.
- Fixed: the unlocked raid box did not fit the layout when sorted by class.
- Fixed: the master looter icon stayed after master loot ended.
- Hidden health percents round to the nearest whole number (99.6 shows 100).
- The pet's target frame no longer takes the aura color highlight.
- Faster layout switches and group changes.
- Raid Helper: fixed sorting of players without a class, the focus target in the assist list, and the `/fphelper` usage line.
- The Aura blacklist's "Show if mine" column is removed; it had no effect.
- The minimap button's tooltip no longer shows memory use (the game's addon list shows it). The minimap menu lists Raid Admin before the Casting Monitor.

## 1.1.0 (2026-11-17)

- New options window with one tab per frame group, basic and advanced options, and search. It replaces F-Perl's pages in the game's settings panel.
- Unlock mode: click a frame to open a popup with its basic options.
- Buffs and debuffs can be moved by dragging in unlock mode, raid frames included, or with the Buff X / Y and Debuff X / Y options.
- Weapon enchants (poisons, oils, sharpening stones) show in the Player frame's buff line. Right-click one to remove it.
- Right-click a buff on the Player frame to remove it.
- Hit indicators show with the portrait off. New option: Hit text position.
- Fixed: hit indicators and the incoming heal glow when the game hides the amounts.

## 1.0.2 (2026-11-15)

- Fixed: druids, shamans, and priests got an error at login that left the Player frame's health percent hidden and caused an error on every hit taken.
- New: General > Highlights > Aggro warning text, the Raid Helper aggro warning as a checkbox.

## 1.0.1 (2026-11-05)

- Fixed: errors when party frames faded out of range (bars and cast bar).
- Fixed: errors when fitting the Player frame's XP text and Raid Helper's main tank names.
- Fixed: errors on damage the game hides the amount of.
- Fixed: the level color on frames now uses the game's difficulty color.

## 1.0.0 (2026-10-19)

- First release.
