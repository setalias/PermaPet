# Changelog

## Unreleased

### Changed
- Settings: the open page's icon in the menu is as bright as its name.
- Settings: the menu lists pages only. The sections of the open page are no longer repeated under its name.

## 1.5.0

### Changed
- The settings menu has a new layout, with page icons and each section in a box.

### Fixed
- Menu rows no longer flicker under the mouse.

## 1.4.0

### Changed
- The settings menu and windows have a new look, in the style of the game's own: metal frame, worn brown panels, red buttons, and your other addons from this family as tabs down the right side. Prefer the old look? Click Menu look at the bottom of any settings page. It changes all of them at once.

## 1.3.2

### Fixed
- Hunter: while your pet is eating, the icon hides and the keybind no longer feeds it a second time.
- Hunter: no pet icon before you learn Call Pet (below level 10).

## 1.3.1

### Fixed
- The other addons' icons at the foot of the settings menu no longer run past its edge when you have many of them: they wrap into rows, with the version on its own line.

## 1.3.0

### Changed
- Warlock and Hunter carry a quiet beta tag in the menu while they're new.

## 1.3.0-beta3

### Changed
- The menu's Pets section is now Companions, so it doesn't mix up with Warlock and Hunter pets.
- Warlock and Hunter sections always show. On a character of another class they're greyed out and can't be turned on.
- Companions, Warlock and Hunter are each one page now, with their parts listed under them in the menu. Click a section's name to fold it away or bring it back. Warlock and Hunter start folded.
- The menu's Commands page is gone. /ppet help still lists every command.
- The Warlock and Hunter icons move like the rest of the family: Unlock and Reset spot buttons at the top of the page, a size slider, snap to grid, and a name under the icon while it's unlocked.
- Menu wording says keybind instead of key, and select instead of tick.

### Added
- Swap the minimap button's clicks.
- Set the class pet keybind right in the menu: click, press a key. Right-click clears it. It's the same keybind as in the game's Key Bindings.
- Hunter feeding picks the cheapest food that still keeps your pet happy. You can switch to highest level or biggest stack.
- Hunter feeding keeps Well Fed buff food for you, can keep any food you can eat yourself, and has a Never feed list. The page shows what the next feeding will be.
- Warlock: keep Soul Shards for other spells (off by default). Pick how many; at or below that, the keybind won't summon a demon that costs a shard. The Imp is free.

## 1.3.0-beta2

### Added
- The menu now has a Pets section, then Warlock or Hunter for those classes, each with its own power button.
- Warlock: a second sacrifice and keep pair for dungeons and raids, used when you zone in.
- Warlock: your Soul Shard count on the icon.
- Hunter: out of combat, the key feeds your pet when it's not happy, with food from your bags that it eats.
- Hunter: an icon shows out of combat when your pet is hungry, gone or dead. Click it to feed, call or revive. Its tooltip says when your pet is losing loyalty.
- The icons move when you unlock them in PermaPet or in EllesmereUI's unlock mode, and have a Reset spot button.

## 1.3.0-beta1

### Added
- Class pet page for Warlocks: pick the Demonic Sacrifice buff you want from four demon pictures, and one key does the rest. The first press summons that demon, the next sacrifices it. With Demonic Pact, pick a demon to keep out and a third press summons it. In a fight, Fel Domination goes first.
- A small icon shows out of combat while your sacrifice buff is gone. Click it to do the same as the key. It is dim with no Soul Shard, and you can turn it off or move it.
- Class pet page for Hunters: one key calls your pet, revives it when it's dead, and mends it when it's out.
- Bind the class pet key in the game's Key Bindings under PermaPet, or make a macro with /click PermaPetClassPet.
- Previous pet: a key and /ppet back bring back the pet you had before. Press again to go further back.
- Your target's pet: target any companion pet, press the key or type /ppet target, and your own copy comes out.

### Changed
- A random pet that won't come out (a cooldown, a holiday pet) is swapped for another one from your pool.
- The "new pet every so often" timer now counts time played across logins, so short sessions still get a new pet.

## 1.2.0

### Changed
- PermanentPet is now PermaPet, with a new banner. Your settings move over the first time you log in with both installed: type /reload when asked, then delete the old PermanentPet folder. Settings are per character, so log in each character once before you delete it. If the old folder is already gone, PermaPet starts fresh.
- /ppet and /permanentpet still work, and so does the new /permapet. Your key bindings move over too.
- The When settings now sit on the Pet page, under My picks.

## 1.1.1

### Changed
- Code comments tidied up. Nothing changes in game.

## 1.1.0

### Changed
- New look for the settings window, the one TransmuteReminder has: night violet and gold, the banner at the top left with no box around it, and each page's title over its settings.
- The PermanentPet name and its power button now sit under the page list.

## 1.0.2

- Pet page: My picks now comes before the minimap setting.

## 1.0.1

- Fixed a "Binding header PERMANENTPET was attempted to be loaded more than once" warning at login.
- Favorite pet can be picked in any mode: picking one switches to "My favorite" (it was greyed out unless that mode was on).
- "My one favorite" is now "My favorite". Choosing it with no favorite yet makes your current pet the favorite.
- "Random from my journal favorites" is now "Random from pet journal favorites".
- Simpler Pet page: the mode row is called "Pet", and your picks moved onto it (listed under Pet in the menu) instead of a page of their own.

## 1.0.0

- First version.
- Keeps your companion pet out: it comes back after login, death, zoning, dismounting, flight paths and vehicles.
- Which pet: the one you had out last, one favorite, or random from all your pets, your picks or your journal favorites.
- Optional: a new random pet every 10, 30 or 60 minutes, or in each new zone.
- Waits for a safe moment: never in combat, while casting, eating or drinking, mounted or on a flight path.
- Hides your pet while you're stealthed and brings it back after. Optional: not in battlegrounds, arenas, dungeons or raids.
- A pet you put away yourself stays away until you change zones or summon one.
- Settings per character, minimap button, key bindings for "Summon another pet" and "Keep pets out on or off".
