package store

import (
	"context"
	"database/sql"
	"strings"

	"github.com/jpmarr/kookbox/internal/store/db"
)

// ImportResult counts what AdmitImported did to its tracks.
type ImportResult struct {
	// Admitted were pending and are now library tracks with filler on.
	Admitted int
	// Untagged couldn't take every tag without passing MaxTrackTags.
	Untagged int
}

// AdmitImported admits the pending tracks among ids with filler on, crediting by, and adds tags to all of them.
// Tracks already in the library keep their filler setting.
func (s *Store) AdmitImported(ctx context.Context, ids []int64, by string, tags []string, now int64) (ImportResult, error) {
	var res ImportResult
	if len(ids) == 0 {
		return res, nil
	}
	in := "(" + strings.TrimSuffix(strings.Repeat("?,", len(ids)), ",") + ")"
	args := make([]any, len(ids))
	for i, id := range ids {
		args[i] = id
	}
	err := s.tagTx(ctx, func(tx *sql.Tx, _ *db.Queries) error {
		r, err := tx.ExecContext(ctx, `UPDATE tracks SET admitted = 1, autoplay = 1, added_by = ?, added_at = ?
WHERE admitted = 0 AND id IN `+in, append([]any{sql.NullString{String: by, Valid: by != ""}, now}, args...)...)
		if err != nil {
			return err
		}
		n, err := r.RowsAffected()
		if err != nil {
			return err
		}
		res.Admitted = int(n)
		for _, name := range tags {
			if _, err := tx.ExecContext(ctx, `INSERT INTO tags (name, seasonal, created_at) VALUES (?, 0, ?) ON CONFLICT (name) DO NOTHING`,
				name, now); err != nil {
				return err
			}
			if _, err := tx.ExecContext(ctx, `INSERT OR IGNORE INTO track_tags (track_id, tag_id)
SELECT t.id, (SELECT id FROM tags WHERE name = ?) FROM tracks t
WHERE t.id IN `+in+` AND (SELECT count(*) FROM track_tags x WHERE x.track_id = t.id) < ?`,
				append(append([]any{name}, args...), MaxTrackTags)...); err != nil {
				return err
			}
		}
		if len(tags) == 0 {
			return nil
		}
		tin := "(" + strings.TrimSuffix(strings.Repeat("?,", len(tags)), ",") + ")"
		targs := make([]any, 0, len(args)+len(tags)+1)
		targs = append(targs, args...)
		for _, name := range tags {
			targs = append(targs, name)
		}
		targs = append(targs, len(tags))
		return tx.QueryRowContext(ctx, `SELECT count(*) FROM tracks t WHERE t.id IN `+in+` AND (SELECT count(*) FROM track_tags x
JOIN tags g ON g.id = x.tag_id WHERE x.track_id = t.id AND g.name IN `+tin+`) < ?`, targs...).Scan(&res.Untagged)
	})
	return res, err
}
