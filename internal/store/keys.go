package store

import (
	"context"
	"database/sql"
	"strings"

	"golang.org/x/text/cases"
	"golang.org/x/text/unicode/norm"
)

var folder = cases.Fold()

// NameKey is the identity key for an artist name or album title: NFC, Unicode case-folded, whitespace collapsed.
func NameKey(s string) string {
	return strings.Join(strings.Fields(folder.String(norm.NFC.String(s))), " ")
}

// rekeyLibrary fills name_key/title_key with NameKey and merges rows whose keys now collide into the lowest id.
func rekeyLibrary(ctx context.Context, tx *sql.Tx) error {
	if err := rekey(ctx, tx, "SELECT id, name FROM artists ORDER BY id", "UPDATE artists SET name_key = ? WHERE id = ?"); err != nil {
		return err
	}
	if err := mergeDuplicates(ctx, tx,
		"SELECT id, name_key FROM artists ORDER BY id",
		[]string{"UPDATE albums SET artist_id = ? WHERE artist_id = ?", "UPDATE tracks SET artist_id = ? WHERE artist_id = ?"},
		"DELETE FROM artists WHERE id = ?"); err != nil {
		return err
	}
	if err := rekey(ctx, tx, "SELECT id, title FROM albums ORDER BY id", "UPDATE albums SET title_key = ? WHERE id = ?"); err != nil {
		return err
	}
	return mergeDuplicates(ctx, tx,
		"SELECT id, ifnull(artist_id, 0) || char(31) || title_key FROM albums ORDER BY id",
		[]string{"UPDATE tracks SET album_id = ? WHERE album_id = ?"},
		"DELETE FROM albums WHERE id = ?")
}

type idText struct {
	id   int64
	text string
}

func queryIDText(ctx context.Context, tx *sql.Tx, query string) ([]idText, error) {
	rows, err := tx.QueryContext(ctx, query)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []idText
	for rows.Next() {
		var r idText
		if err := rows.Scan(&r.id, &r.text); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func rekey(ctx context.Context, tx *sql.Tx, query, update string) error {
	rows, err := queryIDText(ctx, tx, query)
	if err != nil {
		return err
	}
	for _, r := range rows {
		if _, err := tx.ExecContext(ctx, update, NameKey(r.text), r.id); err != nil {
			return err
		}
	}
	return nil
}

func mergeDuplicates(ctx context.Context, tx *sql.Tx, query string, repoint []string, del string) error {
	rows, err := queryIDText(ctx, tx, query)
	if err != nil {
		return err
	}
	survivor := map[string]int64{}
	for _, r := range rows {
		keep, dup := survivor[r.text]
		if !dup {
			survivor[r.text] = r.id
			continue
		}
		for _, q := range repoint {
			if _, err := tx.ExecContext(ctx, q, keep, r.id); err != nil {
				return err
			}
		}
		if _, err := tx.ExecContext(ctx, del, r.id); err != nil {
			return err
		}
	}
	return nil
}
