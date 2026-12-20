# Spike: zero-setup https name service

**Question:** can any kookbox install get a trusted https address with no setup, so guests on the Wi-Fi can scan the QR, join, and install kookbox as a full-screen app?

**Answer: yes.** A prototype on `kookbox.direct` worked end to end on a real Android phone (Chrome) and an iPhone (Safari), on 2026-12-20. Each install got a random name, a private-IP A record, and a Let's Encrypt certificate obtained by kookbox-side code through DNS-01. Both phones joined over https, installed the app, and reopened it full-screen and still signed in. One finding changes the design: negative DNS caching (below).

Code: [`spikes/namesvc`](../../spikes/namesvc). `namesvc serve` is the service. `namesvc front` is the install side: it registers, sets the A record, gets the certificate with certmagic, and serves TLS in front of an unmodified kookbox.

## 1. End-to-end prototype

| Step | Result |
|---|---|
| `POST /v1/register` | The service picks an 8-character base32 label (`rlxpqcxz.kookbox.direct`) and returns a 256-bit secret. Only its SHA-256 is stored. |
| `PUT /v1/a` | Accepts private IPv4 only (RFC 1918). Public addresses, loopback and IPv6 are rejected (unit-tested). UPSERTs the A record with TTL 60. |
| DNS-01 | certmagic's libdns provider calls `PUT/DELETE /v1/acme`, and the service writes `_acme-challenge.<label>` TXT. A staging certificate took 70 s, a production one about 67 s. |
| TLS | Production certificate from Let's Encrypt (YE1, 90 days), trusted by macOS, Chrome, Android and iOS with no extra setup. |
| Desktop (Chrome, mobile emulation) | Owner and guest joined over https. The guest was still signed in at `start_url`. `isSecureContext` and `crossOriginIsolated` were both true, and `Page.getInstallabilityErrors` returned `[]`. |
| Android Chrome and iPhone Safari (user, home Wi-Fi) | Scan, join and install worked; the app opened full-screen and was still signed in. |

**Things the build must handle:**
- **Wait for Route 53 to sync.** The first attempt failed because Let's Encrypt validated before Route 53 had propagated the TXT record (NXDOMAIN at secondary validation). certmagic's own propagation check had passed too early. The service now waits for Route 53 `INSYNC` (about 30 s per change) before it replies. Each certificate therefore takes about a minute, which is fine for a one-off at first start and for renewals in the background.
- **Negative caching is the real trap.** The first label was looked up before its A record existed. The home router's upstream resolver then kept answering NXDOMAIN, re-caching it with the zone's SOA TTL (900 s), long after the record was live. Public resolvers answered correctly, and a fresh label resolved through the router straight away. Route 53's default SOA *minimum* is 86400 s, and some resolvers cache NXDOMAIN for that long. The real service must:
  - set the zone's SOA TTL and minimum to about 60 s;
  - create the A record before the name is returned to the install, so nothing can look a name up before it exists.
- Let's Encrypt once returned a transient 404 when downloading the issued certificate. The retry succeeded; certmagic's normal retry and backoff covers this once it runs in the background rather than fatally at start-up.

## 2. Resolving private answers (DNS rebinding protection)

