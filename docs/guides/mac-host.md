# Running kookbox on a Mac

This runs the kookbox binary as a LaunchAgent: it starts when you log in and restarts if it stops. It's an agent, not a daemon, because the sound-card sink and the Spotify desktop app (as a Connect device) need your login session. To use Docker Desktop instead, follow the README's [Docker](../../README.md#docker) section.

## Install

1. Install ffmpeg (ffprobe comes with it):
   ```sh
   brew install ffmpeg
   ```
2. Get the binary.
   - **From a release:** download `kookbox_<version>_darwin_arm64.tar.gz` (Apple silicon) or `…_darwin_amd64.tar.gz` (Intel), plus `SHA256SUMS`, then:
     ```sh
     f=kookbox_<version>_darwin_arm64.tar.gz
     grep " $f\$" SHA256SUMS | shasum -a 256 -c - &&
       tar -xzf "$f" &&
       xattr -d com.apple.quarantine kookbox &&     # skips Gatekeeper, so only after the sum matches
       sudo install -m 755 kookbox /usr/local/bin/kookbox
     ```
   - **From a checkout:** run `make build`, then `sudo install -m 755 bin/kookbox /usr/local/bin/kookbox`.
3. Create the data and log folders:
   ```sh
   mkdir -p ~/Library/"Application Support"/kookbox ~/Library/Logs/kookbox
   chmod 700 ~/Library/"Application Support"/kookbox
   ```

## Configure the agent

Copy [`deploy/launchd/com.kookbox.server.plist`](../../deploy/launchd/com.kookbox.server.plist) ([on GitHub](https://github.com/jpmarr/kookbox/blob/master/deploy/launchd/com.kookbox.server.plist)) to `~/Library/LaunchAgents/`, then edit it:

- Replace `YOU` with your user name (`id -un`). launchd doesn't expand `~` or `$HOME`.
- Set `KOOKBOX_MUSIC`, `TZ`, and `KOOKBOX_JOIN_URL` (your https address; see [https.md](https.md)). Without an https address yet, delete both `KOOKBOX_JOIN_URL` and `KOOKBOX_TRUSTED_PROXIES`. kookbox then works on this Mac only, while Snapcast speakers still play.
- Any other setting from the README's configuration table goes in `EnvironmentVariables` too.

`PATH` covers both Homebrew prefixes, so kookbox finds ffmpeg. Without ffmpeg kookbox still starts and passes its health check, but rooms stay silent. Its log says so.

```sh
plutil -lint ~/Library/LaunchAgents/com.kookbox.server.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.kookbox.server.plist
```

## First start

The log holds the single-use owner link and its QR code:

```sh
tail -n 60 ~/Library/Logs/kookbox/kookbox.log
```

With `KOOKBOX_JOIN_URL` set, the log line has two links. Open the `on_this_computer` link on this Mac to become the owner here, where passkeys and Spotify linking work, or scan the QR with your phone. Without a separate join URL there is only `url`; open that. Each start without an owner prints a new link, and earlier ones stop working. If you missed it, or the 30 minutes ran out, run this with the same data folder:

```sh
KOOKBOX_DATA=~/Library/"Application Support"/kookbox KOOKBOX_JOIN_URL=https://… kookbox admin link
```

## Day to day

| Task | Command |
|---|---|
| Status (`state`, `pid`, `last exit code`) | `launchctl print gui/$(id -u)/com.kookbox.server` |
| Restart | `launchctl kickstart -k gui/$(id -u)/com.kookbox.server` |
| Stop until next login | `launchctl bootout gui/$(id -u)/com.kookbox.server` |
| Reload after editing the plist | `bootout`, then `bootstrap` again |
| Upgrade | replace `/usr/local/bin/kookbox`, then restart |

Backups run nightly into the data folder; see the README's [Backups](../../README.md#backups) section. Copy them, and `secret.key` from the same folder, somewhere off this Mac.

## Keep the Mac available

- **Log in automatically:** System Settings → Users & Groups → *Automatically log in as*. macOS doesn't offer this while FileVault is on. In that case someone has to log in after each restart before kookbox starts.
- **Don't sleep:** System Settings → Energy (Battery → Options on a laptop). Turn on *Prevent automatic sleeping when the display is off* and *Start up automatically after a power failure*. Or use `sudo pmset -a sleep 0 autorestart 1`. Display sleep is a separate setting; for a kiosk on this Mac's screen, also see [display-kiosk.md](display-kiosk.md).
- **Local network:** the first time kookbox reaches another machine on your network (a Navidrome NAS, or a snapserver elsewhere), macOS may ask whether it may find devices on the local network. If such a server works from Terminal but not from the agent, allow kookbox under System Settings → Privacy & Security → Local Network.
