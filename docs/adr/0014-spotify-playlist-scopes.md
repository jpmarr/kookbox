# ADR-0014: Ask Spotify for playlist read scopes, and import only the host's own playlists

- Status: Accepted (user decision, 2026-12-19)
- Date: 2026-12-19

## Context
Admins want to fill the library from a Spotify playlist. Until now the Spotify link asked only for the two playback
scopes, and any wider grant was flagged for revoking. Reading playlists needs `playlist-read-private`. Collaborative
playlists also need `playlist-read-collaborative`.

Kookbox is self-hosted, so each install runs its own Spotify app in the Personal (development) tier. Since Spotify's
February 2026 Web API changes, that tier gets the items of a playlist only when the linked account owns it, and
probably when it collaborates on it. Other people's public playlists and followed playlists return metadata only.
Spotify's editorial and algorithmic playlists return 404. Extended Quota is open only to organisations.

## Decision
- The link asks for the playback scopes and both playlist read scopes. Only the playback scopes are required: a link
  without the playlist scopes keeps playing, and the host is offered a re-link when they want to import.
- Only the linked account's own and collaborative playlists can be imported. Other playlists are listed but greyed
  out, with a hint to copy their songs into a playlist of the host's own. Nothing scrapes Spotify's web player or
  embeds.
- An import is a one-off. New tracks are admitted with filler on, tracks already in the library keep their filler
  setting, and the chosen tags go on every track in the playlist.

## Consequences
- Existing links don't break; `playlistsGranted` on `/api/spotify` tells the client whether to offer a re-link.
- If Spotify widens or narrows Personal-tier access, only `internal/source/spotify/playlists.go` and the UI's wording
  change.
- Re-syncing a remembered playlist is left for later.
