package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"slices"
	"strconv"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/store"
)

const maxImportItems = 10000

type importPages func(ctx context.Context, offset int) (tracks []source.Track, skipped int, more bool, err error)

type playlistImporter struct {
	st              *store.Store
	log             *slog.Logger
	libraryChanged  func()
	listingsChanged func()
	now             func() time.Time

	mu     sync.Mutex
	seq    int64
	job    importJSON
	cancel context.CancelFunc
	done   chan struct{}
}

type importJSON struct {
	ID       int64    `json:"id"`
	State    string   `json:"state"`
	Playlist string   `json:"playlist"`
	Tags     []string `json:"tags"`
	Total    int      `json:"total"`
	Done     int      `json:"done"`
	Added    int      `json:"added"`
	Existing int      `json:"existing"`
	Skipped  int      `json:"skipped"`
	Untagged int      `json:"untagged"`
	Error    string   `json:"error,omitempty"`
}

var errImportStore = errors.New("saving imported tracks")

const (
	importIdle      = "idle"
	importRunning   = "running"
	importDone      = "done"
	importFailed    = "failed"
	importCancelled = "cancelled"
)

type playlistJSON struct {
	ID            string `json:"id"`
	Name          string `json:"name"`
	Owner         string `json:"owner"`
	Collaborative bool   `json:"collaborative"`
	Tracks        int    `json:"tracks"`
	Importable    bool   `json:"importable"`
}

func newPlaylistImporter(st *store.Store, log *slog.Logger, libraryChanged func()) *playlistImporter {
	return &playlistImporter{st: st, log: log, libraryChanged: libraryChanged, now: time.Now, job: importJSON{State: importIdle}}
}

func (s *spotifyService) playlistReason(err error) (int, string) {
	switch {
	case errors.Is(err, spotify.ErrNotOwnPlaylist):
		return http.StatusUnprocessableEntity, "Spotify only lets Kookbox read playlists this account owns or collaborates on. In Spotify, add its songs to a playlist of your own, then import that."
	case errors.Is(err, spotify.ErrPlaylistUnavailable):
		return http.StatusUnprocessableEntity, "Spotify won't share that playlist. Spotify's own mixes and deleted playlists can't be imported."
	}
	var ue *room.UnavailableError
	if errors.As(s.unavailable(err), &ue) {
		return http.StatusServiceUnavailable, ue.Reason
	}
	return http.StatusServiceUnavailable, "Spotify isn't answering right now"
}

func (s *spotifyService) playlistsReady(w http.ResponseWriter, r *http.Request) bool {
	st, err := s.acct.Status(r.Context())
	switch {
	case err != nil:
		s.log.Error("spotify status", "err", err)
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return false
	case !st.Linked:
		writeAPIError(w, http.StatusConflict, "link Spotify first")
		return false
	case st.RelinkNeeded || !st.PlaylistsGranted:
		writeAPIError(w, http.StatusConflict, "link Spotify again to let Kookbox read your playlists")
		return false
	}
	return true
}

func (s *spotifyService) servePlaylists(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	if !s.playlistsReady(w, r) {
		return
	}
	offset, _ := strconv.Atoi(r.URL.Query().Get("offset"))
	page, err := s.acct.Playlists(r.Context(), max(0, offset))
	if err != nil {
		code, msg := s.playlistReason(err)
		writeAPIError(w, code, msg)
		return
	}
	out := struct {
		Playlists []playlistJSON `json:"playlists"`
		Total     int            `json:"total"`
		More      bool           `json:"more"`
		Next      int            `json:"next"`
	}{Playlists: []playlistJSON{}, Total: page.Total, More: page.More, Next: page.Next}
	for _, p := range page.Playlists {
		out.Playlists = append(out.Playlists, playlistJSON{
			ID: p.ID, Name: validUTF8(p.Name), Owner: validUTF8(p.Owner), Collaborative: p.Collaborative, Tracks: p.Tracks, Importable: p.Own,
		})
	}
	writeAPI(w, http.StatusOK, out)
}

