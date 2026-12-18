# Snapcast speakers

Snapcast plays a room in sync on several speakers. Setting up the server side (snapserver and `KOOKBOX_SINKS`) is covered in the README's [Snapcast](../../README.md#snapcast) and [Docker](../../README.md#docker) sections. This guide sets up the speakers. Each one runs `snapclient`, pointed at the snapserver on port 1704.

The server's firewall must allow TCP 1704 from the speakers. Nothing else needs to be open: the control ports stay on the server.

## macOS

```sh
brew install snapcast
snapclient tcp://<server>:1704
```

The Mac build plays to the current default output, so pick the speaker in System Settings → Sound. To keep it running, use a LaunchAgent like [mac-host.md](mac-host.md)'s, with `ProgramArguments` set to the path from `command -v snapclient` (`/opt/homebrew/bin/snapclient` on Apple silicon, `/usr/local/bin/snapclient` on Intel) and `tcp://<server>:1704`, plus `RunAtLoad` and `KeepAlive`.

## Linux and Raspberry Pi

```sh
sudo apt install snapclient
snapclient --list                        # sound cards
```

Then set the options in `/etc/default/snapclient`:

```sh
SNAPCLIENT_OPTS="--hostID kitchen tcp://<server>:1704"
```

Add `--soundcard <name from --list>` to use a card other than the default. Snapclient before 0.32 (Debian 12 and 13 ship 0.26 and 0.31) doesn't take the URL form, so use `--host <server>` instead; `snapclient --version` tells you which you have. Then restart it, because the package has already started it with the old options:

```sh
sudo systemctl enable snapclient
sudo systemctl restart snapclient
journalctl -u snapclient -f
```

## Android

Install **Snapdroid** from Google Play or F-Droid, and add the server's address and port 1704.

## Names, volume and latency

- `--hostID <name>` gives a speaker a stable name. Otherwise it is named after its MAC address.
- Volume and latency are set per speaker through snapserver's control interface (JSON-RPC on port 1705), which Snapweb and Snapdroid use. It has no authentication, so `deploy/snapserver.conf` binds it to the server only, and compose doesn't publish it. To control speakers from a phone, widen `bind_to_address` under `[tcp-control]` on purpose, on a network you trust. If one speaker plays slightly early or late (a Bluetooth or AirPlay hop, for example), give it a latency in milliseconds.
- Run `snapclient --help` for the full list of options: the available flags differ between builds and platforms.

## Check it

kookbox logs the stream's status and how many clients are connected, from snapserver's control port. A speaker that is connected but silent usually has the wrong sound card, or its system volume is at zero.
