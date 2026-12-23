# Data and privacy

PokeTracker has no account, no ads and no tracking. Your data is stored on your device.

## When the app goes online

| What | Where | Can I avoid it? |
|---|---|---|
| Sprites | GitHub | Download them all once, then the app works offline |
| Encounters, moves and item places | GitHub | Download it all once |
| Dex entries | PokeAPI | Open a Pokémon once, then its entries work offline |
| Game logos | Wikimedia Commons | **Settings → Names and Pictures → Game Logos** |
| Check for a new version and new game data | GitHub | **Settings → About → Check for Updates** |
| Sync | Your linked devices, over the local network | Don't link any |

None of these requests contain your collection or hunts, except sync, which is encrypted and only goes to devices you linked.

A [route plan](../dex/route-plans.md) request contains the Pokémon you have and miss. The app doesn't send it anywhere: you share it yourself.

## Where the data is

- **iPhone**: inside the app. Deleting the app deletes the data.
- **Mac**: in `~/Library/Application Support/PokeTracker`. The sync key is in your keychain.
- **Windows**: in `%APPDATA%\app.louid\poketracker`.
- **Android**: inside the app. Uninstalling it deletes the data.

[Export a backup](../more/backup.md) before you delete the app or switch devices.
