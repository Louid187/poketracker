# Sync your devices

Linked devices keep hunts, catches and plans the same. It works over your local network, without an account or a server, while the app is open on both.

## Link a device

1. On both devices, open **Settings → Sync** and turn on **Find Devices**. Allow access to the local network when asked.
2. On the device that has your data, tap the new one, a yellow **+** on the map.
3. Compare the six digits. If they match on both screens, tap **Link** on the new device.
4. Turn **Find Devices** off again. Linked devices find each other without it.

You only do this once per device. A new device is linked to all the others in the group too. If a device belongs to another group, unlink it there first.

??? question "The device doesn't show up"

    Check that both are on the same network, and that the app may use the local network (on iPhone: **Settings → Privacy & Security → Local Network**, on the Mac: **System Settings → Privacy & Security → Local Network**).
    Guest networks often keep devices apart. You can also use **Connect by IP Address**. The app uses TCP port 47652.

## What syncs

| Syncs | Stays on each device |
|---|---|
| Hunts, counts and running timers | Sprites and game data |
| Catches and tags | Color or No Color, app icon and layout |
| Save files, wishes and bingo cards | Active filters |
| Route plans and teams | Done Today |
| Saved filters | Update settings |

Changes arrive within about a second. If a device was offline, open the app on both to catch up.

## Conflicts

Count a hunt on one device at a time. If the same thing was changed on two devices while they were apart, the app joins the changes when it can. When it can't,
the gear (on the Mac: Settings in the sidebar) shows a badge. Open **Sync → Conflicts** and choose:

- **Keep This Device** or **Keep Other**
- **Keep Both**, which saves the other version as a second hunt or catch

Nothing changes until you choose.

## Remove a device

Tap it on the map and choose **Remove Device**. **Unlink This Device** leaves the group and keeps everything on the device.

!!! warning "Sync is not a backup"

    If you delete something on one device, it's deleted on all of them. [Export a backup](backup.md) now and then.