func (s *spotifyService) serveImport(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var body struct {
		Playlist string   `json:"playlist"`
		Album    string   `json:"album"`
		Tags     []string `json:"tags"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096)).Decode(&body); err != nil {
		writeAPIError(w, http.StatusBadRequest, "send a playlist")
		return
	}
	if body.Album != "" {
		s.importAlbum(w, r, p, body.Album)
		return
	}
	id, ok := spotify.ParsePlaylistRef(body.Playlist)
	if !ok {
		writeAPIError(w, http.StatusBadRequest, "that isn't a Spotify playlist link")
		return
	}
	if len(body.Tags) > maxTagChanges {
		writeAPIError(w, http.StatusBadRequest, "too many tags at once")
		return
	}
	for _, t := range body.Tags {
		if e := tagName(t); e != nil {
			writeAPIError(w, http.StatusBadRequest, e.GetDetail())
			return
		}
	}
	if s.held.Load() {
		writeAPIError(w, http.StatusConflict, "Spotify's link is changing; try again in a moment")
		return
	}
	if !s.playlistsReady(w, r) {
		return
	}
	pl, err := s.acct.Playlist(r.Context(), id)
	if err != nil {
		code, msg := s.playlistReason(err)
		writeAPIError(w, code, msg)
		return
	}
	pages := func(ctx context.Context, offset int) ([]source.Track, int, bool, error) {
		return s.acct.PlaylistItems(ctx, pl.ID, offset)
	}
	s.startImport(w, pl.Name, pl.Tracks, pages, compact(body.Tags), p.UserID)
}

func (s *spotifyService) importAlbum(w http.ResponseWriter, r *http.Request, p auth.Principal, album string) {
	id, err := strconv.ParseInt(album, 10, 64)
	if err != nil || id <= 0 {
		writeAPIError(w, http.StatusBadRequest, "unknown album")
		return
	}
	hits, err := s.st.BrowseAlbumTracks(r.Context(), id, store.BrowseOpts{Sources: []string{spotify.ID}, Limit: 1})
	if err != nil {
		s.log.Error("album import lookup", "err", err)
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	if len(hits) == 0 {
		writeAPIError(w, http.StatusNotFound, "that album has no Spotify tracks")
		return
	}
	if s.held.Load() {
		writeAPIError(w, http.StatusConflict, "Spotify's link is changing; try again in a moment")
		return
	}
	switch st, err := s.acct.Status(r.Context()); {
	case err != nil:
		s.log.Error("spotify status", "err", err)
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	case !st.Linked:
		writeAPIError(w, http.StatusConflict, "link Spotify first")
		return
	case st.RelinkNeeded:
		writeAPIError(w, http.StatusConflict, "link Spotify again")
		return
	}
	al, err := s.acct.TrackAlbum(r.Context(), hits[0].SourceRef)
	if err != nil {
		code, msg := s.playlistReason(err)
		writeAPIError(w, code, msg)
		return
	}
	pages := func(ctx context.Context, offset int) ([]source.Track, int, bool, error) {
		tracks, skipped, more, err := s.acct.AlbumItems(ctx, al, offset)
		for i := range tracks {
			tracks[i].AlbumArtist = hits[0].ArtistName.String
		}
		return tracks, skipped, more, err
	}
	s.startImport(w, al.Name, al.Tracks, pages, nil, p.UserID)
}

func (s *spotifyService) startImport(w http.ResponseWriter, name string, total int, pages importPages, tags []string, by string) {
	job, started := s.imports.start(name, total, pages, tags, by)
	if !started {
		writeAPI(w, http.StatusConflict, map[string]any{"error": "an import is already running", "import": job})
		return
	}
	writeAPI(w, http.StatusAccepted, job)
}

func (s *spotifyService) serveImportStatus(w http.ResponseWriter, _ *http.Request, _ auth.Principal) {
	writeAPI(w, http.StatusOK, s.imports.status())
}

func (s *spotifyService) serveImportCancel(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	id, err := strconv.ParseInt(r.URL.Query().Get("id"), 10, 64)
	if err != nil || id <= 0 {
		writeAPIError(w, http.StatusBadRequest, "say which import to stop")
		return
	}
	if !s.imports.stopJob(id) {
		writeAPIError(w, http.StatusConflict, "that import isn't running")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (im *playlistImporter) status() importJSON {
	im.mu.Lock()
	defer im.mu.Unlock()
	j := im.job
	j.Tags = slices.Clone(j.Tags)
	return j
}

func (im *playlistImporter) start(name string, total int, pages importPages, tags []string, by string) (importJSON, bool) {
	im.mu.Lock()
	defer im.mu.Unlock()
	if im.job.State == importRunning {
		return im.job, false
	}
	ctx, cancel := context.WithCancel(context.Background())
	im.seq++
	im.job = importJSON{ID: im.seq, State: importRunning, Playlist: validUTF8(name), Tags: tags, Total: min(total, maxImportItems)}
	im.cancel, im.done = cancel, make(chan struct{})
	go im.run(ctx, pages, tags, by, im.done)
	return im.job, true
}

func (im *playlistImporter) stop() { im.stopJob(0) }

// stopJob cancels import id, or any for 0, and waits for it.
func (im *playlistImporter) stopJob(id int64) bool {
	im.mu.Lock()
	cancel, done := im.cancel, im.done
	running := cancel != nil && (id == 0 || id == im.job.ID)
	im.mu.Unlock()
	if running {
		cancel()
		<-done
	}
	return running
}

func (im *playlistImporter) wait() {
	im.mu.Lock()
	done := im.done
	im.mu.Unlock()
	if done != nil {
		<-done
	}
}

func (im *playlistImporter) update(fn func(j *importJSON)) {
	im.mu.Lock()
	defer im.mu.Unlock()
	fn(&im.job)
}

func (im *playlistImporter) run(ctx context.Context, pages importPages, tags []string, by string, done chan struct{}) {
	defer close(done)
	err := im.pages(ctx, pages, tags, by)
	im.update(func(j *importJSON) {
		im.cancel = nil
		switch {
		case err == nil:
			j.State = importDone
		case errors.Is(err, context.Canceled):
			j.State = importCancelled
		default:
			j.State = importFailed
			j.Error = importError(err)
		}
	})
	if err != nil && !errors.Is(err, context.Canceled) {
		im.log.Warn("spotify playlist import stopped", "err", err)
	}
}

func importError(err error) string {
	switch {
	case errors.Is(err, errImportStore):
		return "Saving the imported tracks failed; the tracks so far were kept"
	case errors.Is(err, spotify.ErrQuota):
		return "Spotify is resting for the rest of the hour; the tracks so far were kept"
	case errors.Is(err, spotify.ErrNotOwnPlaylist), errors.Is(err, spotify.ErrPlaylistUnavailable):
		return "Spotify stopped sharing this playlist"
	case errors.Is(err, spotify.ErrNotLinked), errors.Is(err, spotify.ErrRelink), errors.Is(err, spotify.ErrScope):
		return "Spotify needs linking again; the tracks so far were kept"
	}
	return "Spotify stopped answering; the tracks so far were kept"
}

func (im *playlistImporter) pages(ctx context.Context, pages importPages, tags []string, by string) error {
	seen := map[int64]bool{}
	for offset := 0; offset < maxImportItems; {
		tracks, skipped, more, err := pages(ctx, offset)
		if err != nil {
			return err
		}
		if err := ctx.Err(); err != nil {
			return err
		}
		ids := make([]int64, 0, len(tracks))
		for _, t := range tracks {
			tid, err := admitPending(ctx, im.st, t)
			if err != nil {
				return fmt.Errorf("%w: %w", errImportStore, err)
			}
			if !seen[tid] {
				seen[tid] = true
				ids = append(ids, tid)
			}
		}
		res, err := im.st.AdmitImported(ctx, ids, by, tags, im.now().UnixMilli())
		if err != nil {
			return fmt.Errorf("%w: %w", errImportStore, err)
		}
		n := len(tracks) + skipped
		im.update(func(j *importJSON) {
			j.Done += n
			j.Total = max(j.Total, j.Done)
			j.Added += res.Admitted
			j.Existing += len(ids) - res.Admitted
			j.Skipped += skipped + len(tracks) - len(ids)
			j.Untagged += res.Untagged
		})
		if len(ids) > 0 {
			im.notify()
		}
		if !more || n == 0 {
			return nil
		}
		offset += n
	}
	return nil
}

func (im *playlistImporter) notify() {
	if im.libraryChanged != nil {
		im.libraryChanged()
	}
	if im.listingsChanged != nil {
		im.listingsChanged()
	}
}
