# Display kiosk

A display is a screen next to the speakers that shows the room on `/display` and plays its stream. What it shows and how it behaves is described in [client.md §7](../client.md#7-display-kiosk-speaker-and-join-qr). This guide covers setting one up.

## Where the screen points

- **On the server computer:** `http://localhost:8080/display`.
- **On any other machine:** the https address from [https.md](https.md), e.g. `https://<machine>.<tailnet>.ts.net/display`. Over plain http from another machine, the browser drops the display's sign-in cookie, and the pairing screen says so.

The join QR on the display, and the pairing QR below, use `KOOKBOX_JOIN_URL`. Set it first, or phones can't open them. The screens warn when a code only works on this computer.

## Pair the screen

Pairing makes the browser a display for one room. It's a separate member of that room, named *Display · \<room\>*, that can only watch. You need the server's owner or a moderator, signed in on a phone, with permission to invite.

1. On the screen, open the `/display` address. A browser that isn't signed in shows *Make this screen a display*, a QR code and an eight-character code (`ABCD-EFGH`). The code renews itself every few minutes, so leave the page open.
   - From a browser that is already signed in, the TV button in the room's header opens the same page. Pairing replaces that person's sign-in on this browser, and the screen asks first.
   - **Shortcut:** if you are signed in on the screen itself and may pair displays, the TV button reads *Turn this browser into a display*. Confirm, and the screen becomes the room's display at once. No code and no phone are needed. This signs you out on that browser. If it was your only device and you have no passkey, a second prompt warns that you'll lose access to your account and offers to add another device first.
2. On the phone, scan the QR. Or open `<join URL>/pair` and type the code.
3. On *Add a display*, tap **Make it a display**. If you can invite to more than one room, choose the room first. Within a couple of seconds the screen switches to the room.

The display stays paired across restarts of the server and the browser for 180 days of inactivity. It stops working if the person who approved it (or turned their own browser into it) can no longer invite people to that room. Pair it again in that case.

## Remove a display

There is no button for this yet. The server owner can revoke it from the developer console of a signed-in browser on the server's address. First list the room's paired displays:

```js
const { members } = await (await fetch('/api/rooms/main/members')).json();
console.table(members.filter((m) => m.display).flatMap((m) =>
  (m.devices ?? []).map((d) => ({ user: m.userId, device: d.id, paired: d.createdAt, lastSeen: d.lastSeenAt }))));
```

Then revoke the one you mean, using its `user` and `device` values from the table:

```js
await fetch('/api/users/<user>/devices/<device>', { method: 'DELETE' });   // 204 when done
```

The screen drops back to the pairing page. Clearing the screen browser's site data signs it out on that machine only; its device session stays valid until revoked.

## Kiosk on a Mac

Chrome's autoplay policy usually stops the display's speaker until someone taps the screen. A kiosk avoids that with `--autoplay-policy=no-user-gesture-required`, in a Chrome profile used only for the kiosk.

To try it once:

```sh
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --user-data-dir="$HOME/Library/Application Support/kookbox-kiosk" --no-first-run \
  --kiosk --autoplay-policy=no-user-gesture-required http://localhost:8080/display
```

The separate `--user-data-dir` runs a second Chrome alongside your normal one, and keeps the display's sign-in when Chrome restarts. Pair it once as above. ⌘Q leaves kiosk mode.

To start it at login, copy [`deploy/launchd/com.kookbox.kiosk.plist`](../../deploy/launchd/com.kookbox.kiosk.plist) ([on GitHub](https://github.com/jpmarr/kookbox/blob/master/deploy/launchd/com.kookbox.kiosk.plist)) to `~/Library/LaunchAgents/` and replace `YOU`. On a Mac that isn't the server, also replace both `http://localhost:8080` addresses (the health check and the display) with the server's https address. Then load it:

```sh
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.kookbox.kiosk.plist
```

- The agent waits for kookbox's `/healthz` before opening Chrome, and reopens Chrome if it crashes.
- ⌘Q quits Chrome until the next login, or until `launchctl kickstart gui/$(id -u)/com.kookbox.kiosk`.
- To stop it for good, run `launchctl bootout gui/$(id -u)/com.kookbox.kiosk`, then remove the plist from `~/Library/LaunchAgents/`. Otherwise it starts again at the next login.
- For an unattended screen, turn display sleep off as well: System Settings → Lock Screen → *Turn display off when inactive: Never*, or `sudo pmset -a displaysleep 0`. Also see [mac-host.md](mac-host.md#keep-the-mac-available) for login and sleep.

## Troubleshooting

- **"Tap to start" on the screen:** Chrome refused autoplay, so the flag is missing. Check that no other Chrome window had already opened that profile without it.
- **Playing in your normal Chrome without the flag:** Chrome can allow autoplay on a profile that has played media on the site before, so test the kiosk with a fresh `--user-data-dir`.
- **Silent, with the speaker shown as stopped:** someone pressed *Stop speaker*, and the browser remembers it. Tap the screen and choose *Start speaker*.
- **Pairing screen says the browser didn't keep the sign-in:** the screen is on plain http from another machine. Use the https address.

A Raspberry Pi recipe will follow once there is hardware to test on. Meanwhile, the Pi command in client.md §7 is a starting point.
