# Optional: https

kookbox works over plain http: phones on your network scan the QR code and stay signed in. On plain http, though, the session cookie crosses your network unencrypted, phones can't use passkeys, and they render effects single-threaded. Add https if you want those, or want people to join from outside your network.

Pick one way to get https:

- **Tailscale Serve:** zero configuration, and only people on your tailnet can reach it. Good for a home box and friends you invite.
- **Caddy with a DNS-01 certificate:** use this for your own domain, on the LAN or the internet. No port needs to be open for the certificate.

## Which address goes where

There are two setups. Both work with either proxy.

| | Home setup (recommended) | All-https setup |
|---|---|---|
| `KOOKBOX_PUBLIC_URL` | `http://localhost:8080` (the default) | `https://<host>` |
| `KOOKBOX_JOIN_URL` | `https://<host>` | unset (follows the public URL) |
| Passkeys | on the server computer only | on every device |
| Phones sign in with | the join QR, invite links and handoffs | the same, plus passkeys |
| Spotify redirect | `http://127.0.0.1:8080/api/spotify/callback` (the default) | `https://<host>/api/spotify/callback` |

- **Home setup:** only the QR codes and links that other devices open change. The server computer keeps its passkeys and the Spotify link.
- **All-https setup:** switching an existing install orphans every passkey made on `localhost`, so add new ones afterwards. The devices and passkeys sheet marks the old ones "can't sign in here" (a passkey made before kookbox recorded its address isn't marked), and you can remove them there. You also need to add the new redirect URI to your Spotify app, set `KOOKBOX_SPOTIFY_REDIRECT_URI`, and link Spotify again.

Settings that go with either setup:

- **Optionally bind kookbox to loopback**, so nothing reaches it around the proxy. For the binary, use `KOOKBOX_ADDR=127.0.0.1:8080`. With compose, use `KOOKBOX_PORT=127.0.0.1:8080` in `deploy/.env`: the container still listens on all its interfaces, and Docker publishes it on loopback only.
- **`KOOKBOX_TRUSTED_PROXIES`:** the proxy's address, so rate limits apply per client rather than to the proxy. It is `127.0.0.1` when kookbox runs as a binary on the same machine. For Docker, see [Docker](#docker) below.
- **With compose, apply changes with `docker compose -f deploy/docker-compose.yml up -d`.** That recreates the container with the new `deploy/.env` and port. `docker compose restart` keeps the old ones.
- **Leave `KOOKBOX_ALLOWED_ORIGINS` unset.** Both proxies pass the original `Host` header through, so the browser's origin matches. Don't configure a proxy to rewrite `Host`: `/ws` would then refuse the connection, and Spotify linking would break.

## Tailscale Serve

1. Install Tailscale on the server and sign in. On a Mac the CLI lives inside the app: `alias tailscale=/Applications/Tailscale.app/Contents/MacOS/Tailscale`.
2. In the Tailscale admin console under **DNS**, turn on MagicDNS and **HTTPS Certificates**.
3. Check what is already served, because Serve has one configuration per machine:
   ```sh
   tailscale serve status
   ```
4. Proxy https to kookbox:
   ```sh
   tailscale serve --bg 8080
   ```
   Serve prints the address, `https://<machine>.<tailnet>.ts.net`. The first request takes a few seconds while it fetches the certificate.
5. Set `KOOKBOX_JOIN_URL` (home setup) or `KOOKBOX_PUBLIC_URL` (all-https) to that address. Set `KOOKBOX_TRUSTED_PROXIES=127.0.0.1` too, then restart kookbox.

To stop serving, remove only this route: `tailscale serve --https=443 off`. `tailscale serve reset` would also remove anything else this machine serves.

Friends need to be on the tailnet: invite them, or share just this machine with them from the admin console. Each phone then runs the Tailscale app. Tailscale Funnel would put kookbox on the public internet; that's a separate decision and isn't covered here.

## Caddy with DNS-01

Caddy proves to Let's Encrypt that you own the domain by writing a DNS record through your DNS provider's API. Nothing has to be reachable from the internet. LAN clients only need to reach port 443 on the server.

1. **Build Caddy with your DNS provider's module.** The stock `brew` and `apt` builds don't include one. This example uses Cloudflare; the other providers are listed at [caddy-dns](https://github.com/caddy-dns).
   ```sh
   go install github.com/caddyserver/xcaddy/cmd/xcaddy@latest            # needs Go
   "$(go env GOPATH)"/bin/xcaddy build --with github.com/caddy-dns/cloudflare   # writes ./caddy
   ./caddy list-modules | grep dns.providers.cloudflare
   ```
2. **Make a Cloudflare API token** (My Profile → API Tokens) with **Zone → Zone → Read** and **Zone → DNS → Edit**, limited to your zone.
3. **Point the name at the server for LAN clients.** Add a record on your router or local DNS server, for example `kookbox.example.com → 192.168.1.20`. A public DNS record that holds a private address works too, but many routers block such answers (DNS rebinding protection). If phones can't resolve the name, allow the domain in that setting.
4. **Configure and run Caddy** with [`deploy/Caddyfile.example`](../../deploy/Caddyfile.example) ([on GitHub](https://github.com/jpmarr/kookbox/blob/master/deploy/Caddyfile.example)):
   ```sh
   cp deploy/Caddyfile.example Caddyfile      # set your domain
   export CF_API_TOKEN=…
   ./caddy validate --config Caddyfile
   ./caddy run --config Caddyfile
   ```
   On Linux, an ordinary user can't listen on port 443. Allow it once per build with `sudo setcap cap_net_bind_service=+ep ./caddy`, or set `AmbientCapabilities=CAP_NET_BIND_SERVICE` in its systemd unit.
   Caddy keeps its certificates in its data directory (`~/Library/Application Support/Caddy` on a Mac, `~/.local/share/caddy` on Linux) and renews them by itself. To keep it running, give it a LaunchAgent or a systemd unit, like kookbox's in [mac-host.md](mac-host.md).
5. Set `KOOKBOX_JOIN_URL` (or `KOOKBOX_PUBLIC_URL`) to `https://kookbox.example.com` and `KOOKBOX_TRUSTED_PROXIES=127.0.0.1`, then restart kookbox.

## Docker

The proxy on the host reaches kookbox through Docker's published port. kookbox therefore sees the compose network's gateway address, not `127.0.0.1`, on Docker Desktop and on Linux alike:

```sh
docker network inspect kookbox_default -f '{{(index .IPAM.Config 0).Gateway}}'     # e.g. 172.19.0.1
```

Set `KOOKBOX_TRUSTED_PROXIES` to that single address, not to the whole subnet. Docker can give the network a different subnet if it's recreated, so check again after `docker compose down`. The setting only affects rate limiting, so a wrong value is harmless: it just limits everyone as one client.

## Check it

From any machine that can reach the address:

```sh
curl -sI https://<host>/display | grep -i cross-origin     # COOP same-origin, COEP require-corp
```

Then, in a browser:

- `https://<host>` opens the client, and the room connects.
- In the console on that page, `crossOriginIsolated` is `true`.
- On `/display`, the join QR points at the https address. A phone that scans it joins and stays signed in after a reload. If the QR still names `localhost`, the display says phones can't open it: set `KOOKBOX_JOIN_URL`.