| Resolver | `rlxpqcxz.kookbox.direct` → 192.168.1.156 |
|---|---|
| Home router (dnsmasq) | ✅ (it doesn't block rebinding; `*.nip.io` private answers pass too) |
| 1.1.1.1, 8.8.8.8, 9.9.9.9, OpenDNS, AdGuard (94.140.14.14), NextDNS (45.90.28.0) | ✅ |
| dns.google DoH, Cloudflare DoH | ✅ |
| Tailscale MagicDNS (100.100.100.100) | ✅ |

Android Private DNS and iCloud Private Relay were not on for the test phones. Both use DoH or ODoH resolvers in the same families as the ones above (Google, Cloudflare and others), which answered correctly, so they should work. That is inferred, not tested.

**Who blocks it:** routers with rebinding protection on drop answers that are private addresses for public names. That covers FRITZ!Box (on by default), OpenWrt with dnsmasq `stop-dns-rebind` (on by default in LuCI), pfSense/OPNsense (on by default) and Ubiquiti UniFi (optional), plus filtering DNS (NextDNS or AdGuard with the rebinding option on). Most ISP-supplied routers don't. Plex hits the same problem with `plex.direct` and documents the same fix.

**Fallback, cheapest first:**
1. Allow `kookbox.direct` in the router's rebinding setting (one line in the guide).
2. The QR's plain `http://<LAN IP>:<port>` join still works; it just can't install as a full-screen app. kookbox can detect this by having the client fetch the https name once and show a hint if it fails.
3. The own-domain Caddy guide.

## 3. Hosting the service

The service is about 250 lines of Go with three endpoints and one table.

| | Lambda + function URL + DynamoDB + Route 53 | Small VPS (e.g. a $4–6/month instance) + Route 53 |
|---|---|---|
| Monthly cost at hobby scale (≤ 10k installs) | Route 53 zone $0.50 + queries $0.40/M; Lambda and DynamoDB stay inside the free tier. **About $1/month.** | $4–6 + $0.50 + queries |
| Operations | No server to patch. A deploy is a zip. | OS updates, TLS for the API, backups of the state file. |
| Fit | Requests are rare (register once, an A update on IP change, 2 TXT changes per renewal every ~60 days). A Lambda can wait 30 s for `INSYNC`. | Runs the spike binary as is. |

**Recommendation:** Lambda with a function URL plus DynamoDB. Registration rate limits per source IP can live in DynamoDB with a TTL.

Limits to know about:
- Route 53 allows 5 change requests per second per AWS account. That's ample, but the service should batch and retry.
- A zone holds 10,000 records by default. Each install uses one, plus a short-lived TXT. Beyond that the limit can be raised, for a small per-record fee.

**What the user owns:**
- the domain: `kookbox.direct` is bought, and its DNS is on Route 53 zone `Z06084532GN0QWTR6UUT4`. The Public Suffix List requires more than two years left on the registration, so renew it to 2+ years before applying;
- the AWS account and a deploy role;
- an abuse contact address (for the PSL entry and the site);
- a privacy line: "the name service sees your public IP when you register and your server's LAN IP, which it publishes in DNS";
- the PSL pull request (with a `_psl` TXT record). Acceptance takes weeks to months. Until then, Let's Encrypt's limit of 50 new certificates a week applies to the whole of `kookbox.direct`. Renewals don't count against it, so this only limits how many *new* installs can start per week.

## 4. Port and serving

- **The port isn't the problem.** On macOS since Mojave, a normal user can bind 80 and 443 (checked as uid 501). In Docker, the default `ip_unprivileged_port_start=0` lets the non-root `USER kookbox` bind 443 (checked on Docker 29). On bare Linux, binding 443 needs `CAP_NET_BIND_SERVICE` (`setcap`, or `AmbientCapabilities=` in systemd), as `docs/guides/https.md` already describes for Caddy.
- **The real conflict is that something else often owns 443.** On the test Mac, Tailscale already listens on `*:443`. Other home servers (NAS UIs, Pi-hole, Caddy) do too.
- **Recommendation:** serve https on **8443 by default**, with the port in the URL. The QR hides the URL anyway, the installed app keeps it, and 8443 needs no privileges anywhere. Make `KOOKBOX_HTTPS_ADDR=:443` an option for hosts where it's free.
- **Effect on the current setup:**
  - Plain http on `:8080` stays. `KOOKBOX_PUBLIC_URL=http://localhost:8080` stays for passkeys and the Spotify `127.0.0.1` callback on the host.
  - Only the join URL (`KOOKBOX_JOIN_URL`) switches to the https name, which is exactly the "home setup" that already exists.
  - Docker: publish `8443`, and keep the data dir (it holds the certificate and the install secret) on the existing volume. The LAN IP detection, which is loopback in Docker, needs the host's IP passed in as it is today (`KOOKBOX_JOIN_URL` / a new `KOOKBOX_LAN_IP`).

## 5. Estimate for the real build

| Piece | Effort |
|---|---|
| Service: Lambda + DynamoDB, SOA TTL fix, rate limits, expiry of unused labels (~90 days), IaC (a small CloudFormation or Terraform file), tests | 2–3 days |
| kookbox: an `internal/httpsname` package (register on first run, keep the A record current when the LAN IP changes, certmagic with the service-backed libdns provider, an https listener next to http, the join URL switching to https once a certificate is ready); `KOOKBOX_NAME_SERVICE=off\|<url>`; admin status line | 3–4 days |
| Docker, docs (rebinding fallback, privacy line), e2e verify | 1–2 days |
| **Total** | **about 1.5–2 weeks of card work (large), split into 3 cards** |

Dependencies: certmagic brings in about 10 modules (acmez, zap, x/crypto/acme, libdns), all permissively licensed.

**Remote access (a later phase)** is a different problem. Private-only A records keep the names useless for phishing, and opening them to public IPs would undo that. Remote guests need a reachable path: port forwarding plus a public A record on a separate `remote.` label (each user's own decision), or a relay/tunnel (the project running one costs real bandwidth; Tailscale Funnel or Cloudflare Tunnel are per-host accounts). Estimate: a spike of its own, then 1–2 weeks. The certificate side carries over unchanged.

## Clean-up

The spike's labels (`ynngzd4x`, `i44ylbjf`, `rlxpqcxz`) and their A records have been deleted from the zone, and every spike process has been stopped. The zone `kookbox.direct` stays for the real service. The spike IAM key (`kookbox-namesvc-spike`) can be deleted, or kept, scoped as it is, for building the real service.
