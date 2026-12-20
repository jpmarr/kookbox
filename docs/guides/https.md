# Optional: https

kookbox works over plain http: phones on your network scan the QR code and stay signed in. On plain http, though, the session cookie crosses your network unencrypted, phones can't use passkeys, they render effects single-threaded, and they can't [install kookbox as an app](#install-kookbox-on-your-phone). Add https if you want those, or want people to join from outside your network.

Pick one way to get https:

- **Built-in:** kookbox gets its own name and certificate. No domain, account or proxy, but it works on your home network only.
- **Tailscale Serve:** zero configuration, and only people on your tailnet can reach it. Good for a home box and friends you invite.
- **Caddy with a DNS-01 certificate:** use this for your own domain, on the LAN or the internet. No port needs to be open for the certificate.

## Built-in https (kookbox.direct)

kookbox registers a random name such as `ab12cd34.kookbox.direct` with a name service. The name points at this computer's LAN address. kookbox gets a Let's Encrypt certificate for it through the same service and serves https on port 8443. About a minute after the first start, the join QR switches to `https://ab12cd34.kookbox.direct:8443`, and the log says `phones on your network can join over https at …`. Until then phones join over http as before.

- **On by default** for a plain install. The project runs the name service at `https://api.kookbox.direct`. It stays off when you set `KOOKBOX_JOIN_URL`, set `KOOKBOX_PUBLIC_URL` to anything but `localhost`, or bind kookbox to loopback (a proxy setup); set `KOOKBOX_NAME_SERVICE=https://api.kookbox.direct` to turn it on anyway, or `off` to turn it off.
- **The QR and links switch to https.** `KOOKBOX_PUBLIC_URL` stays `http://localhost:8080`, so passkeys and the Spotify link on this computer keep working. This is the [home setup](#which-address-goes-where-tailscale-and-caddy) with nothing to configure. A `KOOKBOX_JOIN_URL` you set still wins, so remove an old `KOOKBOX_JOIN_URL=http://<LAN IP>:8080`.
- **Passkeys work on the name too.** Phones and installed apps on `https://ab12cd34.kookbox.direct:8443` can add a passkey under **Devices & passkeys** and sign back in with it. Each passkey works only at the address it was made on: one made on `localhost` signs in on this computer only, one made on the name signs in on the name only.
- **Old http links move over.** A signed-out phone that opens `http://<LAN IP>:8080` (a typed address or an old invite) goes on to the name, keeping the invite or handoff link, if the name answers within a moment. If it doesn't, the phone stays on http. Phones already signed in on http stay there.
- **Port:** set `KOOKBOX_HTTPS_ADDR=:443` to drop the port from the address, if nothing else on the computer uses 443 (Tailscale, a NAS page or Caddy often do). On Linux, the binary needs `CAP_NET_BIND_SERVICE` for 443, as for [Caddy](#caddy-with-dns-01).
- **Give the computer a fixed LAN address** with a DHCP reservation on your router. kookbox updates the name when the address it detects changes, but phones may still have the old one cached for a minute or two. A `KOOKBOX_LAN_IP` you set is never updated: change it and restart kookbox.
- **Docker:** set `KOOKBOX_LAN_IP` to the computer's LAN address, because a container can't see it, and keep `- "8443:8443"` in `deploy/docker-compose.yml`. The published port must match the one kookbox listens on (with `:443`, publish `443:443`). The certificate and the name's credentials live in the `kookbox-data` volume, so the name survives updates.
- **Keep the data directory.** It holds `httpsname.json` (the name and its secret) and the certificate. Without them kookbox registers a new name, and QR codes, installed apps and passkeys that use the old name stop working.
- **If phones can't open the name:** some routers block DNS answers that point at a private address (DNS rebinding protection). If a phone on your Wi-Fi can't resolve the name but `dig @1.1.1.1 ab12cd34.kookbox.direct` works, allow `kookbox.direct` in that router setting, or set a public DNS server (such as 1.1.1.1) on the phone.
- **Privacy:** the name service sees your public IP address when kookbox registers and whenever it updates the name, and it publishes your server's LAN address in public DNS. Its certificate is recorded in public Certificate Transparency logs, so anyone can list kookbox names and look up the LAN addresses they point at. Nothing else goes through it: music, rooms and guests stay on your network. Names unused for 90 days are removed; kookbox then registers a new one, and passkeys made on the old name stop working. People sign back in with **Add another device** from a device still signed in, the owner with an owner link, and anyone else with a new invite. Report abuse to `abuse@kookbox.direct`.
- **Home network only.** The name points at a LAN address, so it doesn't work from outside. For that, use Tailscale or your own domain below.

## Which address goes where (Tailscale and Caddy)

With a proxy there are two setups. Both work with either proxy.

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
- **`KOOKBOX_TRUSTED_PROXIES`:** the proxy's address, so rate limits apply per client rather than to the proxy. It is `127.0.0.1` when kookbox runs as a binary on the same machine. For Docker, see [Docker behind a proxy](#docker-behind-a-proxy) below.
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

The steps below use a subdomain of a domain you own, delegated to AWS Route 53: `home.example.com`, with kookbox at `jukebox.home.example.com`. The rest of the domain stays wherever it is now, so this works even if your registrar's DNS has no usable API. A Route 53 hosted zone costs about $0.50 a month. If your domain's DNS is already at Cloudflare, see [Cloudflare instead](#cloudflare-instead).

1. **Create the zone.** In the Route 53 console, choose **Hosted zones → Create hosted zone**, enter `home.example.com`, and keep it public. Note the zone ID and the four name servers listed in its `NS` record.
2. **Delegate the subdomain.** At your current DNS host (GoDaddy, for example), add four `NS` records with the name `home`, one for each Route 53 name server. Check it, which can take a few minutes:
   ```sh
   dig NS home.example.com +short          # the four awsdns name servers
   ```
3. **Point the name at the server.** Give the server a fixed LAN address with a DHCP reservation on your router. Then, in the Route 53 zone, add an `A` record `jukebox.home.example.com → 192.168.1.20` (the server's address). Phones then resolve the name on any DNS, including Android's Private DNS and iCloud Private Relay. Some routers drop public answers that hold a private address (DNS rebinding protection). If phones on your Wi-Fi can't resolve the name but `dig @1.1.1.1 jukebox.home.example.com` works, allow `home.example.com` in that router setting.
4. **Make an AWS key for Caddy.** In IAM, create a user with no console access and attach this policy, with your zone ID in place of `Z0123456789ABC`. It can change records in that zone only. Then create an access key for the user.
   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Action": ["route53:ChangeResourceRecordSets", "route53:ListResourceRecordSets", "route53:GetChange"],
         "Resource": ["arn:aws:route53:::hostedzone/Z0123456789ABC", "arn:aws:route53:::change/*"]
       },
       {
         "Effect": "Allow",
         "Action": ["route53:ListHostedZones", "route53:ListHostedZonesByName"],
         "Resource": "*"
       }
     ]
   }
   ```
5. **Build Caddy with the Route 53 module.** The stock `brew` and `apt` builds don't include it.
   ```sh
   go install github.com/caddyserver/xcaddy/cmd/xcaddy@latest            # needs Go
   "$(go env GOPATH)"/bin/xcaddy build --with github.com/caddy-dns/route53   # writes ./caddy
   ./caddy list-modules | grep dns.providers.route53
   ```
6. **Configure and run Caddy** with [`deploy/Caddyfile.example`](../../deploy/Caddyfile.example) ([on GitHub](https://github.com/jpmarr/kookbox/blob/master/deploy/Caddyfile.example)):
   ```sh
   cp deploy/Caddyfile.example Caddyfile      # set your host name
   export AWS_ACCESS_KEY_ID=… AWS_SECRET_ACCESS_KEY=…
   ./caddy validate --config Caddyfile
   ./caddy run --config Caddyfile
   ```
   The first start takes a minute or so while Let's Encrypt checks the DNS record. On Linux, an ordinary user can't listen on port 443. Allow it once per build with `sudo setcap cap_net_bind_service=+ep ./caddy`, or set `AmbientCapabilities=CAP_NET_BIND_SERVICE` in its systemd unit. A Mac needs nothing extra.
   Caddy keeps its certificates in its data directory (`~/Library/Application Support/Caddy` on a Mac, `~/.local/share/caddy` on Linux) and renews them by itself, so the AWS key must stay in its environment. To keep it running, give it a LaunchAgent or a systemd unit, like kookbox's in [mac-host.md](mac-host.md).
7. Set `KOOKBOX_JOIN_URL` (or `KOOKBOX_PUBLIC_URL`) to `https://jukebox.home.example.com` and `KOOKBOX_TRUSTED_PROXIES=127.0.0.1`, then restart kookbox.

### Cloudflare instead

Build with `--with github.com/caddy-dns/cloudflare`. Make an API token (My Profile → API Tokens) with **Zone → Zone → Read** and **Zone → DNS → Edit**, limited to your zone, and export it as `CF_API_TOKEN`. In the Caddyfile, use `dns cloudflare {env.CF_API_TOKEN}` in place of `dns route53`. Point the name at the server as in step 3, with a **DNS only** (grey-cloud) `A` record or a record on your router. Other providers are listed at [caddy-dns](https://github.com/caddy-dns).

## Install kookbox on your phone

Once the join QR points at an https address, guests can install kookbox and open it like an app, full-screen with its own icon.

Join the room first: scan the join QR, enter a name and tap **Join the room**. Installing before that leaves the app on the sign-in page.

- **Android (Chrome):** choose **⋮ → Add to home screen → Install**. Chrome may also offer **Install** in a banner. Over plain http, Chrome only adds a bookmark that opens in a browser tab.
- **iPhone (Safari):** choose **Share → Add to Home Screen** and leave **Open as Web App** on.

The installed app starts at the room's home page and keeps the guest signed in.

## Docker behind a proxy

The proxy on the host reaches kookbox through Docker's published port. kookbox therefore sees the compose network's gateway address, not `127.0.0.1`, on Docker Desktop and on Linux alike:

```sh
docker network inspect kookbox_default -f '{{(index .IPAM.Config 0).Gateway}}'     # e.g. 172.19.0.1
```

Set `KOOKBOX_TRUSTED_PROXIES` to that single address, not to the whole subnet. Docker can give the network a different subnet if it's recreated, so check again after `docker compose down`. The setting only affects rate limiting, so a wrong value is harmless: it just limits everyone as one client.

## Check it

From any machine that can reach the address:

With built-in https, `<host>` is `<name>.kookbox.direct:8443`.

```sh
curl -sI https://<host>/display | grep -i cross-origin     # COOP same-origin, COEP require-corp
```

Then, in a browser:

- `https://<host>` opens the client, and the room connects.
- In the console on that page, `crossOriginIsolated` is `true`.
- On `/display`, the join QR points at the https address. A phone that scans it joins and stays signed in after a reload. If the QR still names `localhost`, the display says phones can't open it: set `KOOKBOX_JOIN_URL` (or `KOOKBOX_LAN_IP` in Docker).
