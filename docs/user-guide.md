# User guide

Up to date as of 0.9.9

## Global Search
- **Pull down** at the top of any page until the bar turns white, then let go, also on a hunt's counter. Pages that a pull down closes, such as Settings and forms, don't have it. On the Mac also **View → Global Search** (Shift-Command-F). **Settings → Pull Down for Global Search** turns the pull off.
- The search bar opens at the bottom, over the page you were on. The results appear above it once you type. Close it with **X** or by tapping the page.
- It finds Pokémon (name, form or Dex number), your hunts, catches, save files, wishes and plans, and places, moves, items and abilities.
- Your own texts count too: nicknames, notes, tags, trainers, ID numbers, places, events, marks and ribbons of a catch, the lists and notes of a wish, and the stops and tasks of a plan.
- Pokémon are found by their names in all languages ("Glumanda" finds Charmander).
- The **best match** comes first; a Pokémon also has **Add Catch** and **Hunt**. Everything else is below, by kind; **All** shows the rest of a kind.
- Places are found in the games whose places are downloaded.

## Hunts

The **current hunt** is at the top: the one whose timer is running, otherwise the one you counted last. It has **+1** (or its step) and the timer; tap its name or number to open
it. It is chosen when you open the screen, so nothing moves while you count. Below it are the other active hunts, tiles for your save file, a running event and the wishlist, then **Plans**, **Completed**
and **On Hold**. Tap **+** at the top to start a hunt.

