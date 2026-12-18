# Snapcast speakers

Snapcast plays a room in sync on several speakers. Setting up the server side (snapserver and `KOOKBOX_SINKS`) is covered in the README's [Snapcast](../../README.md#snapcast) and [Docker](../../README.md#docker) sections. This guide sets up the speakers. Each one runs `snapclient`, pointed at the snapserver on port 1704.

The server's firewall must allow TCP 1704 from the speakers. Nothing else needs to be open: the control ports stay on the server.

## macOS

```sh
brew install snapcast
snapclient tcp://<server>:1704
```

The Mac build plays to the current default output, so pick the speaker in System Settings → Sound. To keep it running, use a LaunchAgent like [mac-host.md](mac-host.md)'s, with `ProgramArguments` set to `/opt/homebrew/bin/snapclient` and `tcp://<server>:1704`, plus `RunAtLoad` and `KeepAlive`.

## Linux and Raspberry Pi

```sh
sudo apt install snapclient
snapclient --list                        # sound cards
```

Then set the options in `/etc/default/snapclient`:

```sh
SNAPCLIENT_OPTS="--hostID kitchen tcp://<server>:1704"
```

Add `--soundcard <name from --list>` to use a card other than the default. Then:

```sh
sudo systemctl enable --now snapclient
journalctl -u snapclient -f
```

## Android

Install **Snapdroid** from Google Play or F-Droid, and add the server's address and port 1704.

## Names, volume and latency

- `--hostID <name>` gives a speaker a stable name. Otherwise it is named after its MAC address.
- Volume and latency are set per speaker from snapserver's JSON-RPC or Snapweb. Both listen on the server only, so use them there: open Snapweb at `http://127.0.0.1:1780` on the server, or forward the port over SSH. With compose, Snapweb isn't published by default: publish it as `"127.0.0.1:1780:1780"`. If one speaker plays slightly early or late (a Bluetooth or AirPlay hop, for example), give it a latency in milliseconds.
- Run `snapclient --help` for the full list of options: the available flags differ between builds and platforms.

## Check it

kookbox logs the stream's status and how many clients are connected, from snapserver's control port. A speaker that is connected but silent usually has the wrong sound card, or its system volume is at zero.
