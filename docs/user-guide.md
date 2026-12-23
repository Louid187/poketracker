# User guide

Up to date as of 0.8.15

## Hunts

The list shows **Active** and **Completed** hunts. Tap **+** to start one.

### New Hunt
- **Choose Pokémon**: search by name, form ("alolan vulpix") or dex number ("#25"). Accents, punctuation and word order don't matter, in any search field.
- **Game**: grouped by generation. The app remembers the last game you used.
- **Method**: only the methods that exist in that game.
- **Bonuses**: only the ones that change the odds for that game and method:
  - **Shiny Charm**: shown for every game that has the charm, also where it doesn't change the
    odds (then it only marks the shiny as found with the charm). Remembered per game once you turn it on;
    change it later in the hunt's Edit screen.
  - **Lure** (Let's Go).
  - **Sparkling Power** Lv. 1–3 (Scarlet/Violet wild and outbreaks; Legends: Z-A Hyperspace).
  - **Research Level**: below 10, Level 10 or Perfect (Legends: Arceus).
  - **Diglett Bonus** (BDSP Grand Underground).
  - **Shiny Parent** (Gen 2 breeding: 1/64).
- **Odds** previews the odds before you start.
- **Presets**: **Save as Preset** (also in a hunt's Edit) keeps the game, method, Shiny Charm and bonuses, never a Pokémon. Start from one with
  **+ → Presets**, or fill one in with the **Presets** row; Pokémon you already chose stay. **+ → Presets → Edit Presets** changes, adds and
  deletes them. Each device keeps its own; they aren't in backups or sync.

### Area Hunt
- In **New Hunt**, switch **Single / Area**. Give the area a name (optional), then **Add Pokémon**
  for everything you meet there. Tap the **star** to make one a target (optional: without targets
  the counter shows the normal odds and chance, and every shiny found is simply logged).
- **Rate**: each Pokémon's encounter rate in % (optional). Rates are scaled to 100 %; Pokémon
  without a rate share what's left, or count equally when none is known.
- **Encounters / Time** per Pokémon: what you already have on another counter. The hunt starts
  from the totals (shown under the list). Single hunts have the same under **So Far**.
- The counter shows a tile per Pokémon (targets first, gold outline). **Tap a tile** each time you
  meet it: it counts for that Pokémon and the hunt. **Undo** takes back the last taps, also after leaving the hunt; the **+** tile
  adds a Pokémon you didn't expect. One timer runs for the whole hunt.
- **Target Odds**: the odds that the shiny is one of the targets you haven't found yet (base odds
  ÷ the targets' share of encounters). **Target by now**: the chance of a target shiny so far.
- **Found Shiny**: tap which one is shiny (or **Another Pokémon**), then **Keep Hunting** (a target
  you'll keep going after), **Phase** (not a target) or **Complete Hunt**. The last open target
  suggests Complete. Found targets get a check mark.
- Each shiny gets the encounters and time since the previous shiny of the hunt, and the count of
  that Pokémon itself.
- **Edit** (sliders icon) shows each Pokémon's encounters: changing one moves the hunt total by
  the same amount. Stars, rates and the list can be changed there too.

### Counter screen
- **+1** (or +step) adds encounters and starts the timer. **−** takes them back.
- **Odds**: current odds per encounter. A "≈" means the real odds depend on something the app
  can't track (DexNav search level, Ultra Wormhole distance, XY Poké Radar).
- **Chance by now**: the chance you'd have found at least one shiny by now, counted from the start of the
  current phase. Every encounter keeps the odds it was counted at, so changing a bonus doesn't change the past.
  The odds curve lists them under **Odds So Far**; its button counts them all at the current odds (if a bonus was set
  wrong). Encounters from before 0.7.0 count at the odds the hunt had when you updated.
- **Time**: hunt timer; **Start Timer / Pause**.
- **per Hour, to 50 %, to 90 %**: your pace in this hunt and about how much more hunting time it takes until
  the chance is reached (for an Area Hunt with targets: the target odds; for a chain: as it keeps growing). It uses the encounters and time
  counted since 0.6.1, or the hunt's totals, and needs five minutes on the timer.
- **Phases** (path button, once the hunt has a shiny): every shiny of the hunt in order with its
  encounters, time and running total, then the phase you're in. Also on each catch from a hunt.
- **Sandwich** (Scarlet/Violet wild hunts): see [Sandwich helper](#sandwich-helper).
- **Chain / Combo / Battled / Cleared**: for methods whose odds grow with a count. It goes up with
  every encounter. **Chain Broke** sets it back to 0 (not shown for Number Battled and outbreak
  clears, which never reset).
- **Milestones**: passing 50 % or 90 % chance, or 1×, 2× or 3× the odds, shows a short notice with a
  haptic (for an Area Hunt with targets: the target odds). Each phase starts over. Switch it off in
  Settings → Hunt Screen.
- **Found Shiny**: pick the target to finish the hunt, or **Phase** plus the Pokémon you found to
  log it and keep hunting (the phase counter starts again; the total keeps going).
- **Edit** (sliders icon): change the method, encounters, chain, step, bonuses, notes; reset the
  counter; delete the hunt (its shinies stay in the collection; see [Trash](#trash)).
- A completed hunt can be resumed with **Resume Hunt**. **Edit → Mark as Completed** puts it back without logging the shiny again.

### Widgets (iPhone)
- **Hunt** (Home Screen, small): shiny sprite, encounters and game of one hunt. Choose it with **Show in Widget**, in the menu you get by holding a
  hunt or in Edit. Without a choice it's the current hunt. A completed one stays, with a sparkle, until you choose another.
- **Current Hunt** (Lock Screen, round or wide): outline and encounters of the active hunt with the most encounters. Hunts on hold don't count.
- Tap a widget to open its hunt. They update when you leave the app. In Test Mode they show its hunts.

### Hordes
Horde Encounters step by 5: odds are per Pokémon and a horde shows five.

## Collection
- **Shiny / Normal** at the top switches between your shiny collection and your normal one. They
  are separate: a shiny Charizard doesn't count for the normal dex.
- Every species plus forms you can hunt (regional forms, Rotom, Lycanroc, Oricorio, etc.). Caught
  Pokémon show in colour; the rest are greyed out. The top shows caught / total for the current filter.
- An orange arrow marks a Pokémon you flagged **Needs Evolution** (it still counts as caught). What it becomes shows in color with an orange border and
  is counted as **to Evolve**, not as caught. With several evolutions or stages, choose one under **Evolves To** on the catch; until then nothing lights up.
  The switch only shows while there's something left to evolve into. Each catch has its own: of three Charmander, one can wait for Charizard, one for Charmeleon, and one stays a Charmander.
- Open the lit-up Pokémon and tap **Evolve** once it has evolved. With several catches waiting, choose which one.
- **Filter** (top left) opens the filter sheet. The button shows how many sections are set.
  - **Show**: All, Caught, Missing, Needs Evolution or Evolved.
  - **Pokémon**: generations, types, egg groups, Include Forms.
  - **Caught**: Caught In, Currently In, and in Shiny also Found By and Method; **Flags** (Phase,
    Shiny Charm, Has Nickname, No Date, No Duration; all ticked flags must match), **Ball**, **Gender**, **Tags**, **Has Notes**, **Event** and,
    in the Collection, **Save File**. None or Not Set finds the catches without one.
  - **Battle Details**: Nature, Ability, Held Item, Moves, Level and **Perfect IVs** (how many are at the highest value). Ability, Held Item and Moves
    list what your catches have.
  - **Collector Details**: Marks, Ribbons, Tera Type, Size and Alpha.
  - **Date** from / to, and in Shiny **Encounters** and **Hunt Time in Minutes** at least / at most.
  - Several values in one section match any of them; different sections must all match. A Pokémon
    shows when at least one of its records matches. Missing ignores the record sections.
  - **Save Current Filter** names it; tap a saved filter to use it, swipe to delete. **Reset All**
    clears everything. Shiny and Normal each keep their own filter.
- **+** adds a Pokémon caught outside the app's hunts: choose it, the game, the date (or **No Date**
  if you don't know it), and whether it **Needs Evolution**. For a shiny, choose **Found By**: **Hunt**
  (a method, the encounters and **Hunt Time** if you know them, or **No Duration**) or **Chance**
  (method optional). Then whether it was a **Phase**, optionally with the Pokémon you were hunting (**Phase Of**). At the bottom, **Shiny
  Charm** (in games that have it) marks it found with the charm and sets its odds.
- **Currently In**: where it is now if you moved it: Pokémon HOME or another game. Leave it on
  "Same as Caught" otherwise. The game it was caught in still sets its odds and By Game stat.
- **Chance** is a shiny found without hunting, e.g. one walking past in Scarlet. It can still have a
  method (Overworld, Mass Outbreak…) so its odds are right, but has no encounter count or hunt time.
  A **Hunt** with 0 encounters means you hunted but didn't count: it's left out of the encounter
  averages and Luckiest/Longest.
- **Battle Details** (under More): level, nature, ability, held item, up to four moves and IVs. All optional. **IV Calculator** works out the IVs from its stats; **Use These IVs** saves those where only one fits. Swipe a move to remove it.
- **Collector Details** (under More): marks, Tera type, size, alpha and place; ribbons, OT, ID No. and language under its own **More**. Only what
  the catch's game has shows, and what the game it is in now adds. OT, ID No. and language come from the save file (**Edit Profile → Trainer**) and show
  in grey; fill them in only when the catch differs, for example after a trade.
- **Event**: turn it on for a Pokémon you got at an event and choose which one. The list starts with the events of its species, the catch's game first. OT, ID No.,
  level and ball are filled in where they are still empty and the event has only one. **Not in the List** just marks it as an event.
- **Form**: for the Pokémon with several, such as Unown, Vivillon, Furfrou, Alcremie or Arceus. Choose it on the catch; without one it counts as the first form.
- **Spots** (Spinda only): drag the four spots until they match your game; each one stops where the game's own range ends. You needn't touch the spot itself, the
  nearest one follows your finger. **Number** is the eight-digit personality value or encryption constant (0–9, A–F), if you know it. **Remove Spots** takes
  the pattern out. The picture is always the pixel sprite. Spinda's page lists them under **Your Patterns**.
- **Where Can It Go?** on a catch lists the games it can move to from where it is now, what you need for it, and whether it can come back.
  An orange date is the last day a way works.
- **Evolved To**: pick what it has evolved into (only its own evolutions are offered; hidden for
  Pokémon that don't evolve). Its own screen still shows the form you caught
  (with an "Evolved to …" badge), but the collection lists and counts it as the evolved form.
- Close the keyboard with **Done** above it, or by swiping down on the form.
- Tap a Pokémon to see each one you have of it; tap one to edit its game, date, nickname, notes,
  flags, or delete it. Deleting a shiny that came from a hunt asks whether to delete the hunt too.

### Own slots for forms and genders
In the view menu (top right) of the Collection and of a save file, under **Own Slots**:
- **Forms**: every form gets its own place in Grid, List and Boxes. A save file only shows the forms its game can have.
- **Genders**: male and female get a place each, where they look different (from Generation 4 on). A catch without a gender counts as male.
- **After the Main Dex**: puts the extra places behind all the others, so the boxes before them don't move.
All off at first, and per device. In save files they have their own count and don't change the Dex progress. Spinda has one place, whatever its spots.

### Tags
Give catches your own labels (competitive, event, favourite…): **Tags** in a catch's details (pick
existing ones or add a new one), or **Add Tag** / **Remove Tag** in mass edit. Filter → **Tags**
shows Pokémon with any of the chosen tags, or **No Tags**.

### Egg Helper
On the hunt screen of a **Breeding** or **Masuda** hunt (the button shows your eggs in boxes of 30), and on the page of every
Pokémon that can be bred.
- **Hatches** shows what comes out of the egg: the first stage of the line.
- **Flame Body or Magma Armor**: turn it on when a Pokémon with it is in your party; the steps halve. Not shown for games
  before Emerald, FireRed and LeafGreen, where it does nothing.
- **Steps** are for one egg, and with five eggs hatching together. They're approximate: the steps for the current egg cycle and
  special days in some games change them a little. Finding the eggs isn't included.
- In a hunt: eggs of this phase, boxes, **Eggs per Hour** (from your timer), **Add Box of 30 Eggs**, and the eggs, boxes and
  steps left to 50 % and 90 %.

### Adding and tapping
Add Catch suggests a game that has the Pokémon and its save file, and asks before adding one the game doesn't have.
Add Shiny and the wishlist also ask when a Pokémon can never be shiny.

- Tapping a Pokémon opens its page everywhere, with **Add Catch**, **Add Shiny**, **Start Hunt** and **Wishlist** and all its
  catches. Holding it gives the same actions as a menu. In a save file both also have **Registered**.
- Add Catch and Add Shiny open the form with everything known filled in. **More** shows the other fields. To add many fast,
  use Fill Boxes.
- After adding, **Undo** shows for a few seconds.
- **All / Shiny / Normal** is under the search field in every view. Shiny leaves out the Pokémon that can never be shiny, unless you saved one.
- New Hunt: switch **Carry Over** on to enter encounters and time from another counter. Done opens the hunt.
- On the wishlist and in bingo, tapping opens the page; hold for Edit Wish, Change Pokémon and Make Free.
- **No Hunt** means found without a hunt.

### Test Mode
**Settings → Test Mode** starts the app over with empty data of its own: hunts, collection, plans, profiles, wishlist, trash,
settings and sync. Your real data isn't shown or changed, and comes back when you turn it off. An orange strip shows it's on.
- **Sync** works in Test Mode with a link of its own. A device in Test Mode only finds other devices in Test Mode, so turn it
  on on both. Its name ends in "(Test)". Your real link stays as it is, and pauses meanwhile.
- To try things with a copy of your data, export a backup first and import it in Test Mode.
- **Delete Test Data** empties Test Mode, its link included. Linked test devices keep their data.
- Shared with the real app: downloaded sprites and encounter data, the app icon and the language of Pokémon names.

### Boxes (Shiny and Normal)
The living Dex as boxes of 30, 6 across, in Dex order like in Pokémon HOME. Every Pokémon keeps its place;
missing ones are shown pale, so you see where a gap is.

- Each box shows its Dex numbers and how many you have; a seal marks a full one. **Go to Box** jumps to a box.
- Tap a Pokémon for its catches. Hold it for **Add Catch** or **Add Shiny** (last game, today, like the quick add in the list).
- Generation, type and **Include Forms** in the filter decide which Pokémon get a place. Turn forms off for boxes that
  match the National Dex (Box 1 = #0001 to #0030). All other filters and the search fade what doesn't match, and a
  search shows only the boxes with a match.
- **All / Shiny / Normal** above the boxes, in the collection and in game profiles. **All** is like the Dex in the games: every Pokémon you have, and
  the ones you have as a shiny appear shiny with a **golden border**. All uses the Normal collection's filter, and Fill Boxes
  adds normal catches there. **+** and holding a Pokémon offer both kinds. Tapping a Pokémon lists its shiny and normal catches.
  In a profile (Grid and Boxes), Shiny and Normal count only that kind, and the border is for shinies still in that save. Registered marks show
  in All and Normal.
- **Fill Boxes**: tap every Pokémon you have, or **Mark Box** for all open places of a box (tap again to clear it), then
  **Save**. Choose **No Date** or a date, and the game (in a profile it's the profile's game). Nothing is added before you save;
  **Cancel** discards the marks. Pokémon you already have can't be marked. In a profile, Mark Box leaves out Mythicals; tap
  those yourself. Shinies added this way count as Chance.
- **Box order** (view button, collection only, both off at first): **New Box per Generation** starts each generation in a new box
  (a form beside its species counts to the species' generation). **Forms in Own Boxes** puts all forms after the last species.
- **Game profiles have boxes too**, in that game's own Dex order (SoulSilver: Box 1 = Johto 001 to 030). The view button in
  the profile switches between Grid and Boxes; until you choose, it follows the collection's layout. A box counts what you
  **own** in that save. A blue book marks registered Pokémon. Each part of a Dex starts a new box. Tap a
  Pokémon, or hold it, to add a catch, mark it registered or show its catches.

### List view (Shiny and Normal)
- The **view button** (next to +) switches between **Grid**, **List** and **Boxes**.
- In the list, the **⊕** on a row marks that Pokémon caught at once, in the game you used last. In
  Shiny it adds a chance find; a shiny row shows ×2, ×3… when you have several.
- **Select** (in the view menu) lets you tick many rows, then **Edit N Pokémon** sets one thing on
  all of them: Caught / Not Caught (with the game for new ones), Game, Currently In, Needs Evolution, or Date
  (including No Date).
  Not Caught removes those Pokémon from the current collection (in Shiny it asks first, since it
  deletes every shiny record of them).

## Done Today
The seal button beside the **+** on the Hunts screen, or the first row in Stats.

- **Encounters, Time, Shinies** of the day, then the shinies, each hunt with its encounters, time
  and pace per hour (from five minutes on), and other catches.
- The arrows or the date go to earlier days. Encounters and time are logged since 0.6.1; shinies
  and catches show for any day by their date.
- Only what you count on this device: linked devices each keep their own day log. Encounters and
  time carried over or corrected in Edit don't count as done today.

## Dex
The **Dex** tab has four views, picked at the top. The filter button in **Pokémon** shows only what's caught, not
caught or has no shiny yet, and filters by generation, type, egg group, ability, the games that have it, and forms.

- **Pokémon**: search by name or number and open a Pokémon's page:
  - Sprite with a **Normal / Shiny** switch, Dex number and types. Tap the sprite to see it large. Switch between Normal and Shiny and, where they look different,
    between Male and Female. **Compare** shows both kinds with a line to drag. With two genders it asks what to compare: Normal and Shiny, or Male and Female.
    The other switch stays, so you can compare a shiny male with a shiny female. A tag over each
    side says what it is. With the moving Black/White sprites, **Moving** switches to the still ones and back; males and females move differently, so they are easier
    to compare standing still. It opens the way you left it.
  - **Your Catches**: how many shiny and normal ones you have; tap to see them.
  - **Evolutions**, with how each step works.
  - **Forms** at the top: every form of the Pokémon, with Mega, Primal, Gigantamax and other battle forms at the end. Tap one to switch the page to it. Normal and
    Shiny work for all of them, also for those that can never be shiny. Catches, hunts, odds and moves of a battle form are those of its Pokémon.
  - **Battle**: **Stats**, **Weaknesses** (all matchups), **Abilities** and **Moves**. Opened from a save file, it shows the values of that
    game, otherwise today's. Tap an ability to see who else has it. Moves opens the list per game: by level, TM, egg, tutor and so on;
    the controller button switches the game. Open an egg move there to see its **Possible Parents** in that game: who can pass it on, and how each
    learns it. "Egg Move" means that parent has to be bred with the move first.
  - **Catch Chance**: every ball of a game with its chance, best first, and how many you need on average. Set level, HP and status. **More** has what single balls
    and games look at: turn, caught before, night or cave, water, your level, whether the Love Ball works, species caught (critical captures), Catching Charm, badges,
    Capture Power and off guard. Opened from a save file, it starts with that game and its number of species. HP is worked out with average IVs. Let's Go, the Legends
    games, Colosseum and XD are left out: how they work isn't known well enough.
  - **Events**: the events that gave it away.
  - **Dex Entry**: the text of the newest game, or of the save file's game. Tap it for the entries of every game; games with the same text share a row. The
    globe button switches between 11 languages. The first time you open a Pokémon, its entries download from PokeAPI; after that they work offline.
  - **Details**: category, generation, gender, egg groups, hatch time, height, weight, leveling rate, base experience and EV yield. **Names** has its name in
    nine languages. **Held in the Wild** lists the items it can hold, with the chance.
  - The page is colored in the Pokémon's types.
  - **Where to Find**: every game it appears in; tap one to unfold its locations, methods, levels and rates,
    outbreaks first. Tap a location to open its page. Needs the
    game's encounter data (downloaded on first use, or all at once in Settings).
  - **Best Odds**, under the four buttons: every game and method it can be hunted with, best odds first; **Show All** opens the whole list (Shiny Charm and
    every bonus on, longest chain). Versions with the same method, odds and lock share a row (X · Y). A lock marks games where an encounter of it is shiny locked.
    New Hunt has the same list under Method; a tap there fills in the game and method.
  - **Start Hunt** (top right) opens New Hunt with this Pokémon.
- **Places**: pick a game (Gold/Silver to Legends: Z-A), then a location. Each method (walking,
  fishing, surfing…) has its table with rates and levels; choose time of day, season, swarm and
  the like where they change the table. **Start Area Hunt** opens New Hunt as an Area Hunt with
  every Pokémon and its rate filled in. A green check means caught, yellow sparkles mean you have it shiny. Opened from a save file,
  only its own catches count, and a blue book means registered. Locked Pokémon of that place are listed under Shiny Locked.

- **Moves**: every move, by name, type and kind (physical, special, status). A move's page shows its type, power, accuracy, PP and
  effect in the chosen game, where its TM is, and who learns it.
- **Items**: balls, evolution items, held items, berries, Mega Stones and more. The filter shows one game only. An item's page says what it
  does, per game where to find or buy it, and which wild Pokémon can hold it.
- **Type Check** (tools button, top left): choose an opponent, or one or two types, and the generation. **Attack With** hits hard, **Not Very
  Effective** doesn't, and **Avoid Against** lists the types its attacks are strong against.
- **Natures** (tools button): the stat each nature raises (red) and lowers (blue).
- **Abilities** (tools button): every ability with what it does. Open one for the Pokémon that can have it.
- **IV Calculator** (Stat Check before 0.8.11; tools button, on a Pokémon's page and in Battle Details): choose Pokémon, game, level and nature. Below each stat is its range from the worst to
  the best IV. Type in the stats you see and the IVs that fit appear; green can be perfect. Enter EVs if it was trained. Not for Let's Go and the Legends games.
  Three things narrow the IVs down further:
  - **Add Another Level** keeps the stats you typed and starts the next level. Swipe a level to remove it.
  - **Characteristic** (Generation 4 and later): the line in the summary, such as "Likes to run". It names the highest IV.
  - **Rating in the Game** (Generation 7 and later): what the game's IV check says per stat. Leave out stats that were hyper trained.
  - **Hidden Power** shows its type once the IVs leave only one (Generations 2 to 7).
- **EV Training** (tools button): choose a stat and a game (Generation 3 and later, not Let's Go or the Legends games). **Best Places** lists each place once, with its best way to
  battle and the points per battle on average; a horde counts as five Pokémon. Below are all wild Pokémon that give points. Scarlet and Violet have no wild rates, so only
  the Pokémon are listed.
- **Catch Chance** and **Egg Helper** (tools button): choose a Pokémon first. **Sandwich** opens with every type to choose from.
- **Running Now**, at the top of **Events** (tools button): events and gift codes with their last day. Open one for how to get it and the code, with a copy button. **Add Catch**
  starts the catch, **Got It** ticks it off. The list comes with the game data and is updated by hand, so it can miss some.
- On **Hunts**, a row shows the running event that ends next, for games with a save file, hunt or catch. The X dismisses it (hold for **Dismiss All**).
- **Events** (tools button): Pokémon given away from Generation 2 to 9, newest games first. Search by Pokémon, event, trainer, ID No., game or language. A page shows what the
  card gives, and **Add Catch** starts a catch with everything filled in. A green check means you have one from it. Generations 2 and 3 have only the names.

**Newer games**: Brilliant Diamond/Shining Pearl have full rates, except the Grand Underground.
Legends: Arceus, Scarlet/Violet and Legends: Z-A list what appears where with levels, but no spawn rates
in the wild (add your own in the Area Hunt); Tera Raids do have rates. In Scarlet/Violet, **Near
the Border** lists Pokémon that only wander in from a neighbouring area. **Mass Outbreaks** (Paldea, Kitakami,
Terarium) list which Pokémon can have an outbreak in which biome, without levels. **Weather** is what a
place can have; it doesn't decide which Pokémon appear.

**Not in this game**: starting a hunt for a Pokémon the game doesn't have asks first (eggs excepted).

**Shiny-lock warning**: starting a hunt for a Pokémon that is shiny locked in that game (or can
never be shiny) asks first. **Start Anyway** if you're hunting a different encounter of it.

## Game profiles
A profile is one save file of one game. Open the **game controller** at the top left of
Collection and choose **New Profile**: pick the game and a name (several profiles per game are
fine). If you already logged catches from that game, it offers to add them.

- **Goal**: what the save file shows and counts. Choose it in New Profile, or later in **⋯ → Edit Profile**.
  Your other catches stay saved. Each game only offers the goals that make a difference:
  - **Regional Dex**: everything in the game's own Dex.
  - **Shiny Charm**: the Pokémon the game asks for before it gives you the charm, without Mythicals. That's the National Dex in
    Black 2/White 2, X/Y, Omega Ruby/Alpha Sapphire and Brilliant Diamond/Shining Pearl, only Galar in Sword/Shield, only
    Paldea in Scarlet/Violet, and the regional Dex in the others. Legends: Arceus also wants research level 10 for each.
    Legends: Z-A gives the charm for research level 50, so it doesn't have this goal.
  - **One part**, such as Isle of Armor or Kitakami, in games with several.
  - **Only Generation 2** (the number depends on the game): just the Pokémon new in that generation, in the game's order.
  - **National Dex**: every Pokémon up to that game, by National Dex number. A crossed circle marks the ones the game doesn't
    have at all; bring them in from another game. Mark Box leaves them out.
- **What's Missing** opens from the save file. In **Shiny** it lists the shinies you still need, without the ones that are always locked in the game:
  - **Hunts** (Shiny only): the best method in this game with its best odds. The target button starts the hunt; Places and Other have it too.
    In Sword and Shield, **Hide Dynamax Adventures** shows the next best method instead and leaves out the Pokémon that only appear there.
  - **Places**: every location with something you still need, most first (or in the game's order). Tap one for methods, levels
    and rates. Rates are for the usual conditions; otherwise the row says what it needs, such as At night.
  - **Evolve**: missing Pokémon you can get by evolving a normal one you still have in the save, and how in that game. **You Have
    More Than One** comes first, because you keep one. Catches marked Needs Evolution are on top, and leave Places.
  - **Other**: what you can't simply catch again. **Only Once** (gifts, legendaries, trades in the game) with the place, **Breed**, **Evolve**
    (from something you don't have yet), **Trade** with the version that has it, and **Not in This Game**.
- **TMs** opens the save file's checklist: tick what you have, tap a TM for its move. The filter shows only the missing ones.
  Ticks sync and are in backups. Legends: Arceus has no TMs.
- **Filter** (top left) has the Collection's filters, such as Needs Evolution. All save files share one.
- The profile shows that game's regional Dex in its order and sections. Tap a Pokémon to add a
  catch or a shiny, mark it as registered, or see its catches.
- **Owned**: in that save now. **Registered**: in the Dex but not owned (earlier evolution stages,
  or marked by hand). Progress counts both, Mythical Pokémon included.
- Catches in a profile are real catches: they show in the whole collection and in Stats. Catches
  added outside a profile never appear in it; use **Profile** in a catch's details or mass edit to
  assign one.
- In New Hunt, pick a **Profile**: the shiny you find goes into it.
- The Hunts screen shows a card for one profile; choose which (or Hide) from its menu.
- **Version exclusives**: a missing Pokémon your game can't get on its own shows a label
  in the other game's color
  with the version that can (e.g. **Shield** in a Sword profile); tap it for the details. Based on
  the encounter data.

## Wishlist and Bingo
Open it from the Hunts **+** menu (**Wishlist & Bingo**) or the Wishlist card on the Hunts screen.

- **List**: tap **+** to add a Pokémon, or use the **star** on a Pokémon page in the Dex. Wishes are
  grouped by priority (High, Medium, Low); hold one and choose Edit Wish to set its priority, a game, a ball (only shinies from
  that game and in that ball count) and notes. Found Shiny fills in the ball of an open wish. The **scope** button starts a hunt for it. Once you catch that shiny
  (after adding the wish), it moves to **Caught**. Swipe to delete.
- **Bingo**: **⋯ → New Card**: name, size (3×3, 4×4, 5×5), Free Centre, then **Random** (from your
  wishlist, all Pokémon, a generation or what a game can get; optionally only Pokémon without a
  shiny yet) or **Choose Myself** (an empty card). **Game** limits which shinies count; **Count
  Earlier Shinies** off means only shinies from today on. Cells fill as you catch; finished rows,
  columns and diagonals are highlighted. Tap a cell to start a hunt, add it to the wishlist, change
  it or make it free. **Card Settings** changes name, game and start date; several cards can be
  switched in the ⋯ menu.

## Sandwich helper
For Scarlet/Violet: the **Sandwich** button on a wild hunt, or on a Pokémon's page.

- **Type** starts with your target's. The recipes give Sparkling, Encounter and Title Power Lv. 3 for that type;
  the easiest comes first. Make them in creative mode; the pieces listed must stay on the bread. Every recipe
  needs two Herba Mystica.
- **Where to Get Herba Mystica** lists the five and six star Tera Raids that can drop it. Choose stars, kind and area; bosses that can give all five kinds come first.
  The chance counts for each kind a raid has.
- **Odds** compares hunting without and with the sandwich. In a hunt you can set its Sparkling Power right there.
- **Timer**: 30 minutes, also shown on the hunt screen. Started from a hunt with a Pokémon of that type, it sets the hunt's
  Sparkling Power to Lv. 3 and puts it back when the time is over or you stop it. It turns orange when the sandwich is over. The app
  must be open for the haptic; there is no notification.
- Sparkling Power works for wild Pokémon only, not for eggs or raids.

## Odds calculator
Dex tab, tools button at the top left. Pick a game, method, bonuses and (for chains) the chain length: it shows the odds,
the expected encounters, when you reach 50 / 90 / 99 %, the chance within 500 and 1,000, the chance
by your own encounter count, and the odds curve. For a chain, they count on it growing with every encounter from the length you set.

## Stats

Tap a row in **By Game**, **Where They Are Now** or **By Method** to open the shiny Collection with that filter. The name at the top closes it and
brings back your own filter, view and save file.
Totals, phases, unique Pokémon, total encounters and time (all hunts plus shinies added by hand),
average encounters per shiny (chance finds and 0-encounter hunts left out), average hunt time
(time since the previous shiny of the hunt; chance finds and No Duration left out), luckiest and longest finds (tap one to
open that catch), and shinies per game and per method.

- **Luck**: for each hunted shiny, the share of hunters at the same odds who would still be
  hunting after that many encounters ("Luckier than 72 %"). Stats shows your average; a catch's
  details show its own. Chance finds have none.
- **Hunting Calendar**: a year with every day shaded by its encounters (four steps, from your quietest to your
  busiest days) and a yellow frame on days with a shiny. Tap a day to open it.
- **Year in Shinies** (button at the top right): a year's shinies, encounters, time, luck, favourite
  method, top game, best month, luckiest find and longest hunt. Tap a highlighted Pokémon to open
  that catch.
- **Odds curve** (chart button on the counter screen): your chance of having found it by each
  encounter count, where you are now, the chance within the next 500 and 1,000, and when you
  reach 50 % and 90 %. For a chain, it counts on the chain growing with every encounter.

- **Goals**: starters, Eevee's family, one of every type, Unown letters, Vivillon patterns, the living Dex and each generation, for the shiny and the normal
  collection. Tap one for what's missing and what's done. The pin puts it on the Stats screen (per device). A catch counts as what it is now.

## Achievements
**Stats → Achievements**: every achievement with its medal, your progress to the next tier and a dot per
tier. They are worked out from your collection, hunts, profiles, wishes and bingo cards. Reaching a
tier shows the medal with confetti and haptics (tap to go on), after saving a catch or leaving a hunt.
Each device celebrates on its own.

## Settings
Open Settings with the **gear** at the top left of the Hunts screen.

- **Sprites**
  - **Style**: Pokémon HOME (3D renders), Pixel (classic in-game sprites), Black/White, or Black/White (Moving). Newer Pokémon have Black/White
    sprites made by fans. Pokémon you don't have yet stay still, and so does everything while **Reduce Motion** is on in iOS.
  - Sprites download as you scroll and stay on the phone. **Download All** fetches every sprite of
    the chosen style (about 2,800 images: roughly 50 MB for HOME, about 12 MB for Pixel, 3 MB for Black/White, 160 MB for the moving ones) so the app works
    offline. Keep the app open while it runs; if it stops, tap Download All again to continue.
  - **Delete Downloaded Sprites** frees the space; they download again when needed.
- **Game Data**: how many games' encounters, moves and item places are downloaded (about 13 MB for everything),
  **Download All**, and **Delete Game Data** (Dex entries too). What a page needs also loads by itself. **Data From** is the day of the data you're using. The app looks
  for corrected data once a day (if **Check for Updates** is on); **Check Now** does it right away. Some changes start with the next launch.
- **Names and Pictures → Pokémon Names**: the language of Pokémon names, on this device. The rest of the app
  stays English. A few forms have no translated name and keep the English one. Plan requests always use English names.
- **Names and Pictures → Game Logos**: logos for the 11 games that have a freely licensed one (Gold, Silver,
  Ruby, Sapphire, Emerald, FireRed, LeafGreen, Colosseum, Platinum, Shining Pearl, Legends: Arceus). Off: every game shows
  its box-art Pokémon.
- **Events → Remind Me Before They End**: a notification at 18:00, two days before a running event ends. Only for the ones Hunts would show. Off at first.
- **Mac → Menu Bar Counter** (Mac only): the count of the current hunt in the menu bar.
- **Theme → App**: the colour of the whole app. **Default**, eight colours, or **Current Hunt's Type**: the type of the hunt
  whose timer runs, else the one you counted last (not one on hold). Without an open hunt it looks like Default.
- **Theme → Hunt Screen**: **Same as App**, **Target's Type** (the colour of the hunted Pokémon's type) or a colour of its own.
  With the app on Current Hunt's Type, each hunt shows its own type. Both are per device.
- **Hunt Screen → Milestones**: the notices on the counter screen (default on).
- **Chance Games**: tick the games whose chance finds count in Stats → By Method. Other stats aren't affected. New games count by default.
- **App Icon**: pick one of 17 shiny Pokémon icons. iOS confirms the change with a message.
- **Trash**: see [Trash](#trash).
- **Export Backup** saves a JSON file (e.g. to iCloud Drive). Do this before reinstalling.
- **Import Backup** adds everything from a backup that isn't already in the app; nothing is
  overwritten. Backups from ShinyTracker 0.0.1 work too (everything comes in as shiny).
- **Check for Updates** (About): when on, opening the app checks GitHub for a newer release. If there
  is one for iPhone, a pop-up offers **Open Release** (the release page, to download the new IPA) or
  **Later** (asks again next launch). Off: no checks for updates or new data.
- **What's New**: the first time you open a new version, a sheet shows that version's changes.

## Trash
Deleting a hunt, catch, route plan, profile, wish or bingo card shows an **Undo** bar for a few seconds and
puts it into **Settings → Trash** for 30 days. **Restore** puts it back as it was, and it returns on linked devices
too. A restored profile gets its catches and hunts back, unless they joined another profile. Items that another
device deleted land in this device's trash as well. Swipe to delete one for good, or **Empty Trash**. The trash isn't
in backups.

## Share card
The share button on a catch makes a picture of it: sprite, name, ball, game, date, encounters, odds and time (what's
known). **Share** sends or saves it.

## Local sync

Update all linked devices to **0.4.1**. Existing links stay in place. A device running 0.4.0
cannot sync with 0.4.1 and will need the update. Skip linking if you are already linked.

1. Open **Hunts → gear → Sync** on both devices on the same local network. Turn on **Find Devices**
   and allow local network access. The app advertises its device name while this switch is on.
2. On the device already in your group, tap the new device under **Nearby**. If it is missing, use
   **Connect by IP Address** and enter its local IP. Manual connections use TCP port 47652.
3. Compare the six digits on both screens. Tap **Link** on the new device only if they match.
   Tap **Cancel** for any unexpected request. A device in another group must unlink first.
4. Switch **Find Devices** off. Linked devices still connect while the app is open. Check the
   **Connected** or **Offline** status beside each device. Changes usually arrive within a second.
   Reopen both apps to catch up after working offline.

Start, pause or resume a hunt timer on any linked device. Each device shows the elapsed time
using its own clock. Keep automatic date and time enabled. **Edit Hunt → Time** corrects the
elapsed time and keeps a running timer running. Holding or completing a hunt stops it.

Hunts, catches, route plans, deletions, saved filters, Shiny Charm per game, the last game
used and Stats chance games sync. Changing a default leaves existing hunts alone. Navigation,
collection mode, layout, active filters, sprites, icon, updates and discovery stay local.

Count on one device at a time. Independent edits merge automatically. Concurrent increases
use the higher count. A newer reset or decrease applies exactly. A reset on one device and
an independent increase on another require a choice.
A badge on the gear shows open conflicts, and a hunt with one has a **Sync Conflict** button.
For other simultaneous edits, go to **Sync → Conflicts**. **Keep This Device** and **Keep Other**
choose one version, including a deletion. **Keep Both** saves the other version as a new hunt or
catch when neither version was deleted. Your current version stays in use until you choose.

Use the minus button beside a linked device to remove it. Other devices learn of the removal
when they next sync. **Unlink This Device** leaves the group and keeps the local collection.
If a device was offline when it unlinked, remove its old entry on a remaining device before
linking it again. Keep separate backups since deletions travel between linked devices.

## Route plans

Plans live in the **Plans** section of the Hunts screen.

1. **+ → Plan Request:** pick the game, the generations, and **Also Allowed** games (it starts with
   the game's counterparts, e.g. Omega Ruby for Alpha Sapphire). The route uses only those games;
   anything they can't provide is listed under "Not available". The request lists what you're missing and
   what you own, plus instructions for the agent. Share it to Claude (or copy it into a chat).
2. Claude researches the route itself (locations, methods, items, trades) and answers with a plan JSON.
3. **+ → Paste Plan** (tap Paste, or paste into the box) or **Import Plan File**. Opening a plan `.json`
   from Files also imports it.

In a plan:
- Every Pokémon has a box. Ticking it adds the Pokémon to your **Normal** collection in the plan's game
  (or the game the plan names for that Pokémon). Unticking offers to remove the newest record.
- **Profile** at the top is the save file those catches go into, one per game of the plan. Choosing one offers to add the
  plan's catches that aren't in a save file yet.
- Pokémon you still need show their places at the stop: method, level, conditions and rate. **Best** is a higher rate and what
  it needs. If the Pokémon isn't found at the stop, you see its best place in the game.
- The orange arrows add an earlier stage you caught, marked **Needs Evolution**. The Pokémon is ticked once it has evolved: tap its
  box and choose **Mark as Evolved**, or use **Evolve** on its page. Catches you marked outside the plan show up too.
- Pokémon you already have, or catch another way, are ticked automatically.
- Tap a Pokémon to see its box, with a yellow outline around the place it goes to: in the save file chosen under Profile, otherwise in the
  Collection. Only the checkbox ticks it.
- A ticked Pokémon or task turns grey and moves to **Completed** at the end of the plan after 10 seconds. Tap it again before that
  to take it back. Later, untick it in Completed. Stops and steps with nothing left move too.
- A Pokémon from an allowed game is recorded in that game. If its game isn't one the app knows
  (Pokémon GO, an event), ticking it asks which game to record.
- **Helper** Pokémon (a Day Care Ditto, a Scyther for Scizor) and plain tasks are ticked by hand and never
  count toward the collection.
- The orange ⚠ marks something the agent couldn't verify. Source links sit under each stop.
- **… → Export for Obsidian** writes the plan as Markdown with nested checkboxes.
- A plan moves to **Completed** once every Pokémon in it is caught.

## The Mac app
Everything works as on the iPhone. The differences:
- **Sidebar** instead of tabs, with your save files (instead of the menu at the top of Collection) and Settings (Command-comma).
- What you open shows in a **side page** beside the list; the list marks it. Deeper pages have a back arrow there (Command-[).
- Right-click where you hold on the iPhone.
- **Floating Counter** (button beside Settings): count, +1 (or the Pokémon of an area hunt) and timer in a small window over all apps. The name
  at the top picks the hunt; by default it's the one whose timer runs, else the one counted last.
- **Menu bar counter**: the same under the menu bar's count.
- Closing the window keeps the app, the counters and sync running.
- The app icon you pick shows in the Dock while the app runs.
- **Current plan beside the Collection**: with nothing else open, the right side shows the current route plan, in a save file the one for it. Click a
  Pokémon in the plan to see its box in the middle; click its name at the top to go back. The map button switches between several plans.

## Hunts on hold

Swipe a hunt to either side and tap **Hold**, hold it and choose **Put on Hold**, or tap the pause button on its counter. The timer stops and the
hunt moves to the greyed-out **On Hold** section at the bottom. Resume the same way.

## Counting from the list

Hold an active hunt for **+1** (its step), **Start Timer** or **Pause Timer**, and **Put on Hold**. In an area hunt, +1 asks which Pokémon you met.
Counting starts the timer, as in the hunt.
