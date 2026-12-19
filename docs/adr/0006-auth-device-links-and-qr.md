# ADR-0006: Identity uses device links and QR codes, with optional passkeys and no passwords

- Status: Accepted (user, 2026-12-16; QR-code extension requested by the user)
- Date: 2026-12-16

## Context
Listeners are friends, family or colleagues joining a room, often from a phone at a party. The legacy MD5 challenge auth and the Windows identity are dropped. The server runs at home (ADR-0007), often on a box **with a screen** next to the speakers. Options considered: invite and device links, email magic links (a home server needs SMTP, and links land in spam), OIDC only (every listener would need an identity-provider account), and invite links plus OIDC.

## Decision
**Invite links create device sessions. Passkeys are optional. QR codes are used wherever a link would be typed.**

1. **First boot:** the server prints an **admin bootstrap link + QR code in the terminal** (and in `docker logs`). It is single-use and expires after 30 minutes. Scanning it makes you the owner. `kookbox admin link` reissues it.
2. **Join QR on `/display`:** the kiosk screen shows a **rotating join QR** (a new token every ~2 minutes; scoped to the room and the default role; limited uses; expires shortly after rotating). Scan → pick a display name and avatar → you're in. Owners can freeze or hide it, or switch the room to approval-required (a moderator approves new joiners from the queue UI).
3. **Invite links** (for remote people): created by a moderator with a role, an expiry and a max-uses count, and shareable as a URL or QR.
4. **Device session:** a random 256-bit token, stored hashed, in an `HttpOnly; Secure; SameSite=Lax` cookie. It lives long (sliding 180 days) and can be revoked per device from "My devices" or by admins.
5. **Add another device:** a signed-in device shows a **one-time handoff QR** (60 s, single use) that a second device scans to join as the same user. This is the main recovery path.
6. **Passkeys (optional):** users can add a passkey (go-webauthn on the server; a WebAuthn JS-interop wrapper on the client) to sign in on new devices without a handoff. Discoverable, usernameless login.
7. **Later (not MVP):** OIDC "Sign in with…" for self-hosters with an identity provider (Pocket ID, Authelia, Authentik).

## Consequences
- No passwords, email or SMTP. Losing every device with no passkey means asking a moderator for a new link, which we accept.
- Needs HTTPS with a stable hostname (passkeys and secure cookies). ADR-0007 covers this with Caddy or Tailscale Serve.
- Roles (`listener`, `dj`, `moderator`, `owner`) and the quota policy (ADR-0011) hang off room membership.
- QR generation: server side for the terminal (a Go terminal QR library), client side for `/display` and handoff (a Dart QR painter that fits the skin).
- go-webauthn is v0 (API may break); pin it and wrap it behind `internal/auth`.
- Rate limits on join and handoff endpoints. Join-token scans are logged as `play_events`-style audit events.

## Addendum: passkeys (2026-12-17)
- **Client:** thin hand-rolled `package:web` WebAuthn interop behind the `Browser` seam, with no pub package (user decision). `passkeys` isn't tagged wasm-ready and carries native plugins; `web_authn_web` is too immature. Options are converted from base64url by hand rather than with `parse*OptionsFromJSON`, so older Safari works too. The client fetches ceremony options before the tap, because Safari drops the user gesture across a network round trip.
- **Relying party:** the RP ID is the host of `KOOKBOX_PUBLIC_URL` and the only allowed origin is that URL's origin. Passkeys are off unless the URL is `https://<hostname>` or `http://localhost`; IP addresses can't be RP IDs. Changing the host orphans every passkey.
- **Ceremonies:** held in memory for 5 minutes, single use, and capped at 1024 (oldest evicted). A restart drops them. Attestation is `none`, resident keys are required, and user verification is preferred. A signature counter that goes backwards is logged, not refused, because synced passkeys report 0.
- **Sessions:** a passkey sign-in creates a device session (`devices.passkey_id` records which passkey), with the same existing-session rules as a handoff. Removing a passkey does not sign out devices that used it. Display and dev sessions can't add passkeys. Each user may have at most 20.

## Addendum: join URL (2026-12-18, user decision)
- **Problem:** QR links were built from `KOOKBOX_PUBLIC_URL`. Its default, `http://localhost:<port>`, keeps passkeys and the Spotify loopback redirect working on the server computer, but a phone that scans it opens its own localhost.
- **Decision:** `KOOKBOX_JOIN_URL` sets the address used for links other devices open: the owner link and the join, pairing and handoff QR codes. It defaults to the public URL and should be `https://` (Tailscale Serve or Caddy, ADR-0007). The public URL keeps the passkey RP ID and origin.
- **Passkeys:** they are bound to the public URL's host, so the server offers them (`passkeys` on `/api/me`) only to requests for that host. Devices on the join host sign in with join links and handoffs.
- **Warnings:** the server logs a warning at startup when the join URL is loopback, or is plain http without insecure cookies. The QR screens say so when the link names this computer.
- **Rejected:** QR links on the LAN IP over plain http with non-Secure cookies on LAN hosts. It needs no https, but session tokens would cross the LAN in clear, against §4 and ADR-0007.

## Addendum: Open display (2026-12-19, user decision)
- **Problem:** turning a signed-in browser into a display (self-pairing) signed the person out of that browser and of any installed app sharing its cookies. The display page can't change the room, so giving up the sign-in bought nothing.
- **Decision:** self-pairing is removed. *Open display* opens `/display?room=<id>` with the member's own session; the page renders for any member of that room. `POST /api/rooms/{room}/join-code` also serves a member who may invite (Invite and a grant cap of at least listener). The room keeps one current code; a new one is minted under the asking member's invite right. Pairing by code is unchanged for dedicated screens.

## Sources
- go-webauthn: https://github.com/go-webauthn/webauthn
- go-webauthn on pkg.go.dev: https://pkg.go.dev/github.com/go-webauthn/webauthn
- Flutter web passkey packages: https://pub.dev/packages/passkeys, https://pub.dev/packages/web_authn_web

## Addendum: simple by default (2026-12-19, user decision)
- **Decision:** reverses the rejection above. With no configuration, links other devices open use this computer's private LAN address over plain http, looked up each time a link is made. `KOOKBOX_JOIN_URL` overrides it. https (ADR-0007) and passkeys are optional.
- **Cookie:** one name, `kookbox_session`, `Secure` only when the request arrived over https (TLS or `X-Forwarded-Proto: https`), which amends §4. The legacy `__Host-kookbox_session` is still read and replaced, so no upgrade or setting change signs anyone out. `KOOKBOX_INSECURE_COOKIES` is ignored.
- **Recovery:** a forced owner link (`kookbox admin link`, `KOOKBOX_BOOTSTRAP=1`) signs the device in as the first server owner, or makes one if there is none.
- **Accepted costs:** on plain http, session tokens cross the LAN in clear, and LAN devices get no passkeys and no cross-origin isolation.