### New Hunt
- **Pokémon**: tap the name at the top to search by name, form ("alolan vulpix") or dex number ("#25"). Accents, punctuation and word order don't matter, in any search field.
- **Game**: the last three games as buttons, all others behind **…**, grouped by generation.
- **Method**: every method of that game with its odds, best first. Chains show the best odds they reach.
- **Bonuses**: only the ones that change the odds for that game and method:
  - **Shiny Charm**: shown for every game that has the charm, also where it doesn't change the
    odds (then it only marks the shiny as found with the charm). Remembered per game once you turn it on;
    change it later in the hunt's Edit screen.
  - **Lure** (Let's Go).
  - **Sparkling Power** Lv. 1–3 (Scarlet/Violet wild and outbreaks; Legends: Z-A Hyperspace).
  - **Research Level**: below 10, Level 10 or Perfect (Legends: Arceus).
  - **Diglett Bonus** (BDSP Grand Underground).
  - **Shiny Parent** (Gen 2 breeding: 1/64).
- **Start Hunt** shows the odds with your choices.
- **Presets**: **Save as Preset** (also in a hunt's Edit) keeps the game, method, Shiny Charm and bonuses, never a Pokémon. Start from one with
  **+ → Presets**, or fill one in with the **Presets** row; Pokémon you already chose stay. New Hunt then shows only the
  preset's card; tap it to change the game, bonuses or method for this hunt. **+ → Presets → Edit Presets** changes, adds and
  deletes them; so does holding one. The list shows their odds, as cards or tiles. Each device keeps its own; they aren't in backups or sync.

### Area Hunt
- In **New Hunt**, switch **Single / Area**. Give the area a name (optional), then **Add Pokémon**
  for everything you meet there. Tap the **star** to make one a target (optional: without targets
  the counter shows the normal odds and chance, and every shiny found is simply logged).
- **Rate**: each Pokémon's encounter rate in % (optional). Rates are scaled to 100 %; Pokémon
  without a rate share what's left, or count equally when none is known.
- **Encounters / Time** per Pokémon: what you already have on another counter. Shown with **Carry Over** on;
  the hunt starts from the totals. Single hunts have the same.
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
- **A tap anywhere** adds an encounter (or your step) and starts the timer; in an Area Hunt, tap the Pokémon you met. **−** takes them back.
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
  encounters, time and running total, then the phase you're in. At the top: shinies, total, encounters per shiny and time. Also on each catch from a hunt.
- **Sandwich** (Scarlet/Violet wild hunts): see [Sandwich helper](#sandwich-helper).
- **Chain / Combo / Battled / Cleared**: for methods whose odds grow with a count. It goes up with
  every encounter. **Chain Broke** sets it back to 0 (not shown for Number Battled and outbreak
  clears, which never reset).
- **Milestones**: passing 50 % or 90 % chance, or 1×, 2× or 3× the odds, shows a short notice with a
  haptic (for an Area Hunt with targets: the target odds). Each phase starts over. Switch it off in
  Settings → Hunting.
- **Found Shiny**: pick the target to finish the hunt, or **Phase** plus the Pokémon you found to
  log it and keep hunting (the phase counter starts again; the total keeps going).
- **Edit** (sliders icon): change the method, encounters, chain, step, bonuses, notes; reset the
  counter; delete the hunt (its shinies stay in the collection; see [Trash](#trash)).
- A completed hunt can be resumed with **Resume Hunt**. **Edit → Mark as Completed** puts it back without logging the shiny again.

### Widgets (iPhone)
- **Home Screen**, each about one hunt: **Hunt** (small: name, sprite, encounters and game; wide: also method, odds, chance by now and the time to 90 %), **Big Number**
  (encounters, chance and odds) and **Chance** (a ring that fills with your chance by now). Choose the hunt with **Show in Widget**, in the menu you get by
  holding a hunt or in Edit. Without a choice it's the active hunt with the most encounters. A completed one stays, with a sparkle, until you choose another.
- **Three Hunts** (Home Screen, wide): the hunt of the other widgets first, then your active hunts with the most encounters. Tap a row to open that hunt.
- **Lock Screen**: **Current Hunt** (round, or wide with your chance by now and the game) and **Current Hunt, Chance** (round, with a ring). They show the
  active hunt with the most encounters. Hunts on hold don't count.
- Their colors follow Color and No Color.
- Tap a widget to open its hunt. An open page closes for it; a form you typed something into stays open instead. They update when you leave the app. In Test Mode they show its hunts.

### Hordes
Horde Encounters step by 5: odds are per Pokémon and a horde shows five.

## Collection
- The top shows how many Pokémon you have and, in All, how many as a shiny. **All / Shiny / Normal** below it switches between everything, your shiny collection and your
  normal one. Shiny and Normal are separate: a shiny Charizard doesn't count for the normal dex.
- The **grid** is split into regions, each with its progress. Tap a region to fold or unfold it; the app remembers which are open. A search, or a filter with few results, shows everything it finds.
- Every species plus forms you can hunt (regional forms, Rotom, Lycanroc, Oricorio, etc.). Caught
  Pokémon show in their types' colors, a shiny with a golden border; the rest are dark. The top counts what the current filter covers.
- An orange arrow marks a Pokémon you flagged **Needs Evolution** (it still counts as caught). What it becomes shows in color with an orange border and
  is counted as **to Evolve**, not as caught. Tap **to Evolve** at the top to see only the catches waiting; tap it again for all. With several evolutions or stages, choose one under **Evolves To** on the catch; until then nothing lights up.
  The switch only shows while there's something left to evolve into. Each catch has its own: of three Charmander, one can wait for Charizard, one for Charmeleon, and one stays a Charmander.
- Open the lit-up Pokémon and tap **Evolve** once it has evolved. With several catches waiting, choose which one.
- **Filter** (beside the search) opens the filter. The button is yellow while a filter is set.
  - At the top: **All**, **Caught** or **Missing**.
  - Below it is what you chose, each with an ✕ to take it out, and your saved filters. **Save** names the current one; tap a saved filter to use it, hold it to
    delete it.
  - **Type**, **Generation** and **Caught In** are on the page to tap. **…** has all games.
  - **Add Filter**: Ball, Gender, Tags, Save File (in the Collection), Currently In, Date, Egg Group, Needs Evolution, Evolved, No Forms, and in Shiny Method, Found By and
    **Encounters** (with the hunt time in minutes). **Flags** has Phase, Shiny Charm, Has Nickname, Has Notes, Event, No Date and No Duration; all chosen flags must match.
    None or Not Set finds the catches without one.
  - **Battle Details**: Nature, Ability, Held Item, Moves, Level and **Perfect IVs** (how many are at the highest value). Ability, Held Item and Moves
    list what your catches have.
  - **Collector Details**: Marks, Ribbons, Tera Type, Size and Alpha.
  - Several values in one section match any of them; different sections must all match. A Pokémon
    shows when at least one of its records matches. Missing ignores the sections about catches.
  - The yellow button shows how many Pokémon match and closes the filter. **Reset** clears everything. Shiny and Normal each keep their own filter.
- **Edit several Pokémon**: choose **Select** in the view menu (Grid and List), tap the Pokémon, then **Edit**. Choose everything you want to change: **Caught** or
  **Not Caught**, game, ball, gender, and under **Change More** the date, tags, save file, Currently In and Needs Evolution. What you don't touch stays. **Not Caught** deletes
  their catches, after asking.
- **Choosing a Pokémon** works the same everywhere: tiles, or cards with the button beside the search. The last four you used are at the top.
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
- **Battle Details** (under Add More): level, nature, ability, held item, up to four moves, IVs and EVs. All optional. **IV Calculator** works out the IVs from its stats; **Use These IVs** saves those where only one fits. **All IVs 31** fills them in.
  With level, nature and all six IVs, its own stats show as a hexagon, here and on its page. EVs left out count as 0. Let's Go and both Legends games have no hexagon.
- **Collector Details** (under Add More): Tera type, size and marks to tap; under **More** OT and ID No., with place, ribbons and language one tap away. Only what
  the catch's game has shows, and what the game it is in now adds. OT, ID No. and language come from the save file (**Edit Profile → Trainer**) and show
  in grey; fill them in only when the catch differs, for example after a trade.
- **Event**: turn it on for a Pokémon you got at an event and choose which one. The list starts with the events of its species, the catch's game first. OT, ID No.,
  level and ball are filled in where they are still empty and the event has only one. **Not in the List** just marks it as an event.
- **Ball**: the last ones you used are on the form, **All Balls** has the rest, the ones of the catch's game first, with a search.
- **Form**: for the Pokémon with several, such as Unown, Vivillon, Furfrou, Alcremie or Arceus. Choose it on the catch; without one it counts as the first form.
- **Spots** (Spinda only): drag the four spots until they match your game; each one stops where the game's own range ends. You needn't touch the spot itself, the
  nearest one follows your finger. Or tap a spot's button (**Left Ear** and so on) and move it one pixel at a time with the arrows; hold one to go on. **Number** is the eight-digit personality value or encryption constant (0–9, A–F), if you know it. **Remove Spots** takes
  the pattern out. The picture is always the pixel sprite. Spinda's page lists them under **Your Patterns**.
- **Evolved To**: pick what it has evolved into (only its own evolutions are offered; hidden for
  Pokémon that don't evolve). Its own screen still shows the form you caught
  (with an "Evolved to …" badge), but the collection lists and counts it as the evolved form.
- Close the keyboard with **Done** above it, or by swiping down on the form.
- Tap a Pokémon to see each one you have of it; tap one to edit its game, date, nickname, notes,
  flags, or delete it. Deleting a shiny that came from a hunt asks whether to delete the hunt too.

### Own slots for forms and genders
In the view menu (beside the search), under **Own Slots**:
- **Forms**: every form gets its own place in Grid, List and Boxes. A save file only shows the forms its game can have.
- **Genders**: male and female get a place each, where they look different (from Generation 4 on). A catch without a gender counts as male.
- **After the Main Dex**: puts the extra places behind all the others, so the boxes before them don't move.
All off at first, and per device. In save files they have their own count and don't change the Dex progress. Spinda has one place, whatever its spots.

### Tags
Give catches your own labels (competitive, event, favourite…): **Tags** in a catch's details (pick
existing ones or add a new one), or **Add Tags** / **Remove Tags** when editing several Pokémon. Filter → **Tags**
shows Pokémon with any of the chosen tags, or **No Tags**.

### Egg Helper
On the hunt screen of a **Breeding** or **Masuda** hunt (the button shows your eggs in boxes of 30), and on the page of every
Pokémon that can be bred.
- The top shows what comes out of the egg: the first stage of the line.
- Opened from the Dex, it takes the running egg hunt of that line in the chosen game. Without one, **Start Hunt** opens New Hunt, and the chances count from the first egg, for
  Masuda or Breeding. They use the Shiny Charm if you had it on in your last hunt of that game.
- The box is the one you're filling; the arrows go back to the full ones.
- **Flame Body or Magma Armor**: turn it on when a Pokémon with it is in your party; the steps halve. Not shown for games
  before Emerald, FireRed and LeafGreen, where it does nothing.
- **Steps** are for one egg, and with five eggs hatching together. They're approximate: the steps for the current egg cycle and
  special days in some games change them a little. Finding the eggs isn't included.
- In a hunt: the box you're filling, egg by egg, then the eggs of this phase, boxes (2 + 12 is two full boxes and 12 eggs), **Eggs per Hour** (from your timer), **Add Box of 30 Eggs**, and the eggs, boxes and
  steps left to 50 % and 90 %.

### Adding and tapping
Add Catch suggests a game that has the Pokémon and its save file, and asks before adding one the game doesn't have.
Add Shiny and the wishlist also ask when a Pokémon can never be shiny.

- Tapping a Pokémon opens its page everywhere, with **Add Catch**, **Add Shiny**, **Start Hunt** and **Wishlist** and all its
  catches. Holding it gives the same actions as a menu. In a save file both also have **Registered**.
- Add Catch and Add Shiny open the form with everything known filled in, all on one page. Tap a button under **Add More** for the other fields; the ✕ beside one takes it out again. Edit Catch has the same page. To add many fast,
  use Fill Boxes.
- After adding, **Undo** shows for a few seconds.
- **All / Shiny / Normal** is under the search field in every view. Shiny leaves out the Pokémon that can never be shiny, unless you saved one.
- New Hunt: switch **Carry Over** on to enter encounters and time from another counter. Start Hunt opens the hunt.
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

- Each box shows its Dex numbers and how many you have; a seal marks a full one. They are below each other, and **Go to Box** jumps to one.
  **One Box at a Time** in the view menu shows a single box instead, in the Collection and in save files:
  swipe to the next, tap a number, or **…** for all of them. Each number shows how full its box is.
- Tap a Pokémon for its catches. Hold it for **Add Catch** or **Add Shiny** (the form, with your last game and today filled in).
- Generation, type and **Include Forms** in the filter decide which Pokémon get a place. Turn forms off for boxes that
  match the National Dex (Box 1 = #0001 to #0030). All other filters and the search fade what doesn't match, and a
  search shows only the boxes with a match.
- **All / Shiny / Normal** above the boxes, in the collection and in game profiles. **All** is like the Dex in the games: every Pokémon you have, and
  the ones you have as a shiny appear shiny with a **golden border**. All uses the Normal collection's filter, and Fill Boxes
  adds normal catches there. **+** and holding a Pokémon offer both kinds. Tapping a Pokémon lists its shiny and normal catches.
  In a profile (Grid and Boxes), Shiny and Normal count only that kind, and the border is for shinies still in that save. Registered marks show
  in All and Normal.
- **Fill Boxes**: tap every Pokémon you have, or **Mark Box** for all open places of a box (tap again to clear it), then
  **Add**. The game and the date are at the bottom while you mark (in a profile it's the profile's game); tap **No Date** to choose a date. Nothing is added
  before that; **✕** discards the marks. Pokémon you already have can't be marked. In a profile, Mark Box leaves out Mythicals; tap
  those yourself. Shinies added this way count as Chance.
- **Box order** (view button, collection only, both off at first): **New Box per Generation** starts each generation in a new box
  (a form beside its species counts to the species' generation). **Forms in Own Boxes** puts all forms after the last species.
- **Game profiles have boxes too**, in that game's own Dex order (SoulSilver: Box 1 = Johto 001 to 030). The view button in
  the profile switches between Grid and Boxes; until you choose, it follows the collection's layout. A box counts what you
  **own** in that save. A blue book marks registered Pokémon. Each part of a Dex starts a new box. Tap a
  Pokémon, or hold it, to add a catch, mark it registered or show its catches.

### List view (Shiny and Normal)
- The **view button** (beside the search) switches between **Grid**, **List** and **Boxes**.
- In the list, the **+** on a card opens Add Catch for that Pokémon, with the game you used last. In
  Shiny, Shiny is already on; a card shows ×2, ×3… when you have several.
- **Select** (in the view menu, for the list and the grid) lets you tick many Pokémon, then **Edit N Pokémon** sets one thing on
  all of them: Caught / Not Caught (with the game for new ones), Game, Currently In, Needs Evolution, or Date
  (including No Date).
  Not Caught removes those Pokémon from the current collection (in Shiny it asks first, since it
  deletes every shiny record of them).

## Done Today
The seal button beside the **+** on the Hunts screen, or the first tile in Stats. It opens the Hunting Calendar on today.

- **Encounters, Time, Shinies** of the day, then the shinies, each hunt with its encounters, time
  and pace per hour (from five minutes on), and other catches.
- Tap another day of the month, or use the arrows for other months. Encounters and time are logged since 0.6.1; shinies
  and catches show for any day by their date.
- Only what you count on this device: linked devices each keep their own day log. Encounters and
  time carried over or corrected in Edit don't count as done today.

## Dex
The **Dex** tab has four views, picked at the top. The filter button in **Pokémon** shows only what's caught, not
caught or has no shiny yet, and filters by type, generation, the games that have it, egg group, ability and forms. The button at the bottom
shows how many match and closes the filter.

- **Pokémon**: search by name or number and open a Pokémon's page:
  - Sprite with a **Normal / Shiny** switch, Dex number and types. Tap the sprite to see it large. Switch between Normal and Shiny and, where they look different,
    between Male and Female. **Compare** shows both kinds with a line to drag. With two genders it asks what to compare: Normal and Shiny, or Male and Female.
    The other switch stays, so you can compare a shiny male with a shiny female. A tag over each
    side says what it is. With the moving Black/White sprites, **Moving** switches to the still ones and back; males and females move differently, so they are easier
    to compare standing still. It opens the way you left it.
  - **Your Catches**: on a line by date, newest first, yellow for shiny. Tap one to fold or unfold it; at first only the last catch is open. Tap the unfolded part for its page: **Catch** (its story, odds and
    luck), **Battle** (its own stats, moves, IVs and EVs) and **Collector**. **Edit** opens the form, with **Delete** at the end.
  - **Evolutions**, with how each step works.
  - **Forms** at the top: every form of the Pokémon, with Mega, Primal, Gigantamax and other battle forms at the end. Tap one to switch the page to it. Normal and
    Shiny work for all of them, also for those that can never be shiny. Catches, hunts, odds and moves of a battle form are those of its Pokémon.
  - **Battle**: **Stats**, **Weaknesses** (all matchups), **Abilities** and **Moves**. Opened from a save file, it shows the values of that
    game, otherwise today's. Tap an ability to see who else has it. Moves opens the list per game: by level, TM, egg, tutor and so on;
    the controller button switches the game. Open an egg move there to see its **Possible Parents** in that game: who can pass it on, and how each
    learns it. "Egg Move" means that parent has to be bred with the move first.
  - **Catch Chance**: the best ball big at the top (apart from those that always work, such as the Master Ball), then every ball of a game with its chance, best
    first, as a list with how many you need on average or as tiles. Green is 50 % and more, yellow 20 % and more. Set game and level at the top, HP and status below.
    A warning lists moves that can cost you the catch, with the levels at which a wild one knows them: those that end the battle (Teleport, Roar), make it faint
    (Self-Destruct, Memento) or hurt it (Take Down). Orange means it can know the move at the level you set. It goes by the last four moves learned by leveling up; Pokémon
    with special moves aren't covered. Tap a move to open it. **More** has what single balls
    and games look at: turn, caught before, night or cave, water, your level, whether the Love Ball works, species caught (critical captures), Catching Charm, badges,
    Capture Power and off guard. Opened from a save file, it starts with that game and its number of species. HP is worked out with average IVs. Let's Go, the Legends
    games, Colosseum and XD are left out: how they work isn't known well enough.
  - **Events**: the events that gave it away.
  - **Dex Entry**: the text of the newest game, or of the save file's game. Tap it for the entries of every game; each text is on a card in its game's color, newest first, and games with the same text share a card. The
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
- **Places**: pick a region, then a location. Versions such as Scarlet and Violet share their locations; a game's name marks what only it has
  or where its rate differs. A region with older and newer games has buttons for them. Buttons switch between the methods (walking,
  fishing, surfing…), and the button at the top between list and tiles. Each Pokémon shows its rate, levels and what it needs. Choose time of day,
  season, swarm and the like where they matter; **Other Conditions** lists the Pokémon that need something else, with their rate then. **Up to** is a
  better rate and how to get it. **Start Area Hunt** (top right) opens New Hunt as an Area Hunt with every Pokémon there now and its rate filled in. A green check means caught, yellow sparkles mean you have it shiny. Opened from a save file,
  only its own catches count, and a blue book means registered. A lock (**Shiny Locked**) marks Pokémon that can't be shiny when met this way; they are listed like all others.

- **Moves**: every move, by name, type and kind (physical, special, status). A move's page shows its type, power, accuracy, PP and
  effect in the chosen game, which types it hits hard (2×), does little to (½×) or can't hit (0×), where its TM is and what it costs, and who learns it.
- **Items**: ten kinds as tiles, such as Balls, Berries and Mega Stones. Each opens its items with pictures, as a list or as tiles
  (the button beside the search). The search on the first page goes through all kinds. The filter shows one game only. An item's page says what it
  does and which Pokémon evolve with it. Choose a game to see its price, where to buy it (cart) or find it (pin), and which wild Pokémon can hold it.
- **Tools** (tools button at the top of the Dex): every tool in one list, in the groups Pokémon, Catching and Games. The button at the top right switches to tiles. The card above opens an event that is running now. Version Exclusives shows how many you're missing.
- **Effectiveness** (tools button): the whole type chart, attacks down the side and targets along the top, for any generation. Red 2 hits hard, green ½ doesn't,
  white 0 does nothing. Tap a type for its row or column, or a field for one pair.
- **Natures** (tools button): all 25 in one chart, the raised stat down the side and the lowered one along the top; gray ones change nothing. Tap a stat for its
  row or column, or a nature for what it raises (red) and lowers (blue).
- **Abilities** (tools button): every ability with what it does and some Pokémon that have it. **A to Z** or **By Kind** (ten kinds as tiles, such as
  Weather and Terrain or Protection); the button beside the search switches between list and tiles. Open one for all Pokémon that can have it: **Regular**, **Hidden** or all.
- **IV Calculator** (Stat Check before 0.8.11; tools button, on a Pokémon's page and in Battle Details): choose Pokémon, game, level and nature at the top. Each stat has a bar from the worst to
  the best IV. Type in the stats you see: the bar shows where yours lies, and the IVs that fit appear; green can be perfect. **Next** above the keyboard goes to the next stat. The hexagon shows all six IVs, faint where several
  still fit. Enter EVs if it was trained. Not for Let's Go and the Legends games.
  Three things narrow the IVs down further:
  - **Add Another Level** keeps the stats you typed and starts the next level. The X removes a level.
  - **Characteristic** (Generation 4 and later): the line in the summary, such as "Likes to run". It names the highest IV.
  - **Rating in the Game** (Generation 7 and later): what the game's IV check says per stat. Leave out stats that were hyper trained.
  - **Hidden Power** shows its type once the IVs leave only one (Generations 2 to 7).
- **EV Training** (tools button): choose a stat and a game (Generation 3 and later, not Let's Go or the Legends games). **Best Places** lists each place once, with its best way to
  battle, the points per battle on average and how many battles it takes from the EVs you have to those you want; a horde counts as five Pokémon. Items such as the
  Macho Brace and Pokérus are not counted. The button beside the EVs switches between list and tiles. Below are all wild Pokémon that give points. In Scarlet and Violet, places without rates
  (Kitakami, the Terarium, Area Zero) are missing from Best Places.
- **Version Exclusives** (tools button): what only one of two versions has, side by side. It opens with the game you used last; the button at the top has all pairs. The big numbers say how
  many you don't have in any game, shiny or not. Counterparts such as Zangoose and Seviper stand side by side. **Missing** hides them once you have both completely, **All** shows everything; complete lines are dimmed. A check marks what you own; tap a Pokémon for its page. Tap a version
  at the top to see only that one, and again for both. For Gold · Silver, Ruby · Sapphire and Diamond · Pearl, **Also in** names the third version if it has it. Left out: Pokémon that the Friend
  Safari, an in-game trade or Dynamax Adventures give both versions, and Pokémon only from events or special raids, such as Walking Wake.
- **Maps** (tools button): choose a game, then its region (Kanto or the Sevii Islands) and a town, route or place, or search all of the game. Drag to move, pinch or tap twice to zoom; the buttons at the top show the whole map and switch between flat and 3D. In 3D, turn the map with two fingers or with the round button for a quarter turn. Where a place has several heights, **Levels** hides the higher ones. Tap a door or
  way out to see where it leads, then **Go** (or tap it again). Tap a person, trainer or item for its name. Below the map are the ways to find Pokémon there, with rates and what you've caught: tap a Pokémon to light up its
  spots, tap grass or water for what appears in it. The maps are downloaded the first time you open Maps and then work offline; newer ones come with the game data.
  Pokémon Centers have a red roof, Poké Marts a blue one and Gyms a golden one. Stairs and slopes are where you can walk up; steep edges can't be crossed, and an arrow on a ledge shows where you jump down.
- **Safari Zone** (tools button): choose the game. The list shows what you're missing there (or **All**), with the chance to catch each Pokémon with 30 balls and the best first throw; the button at the top right sorts. **Balls Left** counts down as you
  throw, − and + correct it, and **New Visit** starts again with all balls. Tap a Pokémon to play the encounter: tap what you throw, then what the Pokémon does, and the best next throw is marked **BEST**. The number on each throw is the chance to catch it in the end if you
  go on in the best way. **Caught** opens the catch form with the Safari Ball, **Fled** ends the encounter, and the arrow at the top takes back a turn. **Compared** shows how much each first throw is worth. A Pokémon decides to flee before your throw counts, so bait, mud,
  rocks and Pokéblocks only help from the next turn on. In HeartGold and SoulSilver, **Blocks** shows what a Pokémon needs: enter how many blocks you placed and how many days ago. Brilliant Diamond and Shining Pearl are missing, because nobody has published how theirs works.
- **Catch Chance** and **Egg Helper** (tools button): choose a Pokémon first. **Sandwich** opens with every type to choose from.
- **Donuts** (tools button): see [Donuts](#donuts).
- **Running Now**, at the top of **Events** (tools button): events and gift codes with their last day. Open one for how to get it and the code, with a copy button. **Add Catch**
  starts the catch, **Got It** ticks it off. The list comes with the game data and is updated by hand, so it can miss some.
- On **Hunts**, a tile shows the running event that ends next, for games with a save file, hunt or catch. The X dismisses it (hold for **Dismiss All**).
- **Events** (tools button): Pokémon given away from Generation 2 to 9, by game, newest first. A game's page has buttons for all, the shiny ones and those you got. Search by Pokémon, event, trainer, ID No., game or language. A page shows what the
  card gives, and **Add Catch** starts a catch with everything filled in. A green check means you have one from it. Generations 2 and 3 have only the names.

**Newer games**: Brilliant Diamond/Shining Pearl have full rates, except the Grand Underground.
Scarlet/Violet have rates per habitat (prairie, forest, rivers…) and time of day: choose the habitat above the list. It starts with
the one most Pokémon are in. A rate is the average over the habitat's spawn points in that area. **Some Spots** lists Pokémon that only
appear at a named spot; those, Kitakami, the Terarium, Area Zero and small places inside other areas have no rates. Legends: Arceus and Legends: Z-A list what
appears where with levels, but no spawn rates in the wild (add your own in the Area Hunt). In Scarlet/Violet, **Near
the Border** lists Pokémon that only wander in from a neighbouring area. **Mass Outbreaks** (Paldea, Kitakami,
Terarium) list which Pokémon can have an outbreak in which biome, without levels. **Weather** is what a
place can have; it doesn't decide which Pokémon appear.

**Not in this game**: starting a hunt for a Pokémon the game doesn't have asks first (eggs excepted).

**Shiny-lock warning**: starting a hunt for a Pokémon that is shiny locked in that game (or can
never be shiny) asks first. **Start Anyway** if you're hunting a different encounter of it.

## Game profiles
A profile is one save file of one game. Tap **All Games** at the top of the
Collection (in a save file its name) and choose **New Profile**: pick the game and a name (several profiles per game are
fine). If you already logged catches from that game, it offers to add them.

- **Show As**: the game or its region, in New Profile, Edit Profile or the **⋯** menu. SoulSilver becomes **Johto**, with Celebi at the top, for when you collect
  the region's Dex and the game is only where you do it. A name of your own stays. Your catches and the goal don't change.
- **Change Pokémon** at the top of New Profile and Edit Profile chooses the Pokémon the save file shows. **Reset** goes back to the usual one.
- **Goal**: what the save file shows and counts. Choose it in New Profile, or later in Edit Profile or the **⋯** menu. The forms show how far you are with each.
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
  - **Places**: **Best Place** is where you find the most of what you need under the usual conditions, with the rates. A Safari Zone is never the best place, because it
    depends on how you set it up. Below it is every other location, most first (or in the game's order). Tap one for methods, levels
    and rates. Rates are for the usual conditions; otherwise the row says what it needs, such as At night.
  - The list button beside the search shows **all missing Pokémon** in the Dex's order instead, each with its best place and rate, or Evolve, Breed, Once or Trade.
  - **Evolve**: missing Pokémon you can get by evolving a normal one you still have in the save, and how in that game. **You Have
    More Than One** comes first, because you keep one. Catches marked Needs Evolution are on top, and leave Places.
  - **Other**: what you can't simply catch again. **Only Once** (gifts, legendaries, trades in the game) with the place, **Breed**, **Evolve**
    (from something you don't have yet), **Trade** with the version that has it, and **Not in This Game**.
- **TMs** opens the save file's checklist: tick what you have, tap a TM for its move. **All / Missing / Got** at the top, as a table or tiles, by number or by place.
  Ticks sync and are in backups. Legends: Arceus has no TMs.
- The top shows how many you have, with Owned, Registered (blue book), Shiny, forms with own slots, and **to Evolve**, which is a button that shows only those.
- **Filter** (beside the search) has the Collection's filters, such as Needs Evolution. All save files share one.
- The profile shows that game's regional Dex in its order, as a grid in parts of 50, or by section or region where the Dex has several. Tap a part to fold it. Tap a Pokémon to add a
  catch or a shiny, mark it as registered, or see its catches.
- **Owned**: in that save now. **Registered**: in the Dex but not owned (earlier evolution stages,
  or marked by hand). Progress counts both, Mythical Pokémon included.
- Catches in a profile are real catches: they show in the whole collection and in Stats. Catches
  added outside a profile never appear in it; use **Profile** in a catch's details or mass edit to
  assign one.
- In New Hunt, pick a **Save File**: the shiny you find goes into it.
- The Hunts screen shows a tile for one profile; choose which (or Hide) with the arrows in its corner.
- **Version exclusives**: a missing Pokémon your game can't get on its own shows a label
  in the other game's color
  with the version that can (e.g. **Shield** in a Sword profile); tap it for the details. Based on
  the encounter data.

## Nuzlocke and Soul Link
A run belongs to a save file. Start it there with **⋯ → New Run**; after that a tile above What's Missing opens it. One run per save file.

- **Rules**: First Encounter Only, Fainted Is Lost, Nicknames for All, No Duplicates and Shinies Always Count are on at first. **Level Cap** asks for the level; everyone above it
  shows theirs in red. Change the cap after every Gym with **Rules** or **⋯ → Edit Run**. The app doesn't know the caps or the order of the story. Your rules are a reminder: nothing is refused.
- **New Encounter**: tap the place at the top to choose it (or type your own), then **Caught**, **Missed** or **None** (nobody met). **Lives Here** shows the Pokémon of the place with their
  rates; the menu beside it switches between ways such as Walking and Surfing. **Have It** marks families you already caught, when No Duplicates is on. **Other** is for everyone else.
- A caught Pokémon becomes a normal catch in the save file. If you added it before, **Use My Catch** links that one instead.
- **Next Place** offers the route after your last one, if it's still free.
- **Team and Box**: up to six in the team. Hold a Pokémon to move it, or to mark it as lost. Tap it to edit it, open its **Catch Details** or delete it.
- **Lost**: to a trainer, in the wild or otherwise, with name, level, place and a note, all optional. It goes to the **Graveyard** and stays in your collection. **Bring Back** undoes it later.
- **Places** lists every first encounter.
- **Soul Link**: enter your partner's name and game. Every place has two halves, **You** and your partner; you type in both. If one half was missed or is lost, the pair is lost. The rule
  **No Shared Types** marks pairs whose types are already in the team. Connecting two devices comes later.
- **Delete Run** keeps its Pokémon in your collection. Runs are in backups and sync.

## Team Builder
Open it from the Dex's tools. **New Team** asks for a name, a save file (optional) and otherwise the game.

- **Team page**: one row per Pokémon with its moves; the ones you haven't caught are grey. The big number is how many types the team's moves hit hard. **Types** below shows what every
  type does to each Pokémon (**Defense**) and what its own moves do to every type (**Attack**). Green is good for you, red is bad, empty is normal.
- **A Pokémon**: tap a row, or **Add Pokémon**. Only moves it can learn in that game are offered. **Use My Catch** fills in level, nature, ability, item, moves, IVs, EVs, nickname and gender from
  one of your catches; what the catch doesn't know stays as it is.
- **From the Collection**: **New Team** is in the view menu beside the search, and in a save file's **⋯** menu. Tap up to six Pokémon, then **New Team**. Caught ones bring their level, moves and other
  details along, the others are planned. A tap on one at the bottom takes it out again. With several catches of a Pokémon, the one with moves or a level is used. In a save file the team is
  linked to it right away.
- **In a save file**: every save file has one current team, with a tile above What's Missing. **Still to Get** says what to evolve, or the earliest place to find the Pokémon or an earlier
  stage of it. **Still to Learn** lists the moves your catches don't know yet; tick one to put it on the catch. With several teams, choose the current one in the team's **⋯** menu.
- **Import**: paste a team from Pokémon Showdown. Anything the app doesn't know is named and left out. **Export** in the **⋯** menu copies or shares the team as Showdown text, also for a
  single Pokémon and for the team of a Nuzlocke (**⋯ → Export Team**).
- A planned Pokémon never counts as caught. Teams are in backups and sync; devices with an older version don't get them.

## Wishlist and Bingo
Open it from the Hunts **+** menu (**Wishlist & Bingo**) or the Wishlist tile on the Hunts screen.

- **List**: tap **+** to add a Pokémon, or use the **star** on a Pokémon page in the Dex. The **most wanted** one (highest priority, then oldest) is big at the top with
  its best odds; the others are below by priority (High, Medium, Low), as cards or tiles. Hold one and choose Edit Wish to set its priority, a game, a ball (only shinies from
  that game and in that ball count), lists and notes. Found Shiny fills in the ball of an open wish. **Start Hunt** and the **scope** button start a hunt with the wish's game, or the one
  with the best odds, and the best method. Once you catch that shiny (after adding the wish), it moves to **Caught**. Hold a wish to delete it.
- **Bingo**: **⋯ → New Card**: name, size (3×3, 4×4, 5×5), Free Centre, then **Random** (from your
  wishlist, all Pokémon, a generation or what a game can get; optionally only Pokémon without a
  shiny yet) or **Choose Myself** (an empty card). **Game** limits which shinies count; **Count
  Earlier Shinies** off means only shinies from today on. Squares light up in their Pokémon's colors as you catch; finished rows,
  columns and diagonals get a yellow frame. Tap a square for the Pokémon's page; hold it to start a hunt, add it to the wishlist, change
  it or make it free. **Card Settings** changes name, game and start date; several cards can be
  switched in the ⋯ menu.

## Sandwich helper
For Scarlet/Violet: the **Sandwich** button on a wild hunt, or on a Pokémon's page.

- The **type** starts with your target's; tap another one, or use the button at the top while a sandwich is running. The recipes give Sparkling, Encounter and Title Power Lv. 3 for that type;
  the easiest comes first. Make them in creative mode; the pieces listed must stay on the bread. Every recipe
  needs two Herba Mystica.
- **Where to Get Herba Mystica** lists the five and six star Tera Raids that can drop it. Choose stars, kind and area; bosses that can give all five kinds come first.
  The chance counts for each kind a raid has.
- **Odds** compares hunting without and with the sandwich. In a hunt you can set its Sparkling Power right there.
- **Start 30 Minutes**: a ring shows the time left, also shown as a number on the hunt screen. Started from a hunt with a Pokémon of that type, it sets the hunt's
  Sparkling Power to Lv. 3 and puts it back when the time is over or you stop it. It turns orange when the sandwich is over. The app
  must be open for the haptic; there is no notification.
- Sparkling Power works for wild Pokémon only, not for eggs or raids.

## Donuts
For Legends: Z-A with the Mega Dimension DLC, in the Dex's tools.

- Tap what the donut is for and how many **berries** your butter allows (3 to 8). **Best Recipe** is the mix with the best chance for that power, preferring higher levels,
  with its stars, levels, calories and the chance of each level. Three berries can't give Sparkling Power.
- For Shinies, **Odds** shows what each level does in Hyperspace. The type of Sparkling Power is random.
- **Your Own Mix**, or a tap on a recipe: the donut with its berries. Tap a berry on it to take it out. **Berries** is the table of all berries with their flavors; tap one to
  add it, or a flavor to sort by it. **Powers** lists everything the donut can give. Your last mix is kept.

## Odds calculator
Dex tab, tools button at the top left. Choose the game and method at the top, then bonuses and (for chains) the chain length: it shows the odds, the curve with your own
encounter count on it, when you reach 50 / 90 / 99 %, the expected encounters and the chance within 500 and 1,000. For a chain, they count on it growing with every encounter
from the length you set.
**Methods** compares all methods of the game with your bonuses, the fastest first. Tap one to use it.

## Stats
Your shinies as a huge number, with the latest one beside it (tap it to open the catch). The tiles below already show what is behind them: **Done Today**,
**Achievements** (your best medals), **Hunting Calendar** (the last 20 weeks), your first pinned goal or **Goals**, and **Year in Shinies**. More pinned goals follow as cards.

Tap a row in **By Game**, **Where They Are Now** or **By Method** to open the shiny Collection with that filter. The name at the top closes it and
brings back your own filter, view and save file.
Totals, phases, unique Pokémon, total encounters and time (all hunts plus shinies added by hand),
average encounters per shiny (chance finds and 0-encounter hunts left out), average hunt time
(time since the previous shiny of the hunt; chance finds and No Duration left out), luckiest and longest finds (tap one to
open that catch). Luckiest goes by the odds, not by the count: "1 in 2,048" is how rare such a find is. In Legends: Arceus outbreaks one reset shows several Pokémon, so it
says "≥" or "≤", and shinies per game and per method.

**Edit the page** with the pencil at the top right:
- **Move**: hold a tile and drag it. The page scrolls along at the top and bottom.
- **Resize**: drag the corner of a tile, or tap it for the next size: Small, Medium, Wide, Large. Tiles that are only a number have no Large.
- **Remove** with the minus, and bring back anything under **Add**, also **By Ball**, **By Type**, **Unluckiest** and **Luck Ranking** (tap it for all your shinies, luckiest first). Removing a pinned goal's own tile unpins the goal.
- **Change** at the top: the big number (Shinies, Unique Shinies, Encounters, Time Hunted, Normal, Luck) and the Pokémon beside it (Latest Shiny, Luckiest, Longest).
- **Reset** brings the usual page back. The page is saved on this device only. Tiles with nothing to show yet only appear while editing.

- **Luck**: for each hunted shiny, the share of hunters at the same odds who would still be
  hunting after that many encounters ("Luckier than 72 %"). Stats shows your average; a catch's
  details show its own. Chance finds have none.
- **Hunting Calendar**: a month with every day shaded by its encounters (four steps, from your quietest to your
  busiest days of the year), its shinies and a yellow frame. Tap a day to see below what you did. **Year** at the top right shows all twelve months
  and your **Best Days**; tap a month or a day to open it. The calendar remembers which of the two you used last.
- **Year in Shinies**: a year's luckiest find, longest hunt, top game, best month, favorite method, phases, encounters, time and luck, its shinies by month,
  and every shiny. Tap one to open the catch. The share button makes a poster of the year with up to 96 shinies.
- **Odds curve** (chart button on the counter screen): your chance of having found it by each
  encounter count, where you are now, the chance within the next 500 and 1,000, and how many encounters are
  left until 50, 75, 90 and 99 %. For a chain, it counts on the chain growing with every encounter.

- **Goals**: starters, Eevee's family, one of every type, Unown letters, Vivillon patterns, the living Dex and each generation, for the shiny and the normal
  collection. Tap one for what's missing and what's done. The pin puts it on the Stats screen (per device). A catch counts as what it is now.
  The button beside **Shiny** and **Normal** switches between cards and rings. With the cards, the first pinned goal is big at the top.

## Achievements
**Stats → Achievements**: the medal you are closest to at the top, the next four under **Next Up**, then all of them with your progress to the next tier and a dot per
tier. They are worked out from your collection, hunts, profiles, wishes and bingo cards. Reaching a
tier shows the medal with confetti and haptics (tap to go on), after saving a catch or leaving a hunt.
Each device celebrates on its own.

## Settings
Open Settings with the **gear** at the top left of the Hunts screen. Tiles show what's behind them, the switches are below.

- **Customize** (iPhone, Android, Windows): tiles, one per topic. **Back to Default** on each page starts that page over. All of it is saved per device.
  On Windows, Customize has the order, icons and colors of the sidebar, App Icon Shortcuts (right-click PokeTracker in the taskbar), Start Page, Page Colors, Hunts Page, Hunt Screen, Counting without vibration, and Pokémon Page.
- **Customize → Tab Bar**: the bar at the bottom of the page shows every change right away.
  - **Ready-Made**: six finished bars to start from. **Classic** has the icons from before.
  - **Your Tabs**: drag a tab to move it, tap it to choose its icon and color below. **Show Names** and **Show a Teams Tab** are under it.
  - **Icon Style**: One Color, Full Color, Full Color When Open (white until you open the tab) or Simple.
  - **Colors**: One per Tab, Same for All, or Like the Pages (the color of the page you're on). **Color Only the Open Tab** leaves the others white.
  - **Above the Tabs**: the count, timer or chance of your hunt with **+1**, or your route plan. With several active hunts it's the one you counted last;
    hold it to switch. It disappears while no hunt is active, and on a hunt's own page. Needs iOS 26.1.
  - **Extra Button**: Search, Count +1, New Hunt, another shortcut under **Other**, or none. Five fit in the bar, so the Teams tab and the extra button switch each other off. When you change it to Search, the app asks whether pulling down should still open Global Search.
  - **Active Hunts on the Hunts Tab**: a red dot or their number.
  - **When You Scroll**: the bar keeps its size, or shrinks on the way down or up. Needs iOS 26.
  - **Copy Mine** and **Paste a Friend's** share a bar as a short code. **Back to Default** starts over.
- **Customize → the other tiles**
  - **Tab Shortcuts**: per tab, up to five shortcuts for holding it. Drag to order them, add from the list, including save files, route plans and Dex tools. **Tap Again** is
    what a tap on the open tab does on its first page. Holding can be switched off.
  - **App Icon Shortcuts**: up to four, for holding the app's icon on the Home Screen.
  - **Start Page**: the tab the app opens on, or **Current Hunt**.
  - **Page Colors** (only with the Color look): a color for each main page. **Like the Pages** in Tab Bar follows them.
  - **Hunts Page**: drag the parts into your order, tap the eye to hide one. Active hunts always show. The big current hunt and each small tile have a switch.
  - **Hunt Screen**: the boxes under the number, up to seven, in your order.
  - **Counting**: vibration (off, light, strong), a click sound, the steps new hunts count in, and the steps of your active hunts.
  - **Hunt Swipes**: what swiping a hunt on the Hunts page to the left or right does. At first left is Undo Last Count and right is Start or Pause Timer.
  - **Pokémon Page**: the order of its parts, and which to show.
- **Look**
  - **Color** or **No Color**, for the whole app and per device. Color: the Pokémon's and types' colours, dark below them. No Color: the
    same layouts in the plain look of iOS, light or dark like the device.
  - **Sprites**: Pokémon HOME (3D renders), Pixel (classic in-game sprites), B/W (Black/White), or Moving (Black/White). Newer Pokémon have Black/White
    sprites made by fans. Pokémon you don't have yet stay still, and so does everything while **Reduce Motion** is on in iOS.
  - **App Icon**: pick one of 21 shiny Pokémon icons. iOS confirms the change with a message.
  - **Names**: the language of everything from the games, on this device: Pokémon, moves, abilities, items, balls, natures, types, egg groups, games, regions and places. The app's own words
    stay English. What has no translated name keeps the English one, such as a few forms, many places (above all in the newest games), ribbons and marks. What a move, ability or item does downloads when you
    open its page. Plan requests always use English names.
  - **Game Logos**: logos for the 11 games that have a freely licensed one (Gold, Silver,
    Ruby, Sapphire, Emerald, FireRed, LeafGreen, Colosseum, Platinum, Shining Pearl, Legends: Arceus). Off: every game shows
    its box-art Pokémon.
- **Hunting**
  - **Milestones**: the notices on the counter screen (default on).
  - **No Hunt Games in Stats**: tap the games whose finds without a hunt count in Stats → By Method. Other stats aren't affected. New games count by default.
- **Sync**: see [Local sync](#local-sync).
- **Backup**
  - **Export Backup** saves a JSON file (e.g. to iCloud Drive). Do this before reinstalling. What goes into it is listed below.
  - **Import Backup** adds everything from a backup that isn't already in the app; nothing is
    overwritten. Backups from ShinyTracker 0.0.1 work too (everything comes in as shiny).
- **Downloads**
  - **Sprites** download as you scroll and stay on the phone. Every style has its own row: the arrow downloads all of it (about 3,200 images: roughly
    50 MB for HOME, 12 MB for Pixel, 3 MB for Black/White, 160 MB for the moving ones) so the app works offline, the trash deletes it. Styles
    you tap while another one downloads wait their turn. **Download All** gets every style. Keep the app open while it runs; if it stops, tap again to continue.
  - **Game Data**: how many games' encounters, moves and item places are downloaded (about 13 MB for everything),
    **Download All**, and **Delete Game Data** (Dex entries too). What a page needs also loads by itself. **Data From** is the day of the data you're using. The app looks
    for corrected data once a day (if **Check for Updates** is on); **Check Now** does it right away. Some changes start with the next launch.
- **Trash**: see [Trash](#trash).
- **Remind Me Before Events End**: a notification at 18:00, two days before a running event ends. Only for the ones Hunts would show. Off at first.
- **Check for Updates**: when on, opening the app checks GitHub for a newer release. If there
  is one for iPhone, a pop-up offers **Open Release** (the release page, to download the new IPA) or
  **Later** (asks again next launch). Off: no checks for updates or new data.
- **Test Mode**: see [Test Mode](#test-mode).
- **Menu Bar Counter** (Mac only): the count of the current hunt in the menu bar.
- **What's New**: the first time you open a new version, a page shows what changed since your last one. In Settings you can open it again, and **Older Versions** shows all of them. A plus is something new, a tool something fixed.
- **Newest Release on GitHub**: opens the page of the newest release.

## Trash
Deleting a hunt, catch, route plan, profile, wish or bingo card shows an **Undo** bar for a few seconds and
puts it into **Settings → Trash** for 30 days; each tile shows the days left. Tap one or several, or **Select All**, then **Restore** puts them back as they were, and they return on linked devices
too. The red button deletes them for good, after a question. Holding a tile offers both as well. A restored profile gets its catches and hunts back, unless they joined another profile. Items that another
device deleted land in this device's trash as well. The trash isn't in backups.

## Share card
The share button on a catch, or on Found a Shiny before saving, or **Share** when you hold a caught Pokémon in the Collection or a save file, makes a picture of it on its colors: the encounters as a huge number, sprite, name, ball, game,
method, date, odds and time (what's known). Without encounters the Pokémon is big instead. **Hunt Stats** turns encounters, odds and time on or off. **Share** sends or saves it.

## Local sync

Update all linked devices to **0.4.1**. Existing links stay in place. A device running 0.4.0
cannot sync with 0.4.1 and will need the update. Skip linking if you are already linked.

1. Open **Hunts → gear → Sync** on both devices on the same local network. Turn on **Find Devices**
   and allow local network access. The app advertises its device name while this switch is on.
2. On the device already in your group, tap the new device, a yellow **+** on the map. If it is missing, use
   **Connect by IP Address** and enter its local IP. Manual connections use TCP port 47652.
3. Compare the six digits on both screens. Tap **Link** on the new device only if they match.
   Tap **Cancel** for any unexpected request. A device in another group must unlink first.
4. Switch **Find Devices** off. Linked devices still connect while the app is open. A connected
   device is green with a line to this one, an offline one is grey. Changes usually arrive within a second.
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

Tap a linked device on the map and choose **Remove Device** to remove it. Other devices learn of the removal
when they next sync. **Unlink This Device** leaves the group and keeps the local collection.
If a device was offline when it unlinked, remove its old entry on a remaining device before
linking it again. Keep separate backups since deletions travel between linked devices.

## Route plans

**Make one yourself: + → New Plan.** Choose the game and tap the places in the order you want to visit them; each gets its number, and a second tap takes it out. A place shows how many Pokémon you're still missing there, without
those an earlier stop already has. **Fill for Me** chooses the places: **Fewest Places** for a short route, **Best Rates** to meet every Pokémon where it's most common. It only plans what you can meet, get as a gift or trade for at a place. Safari Zones are
used for what no other place has. Add evolving and breeding yourself. **Make Plan** opens it.

**Edit any plan** with the pencil at the top, also one from an AI:
- Drag the handle to move a step or a stop, also into another step. Hold and drag a Pokémon to move it, also to another stop. In a long plan the stops are folded: tap the arrow to open one.
- The minus removes something. **+** adds Pokémon: those you're missing at that place come first, **All Pokémon** has the rest.
- Tap a Pokémon to choose how you get it (Catch, Breed, Evolve, Trade, …), its game, whether it's a **Helper**, and a note.
- **Task**, **Note**, **Add Stop** (a place, or a stop of your own), **Add Step** and **Also Allowed** games.
- The check saves, the X drops your changes. What you've ticked stays ticked.

**Or let an AI research the route:**

Plans live in the **Plans** section of the Hunts screen, as cards in the game's color with the next stop, your progress and the next Pokémon to get.

1. **+ → Plan Request:** pick the game, the generations, and **Also Allowed** games (it starts with
   the game's counterparts, e.g. Omega Ruby for Alpha Sapphire). The route uses only those games;
   anything they can't provide is listed under "Not available". Each generation shows how many you're missing. The request lists what you're missing and
   what you own, plus instructions for the agent. Share it to Claude (or copy it into a chat).
2. Claude researches the route itself (locations, methods, items, trades) and answers with a plan JSON.
3. **+ → Paste Plan** (tap Paste, or paste into the box) or **Import Plan File**. Opening a plan `.json`
   from Files also imports it.

A plan opens with its **Next Stop** at the top, ready to tick, and the **steps** with their progress below. A step opens as a line with all its
stops. The button at the top switches to the **Route Line**, the whole plan as one line. Tap a stop to open or close it.

In a plan:
- Every Pokémon has a box. Ticking it adds the Pokémon to your **Normal** collection in the plan's game
  (or the game the plan names for that Pokémon). Unticking offers to remove the newest record.
- **Save File** at the end is the save file those catches go into, one per game of the plan. Choosing one offers to add the
  plan's catches that aren't in a save file yet.
- Pokémon you still need show their places at the stop: method, level, conditions and rate. **Best** is a higher rate and what
  it needs. If the Pokémon isn't found at the stop, you see its best place in the game.
- The orange arrows add an earlier stage you caught, marked **Needs Evolution**. The Pokémon is ticked once it has evolved: tap its
  box and choose **Mark as Evolved**, or use **Evolve** on its page. Catches you marked outside the plan show up too.
- Pokémon you already have, or catch another way, are ticked automatically.
- Tap a Pokémon to see its box, with a yellow outline around the place it goes to: in the save file chosen under Save File, otherwise in the
  Collection. Only the checkbox ticks it.
- A ticked Pokémon or task counts right away. Tap it again to take it back; after 10 seconds it asks first. A stop with nothing left turns green on
  the line, and the next one opens. Earlier green stops share one **Completed** row: tap it to see them. To untick something later, open its stop.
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

Hold a hunt and choose **Put on Hold**, or tap the pause button on its counter. The timer stops and the
hunt moves to the greyed-out **On Hold** section at the bottom. Resume the same way.

## Counting from the list

The current hunt and every card have a button for +1 (the hunt's step), which also starts the timer. An area hunt has a button for up to four Pokémon: targets still to find first, then those you
met most. The others are in the hunt itself and in the hold menu.

Hold an active hunt for **+1**, **Undo** (takes back the last count), **Start Timer** or **Pause Timer**, and **Put on Hold**. In an area hunt, +1 asks which Pokémon you met.
Counting starts the timer, as in the hunt.
