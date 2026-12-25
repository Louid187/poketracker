# Updating

When a new version is out for your device, the app tells you at launch. **Open Release** takes you to the download, **Later** asks
again next time. You can switch the check off under **Settings → Check for Updates**.

=== "iPhone"

    Install the new IPA over the old app, with the same sideloading tool and the same signing account. Your data stays.

=== "Mac"

    Quit PokeTracker, unzip the new version and move it to Applications. Choose **Replace**, so only one version is on your Mac. Allow it once under
    **System Settings → Privacy & Security → Open Anyway**. Your data stays.

    If you use sync, macOS asks once for your login password, because the new version wants to read the sync key the old one saved. Choose
    **Always Allow**.

=== "Windows"

    Unzip the new version and run it. Your data isn't in the app folder but in `%APPDATA%\app.louid\poketracker`, so you can
    delete the old folder.

=== "Android"

    Open the new APK. It installs over the old app and keeps your data.

After an update, **What's New** shows the changes of every version since your last one. **Settings → What's New** opens it again.

!!! warning "Don't delete the app first"

    Deleting it deletes your data too. If you have to, [export a backup](../more/backup.md) before.

## Game data

Corrections to encounters, moves, items and other Pokémon data don't need a new version. The app looks for them once a day and downloads only
what changed. **Settings → Downloads** shows how old your data is.

If you [sync](../more/sync.md) several devices, update all of them.
