# PokeTracker

An iPhone, Mac, Windows and Android app for shiny hunting and for completing your Pokémon collection, shiny and normal.
It counts your encounters, works out your real odds for every game and method, keeps track of
everything you've caught, and turns a living-Dex route plan into a checklist.

**Download:** grab the latest `.ipa` from the [Releases page](https://github.com/Louid187/poketracker/releases).
The IPA is unsigned: install it with a sideloading tool such as AltStore, SideStore or Flarestore.
iPhone and iPad, iOS or iPadOS 18 or later.

**Mac** (since 0.8.4). Download `PokeTracker-macOS-X.Y.Z.zip` from the same release, unzip it and move PokeTracker to
Applications. The app isn't notarized by Apple: open it once, then allow it under System Settings → Privacy & Security →
Open Anyway. macOS 15 or later, Apple silicon and Intel.

**Windows** (since 0.3.2). Download `PokeTracker-Windows-X.Y.Z.zip`
from the same release, unzip it anywhere and run `poketracker.exe` (no installer, no admin rights;
if Windows warns about an unsigned app: More info → Run anyway). Your data is kept in
`%APPDATA%\app.louid\poketracker`. Move your data between iPhone and PC with Settings → Export /
Import Backup.

**Android** (since 0.3.2). Download `PokeTracker-Android-X.Y.Z.apk` from the same
release on the phone, open it and allow installing from that source. Newer APKs install over it and
keep your data.

Android is at 0.9.13, Windows at 0.9.10. The 3D map still has bugs on both. Windows saves a dated backup each day it syncs. Settings → Backup shows the folder.

## Features

### On the iPad (0.9.12)
- Everything from the iPhone app, with a **sidebar** and what you open beside the list, in every orientation and window size.
- **Counter Window** with +1 and the timer, beside other apps.
- **Apple Pencil** for Drawn from Memory, with pressure, double tap and squeeze.
- **Tools tab** (0.9.13) in the sidebar, plus an extra button of your choice.

### On the Mac (0.8.4)
- Everything from the iPhone app, with a **sidebar** and what you open beside the list.
- Your **current route plan beside the collection** (0.8.6); click a Pokémon in it to see its box.
- **Floating counter** on top of other apps, and a **menu bar counter**, both with +1 and the timer.

### Local sync
Open **Settings → Sync** on both devices, turn on **Find Devices** and compare the six-digit
code before linking. Hunts, catches and route plans update over your local network while both
apps are open. Version 0.4.1 adds live timers, saved filters, Shiny Charm per game, the last
game used and Stats chance games. Version 0.6.0 also syncs game profiles, balls, genders, tags,
wishes and bingo cards. Version 0.7.1 shares each hunt's odds history and each profile's generation filter. Update linked devices together. You can turn
discovery off after linking. See the [docs](https://louid187.github.io/poketracker/).

### Pokédex (0.5.0)
- **Dex tab**: a page for every Pokémon with shiny and normal sprites, types, evolutions, forms,
  your catches and **where to find it** in each game, with rates and levels.
- **Places**: a region's locations, versions together, and their encounter tables (time, season, swarm…), with
  **Start Area Hunt** prefilled. Encounter data for every game from Gold/Silver to Legends: Z-A
  (no wild spawn rates for Legends: Arceus and Z-A; Scarlet/Violet per habitat), downloaded per game.
- **Best Odds**: every game and method a Pokémon can be hunted with, best first.
- **Shiny-lock warning** when a hunt can't give a shiny (list sourced from Serebii).

### Wishlist, bingo and more (0.6.0)
- **Wishlist** of the shinies you want next, by priority, with a game and a ball if you like, and one tap to start a hunt.
- **Shiny Bingo**: 3×3 to 5×5 cards, random (wishlist, all, a generation or a game) or chosen,
  filling as you catch, with lines and a full-card win.
- **Odds calculator** for any game, method and bonuses, without a hunt.
- **Battle facts** on every Pokémon page: stats, weaknesses, abilities and moves, with the values of the game you're in.
- **Every form** (0.8.15): Mega, Primal, Gigantamax and other battle forms, grouped on the page of their Pokémon.
- **Dex entries** (0.8.13) from every game, in 11 languages.
- **Five sprite styles**: Pokémon HOME, Pixel, Black/White, still or moving (0.8.13), and the official artwork.
- **Large sprites** (0.8.8): normal and shiny, or male and female, side by side with a line to drag. **Possible Parents** for every egg move.
- **Moves and items**: what a move or item does in each game, who learns it, what it costs and where to get it.
- **Version Exclusives** (0.9.1): what only one of two versions has, side by side, and what you're still missing.
- **Global Search** (0.9.2): pull down on any page to search everything at once, also your nicknames, notes and tags, and names in other languages.
- **TM checklist** in game profiles, and the whole **type chart** for any generation.
- **What's Missing for shinies** (0.8.9): every shiny a save file still needs, with the best method and one tap to start the hunt.
- **What's Missing** in game profiles: the places with Pokémon you still need, what you can get by evolving, and what you only get once, from eggs or by trading.
- **Battle Details** per catch: level, nature, ability, held item, moves, IVs and EVs, all optional.
- **Collector Details** per catch (0.8.5): marks, ribbons, Tera type, size, alpha, place, OT, ID and language, with filters.
- **Events** (0.8.7): 1,805 event Pokémon to search, and a link from your catch to the event it came from.
- **Forms and genders** (0.8.9): choose the form of every catch, and give each one its own slot in the grid, list and boxes if you like.
- **Spinda's spots** (0.8.10): drag them into place on a catch, and see all your patterns on Spinda's page.
- **Events running now** (0.8.9) with end dates and gift codes, and an optional reminder.
- **Goals** (0.8.9): starters, every type, Unown letters, living Dexes and more, with what's missing. Pin them to Stats.
- **Catch Chance** (0.8.7): what every ball can do against a Pokémon in your game, HP and status included. **IV Calculator** works out IVs from the stats you see, over several levels.
- **EV Training** (0.8.11): the best places to train a stat in your game. **Abilities**: what each one does and who has it.
- **Fresh game data** without an app update.
- **Filters in the Dex tab**: caught or not, generation, type, egg group, ability, games and forms.
- **Waiting to evolve** (0.8.0): mark a catch and its evolution lights up everywhere, with an **Evolve** button.
- **Pokémon details** (0.8.0): how it evolves, catch rate, gender ratio, egg groups, size, EVs and the items it holds in the wild. **Natures** in the Dex tools.
- **Collection filters in game profiles** (0.8.0).
- **Places that know what you own** (0.8.4): caught and shiny marks on every place page, opened from Where to Find with a tap.
- **See where it goes** (0.8.3): tap a Pokémon in a route plan to see its place in your boxes.
- **Version exclusive hints** in game profiles: what your version can't get and who has it.
- **Tags** on catches, with a filter. **Color or No Color** (0.9.0): every screen in the Pokémon's colours, or the same layouts in the plain look of iOS.

### Achievements, milestones and Done Today (0.6.1)
- **Achievements** with medals in several tiers, confetti and haptics.
- **Milestones** while hunting: 50 % and 90 % chance, 1×, 2× and 3× the odds.
- **Done Today**: the day's encounters, time, shinies and catches, per hunt, for any day.

### Pace, phases, trash and more (0.6.2)
- **Time left** until 50 % and 90 % chance at your own pace, and a **phase timeline** for each hunt.
- **Hunting calendar**: a year of hunting at a glance.
- **Trash with undo**: anything deleted can be restored for 30 days.
- **Share card**: a picture of a catch, with its ball, to send around.
- **Everything from the games in eight more languages** (0.9.4): Pokémon, moves, abilities, items, games and many places. The app itself is in English.
- **Donuts** for Legends: Z-A (0.9.0): best recipes for shinies, Alphas and more, or your own mix with exact chances.
- **Sandwich helper** for Scarlet/Violet with recipes, odds, a 30-minute timer and the raids that drop Herba Mystica.

### Shiny hunts
- **Every hunting method with accurate odds**, from Gold/Silver to Legends: Z-A: random encounters,
  soft resets, Masuda, Poké Radar, chain fishing, Friend Safari, hordes, DexNav, SOS chains, Island Scan,
  Ultra Wormholes, catch combos, Number Battled, Dynamax Adventures, Max Raids, the Grand Underground,
  mass and massive mass outbreaks, Tera Raids, Hyperspace and more. Odds are checked against Serebii.
- **Only the bonuses that apply** to the chosen game and method: Shiny Charm, Masuda, chain length,
  Sparkling Power, research level, outbreak cleared count and others.
- **Big counter** with +1, −1 and an adjustable step, a chain counter where the method uses one,
  a timer, live odds and the chance you'd have found it by now.
- **Phases**: log shinies that weren't your target and keep hunting.
- **Area Hunts**: hunt several Pokémon in one area at once. Tap the sprite of whatever you met,
  star your targets, enter encounter rates and see your odds of hitting a target. One timer for the
  whole hunt, and you can carry over encounters and time from another counter app.
- **On hold**: pause hunts you're not working on; they move to a greyed-out section.
- **Widgets** show a hunt with its sprite and encounters on the iPhone and Android Home Screen. On the iPhone there are five for the Home Screen, with your chance or three hunts at once,
  and three for the Lock Screen with the current hunt’s outline.
- **Presets** (0.8.8): save a game, method and bonuses, and start the next hunt from them.
- **Hold a hunt** in the list to count, run the timer or put it on hold without opening it.
- **Odds curve**: chance by each encounter count, where you are now and the chance within the next
  500 and 1,000 encounters.

### Collection
- **Shiny and Normal collections** of all 1,025 species plus their forms, as a grid, a list or
  **boxes of 30** like in Pokémon HOME. **Fill boxes by tapping** to enter many at once. Boxes can show
  shiny and normal **together, like the Dex in the games**: shinies appear shiny with a golden border.
- **Egg Helper** for Breeding and Masuda hunts: steps per egg, eggs in boxes of 30, eggs per hour and what's left.
- **Test Mode**: a separate empty app with its own data and sync, for trying things without touching your collection.
- **Quick add** from the list, and **multi-select mass edit** (caught, game, currently in,
  needs evolution, date).
- For each catch: game, **where it is now** (any game or Pokémon HOME), hunt or chance find, method,
  encounters, time, Shiny Charm, phase, nickname, date (or no date), **evolved to**, and a
  **needs evolution** reminder.
- **Filters for almost anything**: status, generation, type, forms, caught in, currently in,
  found by, method, ball, gender, flags, date, encounter and time ranges, save file, egg group, nature, ability,
  held item, moves, level and IVs. Save filters you use often.
- **Ball and gender** per catch, with ball pictures.
- **Game profiles**: one per save file, with that game's regional Dex, Owned and Registered progress, and a goal: the
  regional Dex, the Shiny Charm, one part of it, only the generation's new Pokémon, or the National Dex.
  Catches in a profile count towards the whole collection.
- **Nuzlocke and Soul Link** (0.9.5): a run per save file with your own rules, the team, first encounters by place, a level cap and a graveyard.
  In a Soul Link every place links your Pokémon with your partner's. Enter both sides, or connect both players' devices over the same Wi-Fi (0.9.14).
- **Team Builder** (0.9.7): teams, also made right from the Collection, with moves, items and EVs, a type table, a link to a save file with what's still to get and learn, and Pokémon Showdown import and export.
- **Maps** (0.9.9): towns, routes and caves, flat or in 3D, with doors to walk through, furnished rooms, your place in the story and the spots where each Pokémon appears.
- **HeartGold and SoulSilver maps** (0.9.12): 482 maps of Johto and Kanto, the 20 cities in detail, with people who walk around as in the game. Redrawn in 0.9.14, much closer to the original, with the real heights of cliffs and hills.
- **Custom Page** (0.9.14): any page as a tab, such as a save file, a route plan, a tool or one Pokémon.
- **Damage Calculator** and **Breeding Planner** (0.9.14): what every move does, and the chance per egg for the Pokémon you want.
- **My Games** (0.9.14): the games and consoles you own, as a shelf, as covers or by console, with condition, price and save files.
- **Your own Tools page** (0.9.13): favorite tools pinned to the top and shown on Hunts, your own order and categories.
- **Games** (0.9.12): Color Memory, Drawn from Memory, Nine Boxes, Higher or Lower, Line Up and, from 0.9.14, Secret Pokémon. Your own drawings can be the sprites in the app.
- **Cries** (0.9.12) on every Pokémon's page, with base friendship, color, shape and habitat.
- **Must Be** (0.9.11): hunt for a shiny with one gender, nature, form, ability, IVs or mark, with its real odds.
- **Shinylocke** (0.9.11): a Nuzlocke or Soul Link with shinies only, with a hunt for every place.
- **Tier Lists** (0.9.10): rank shinies, Pokémon, your catches, games, balls or methods by dragging, one at a time or as This or That, with a picture to share and the missing ones for your wishlist.
- **Safari Zone** (0.9.6): the best throw every turn, the chance to catch each Pokémon, your balls counted, and the blocks for HeartGold and SoulSilver.

### Route plans
- **Make your own** (0.9.4): tap the places in your order, or let the app fill the route. Edit any plan, also one from an AI.
- Make a **plan request** for a game: it lists the Pokémon you're missing and the games the route
  may use (e.g. Omega Ruby alongside Alpha Sapphire). Give it to Claude, which researches the route.
- **Paste or import the plan** it returns: steps, stops, a checkbox for every Pokémon and task,
  source links and a mark on anything unverified.
- **Ticking a Pokémon adds it to your collection** in the right game; anything you catch elsewhere
  is ticked automatically. Link a plan to your save files, see rates and conditions for everything you still
  need, and mark an earlier stage as caught. Export a plan to Obsidian as Markdown with nested checkboxes.

### Stats and more
- **Customize** (0.9.8, iPhone): your own tab bar, shortcuts, start page, page colors, page layouts, counting and swipes.
- **Your own Stats page** (0.9.3): move, resize, remove and add tiles right on the page.
- **Luck Ranking** (0.9.4): how rare every shiny was, from the luckiest to the unluckiest.
- **Stats**: shinies by game and method, average encounters and hunt time, luckiest and longest
  hunts, where your Pokémon are now, your **luck**, and a **Year in Shinies** recap.
- **Sprites** from [PokeAPI/sprites](https://github.com/PokeAPI/sprites), downloaded on demand
  in Pokémon HOME or pixel style (nothing is bundled), with a download-all option for offline use.
- **App icon** picker: shiny Mew and three forms of shiny Zygarde.
- **Backup** export and import as JSON. Everything stays on your phone.
- **Update notice** when a new version is out on GitHub (can be switched off), and a **What's New**
  sheet after each update.

## Help and problems
- **[PokeTracker docs](https://louid187.github.io/poketracker/)**: how to install and use the app.
- [Changelog](CHANGELOG.md)
- Something wrong or missing? [Open an issue](https://github.com/Louid187/poketracker/issues).

## What's in here
The downloads on the Releases page, the game data (`shared/data`) and the maps (`maps`) the app downloads. The maps are plain blocks and
symbols, without graphics, sounds or code from the games.

## Data sources
Pokémon data and sprites: [PokeAPI](https://github.com/PokeAPI). Odds, shiny locks and version exclusives:
[Serebii](https://www.serebii.net). Encounters of the newer games: facts read from
[altissimo1.github.io](https://github.com/altissimo1/altissimo1.github.io) and
[PKHeX](https://github.com/kwsch/PKHeX).

Pokémon and all related names are trademarks of Nintendo, Game Freak and The Pokémon Company.
This is an unofficial fan project and isn't affiliated with them.
