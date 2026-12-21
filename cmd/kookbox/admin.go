package main

import (
	"context"
	"database/sql"
	"errors"
	"flag"
	"fmt"
	"io"
	"path/filepath"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/qrterm"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/seal"
	"github.com/jpmarr/kookbox/internal/store"
)

const adminUsage = "usage: kookbox admin link [--room slug] | kookbox admin genkey | kookbox admin backup [dest]"

func admin(ctx context.Context, args []string, out io.Writer, addr, dataDir string) error {
	if len(args) == 1 && args[0] == "genkey" {
		_, err := fmt.Fprintf(out, "KOOKBOX_SECRET_KEY=%s\n", seal.GenerateKey())
		return err
	}
	if len(args) >= 1 && len(args) <= 2 && args[0] == "backup" {
		return adminBackup(ctx, out, filepath.Join(dataDir, "kookbox.db"), dataDir, args[1:])
	}
	if len(args) == 0 || args[0] != "link" {
		return errors.New(adminUsage)
	}
	fs := flag.NewFlagSet("admin link", flag.ContinueOnError)
	fs.SetOutput(out)
	slug := fs.String("room", room.DefaultSlug, "room the owner link joins")
	if err := fs.Parse(args[1:]); err != nil {
		return err
	}
	if fs.NArg() > 0 {
		return errors.New(adminUsage)
	}
	opts, err := optionsFromEnv(addr)
	if err != nil {
		return err
	}
	savedHTTPSJoin(&opts, dataDir)
	path, err := adminLink(ctx, filepath.Join(dataDir, "kookbox.db"), *slug)
	if err != nil {
		return err
	}
	printLink(out, opts, path)
	return nil
}

func adminBackup(ctx context.Context, out io.Writer, path, dataDir string, args []string) (err error) {
	cfg, err := backupFromEnv(osEnv, dataDir)
	if err != nil {
		return err
	}
	dest := backupPath(cfg.dir, time.Now(), cfg.loc)
	if len(args) == 1 {
		dest = args[0]
	}
	st, err := store.OpenExisting(ctx, path)
	if err != nil {
		return err
	}
	defer func() { err = errors.Join(err, st.Close()) }()
	if err := st.Backup(ctx, dest); err != nil {
		return err
	}
	_, err = fmt.Fprintln(out, dest)
	return err
}

// adminLink issues a forced owner link path on an existing database, which may be in use by a running server.
func adminLink(ctx context.Context, path, slug string) (link string, err error) {
	st, err := store.OpenExisting(ctx, path)
	if err != nil {
		return "", err
	}
	defer func() { err = errors.Join(err, st.Close()) }()
	r, err := st.GetRoomBySlug(ctx, slug)
	if errors.Is(err, sql.ErrNoRows) {
		return "", fmt.Errorf("no room %q", slug)
	}
	if err != nil {
		return "", err
	}
	token, _, err := auth.IssueBootstrap(ctx, st, r.ID, true, time.Now())
	if err != nil {
		return "", err
	}
	return auth.JoinPath(token), nil
}

// ownerLinks returns the owner link for other devices and, when its host differs, the same link on this computer.
func ownerLinks(opts options, path string) (scan, here string) {
	scan = strings.TrimSuffix(opts.join(), "/") + path
	if here = strings.TrimSuffix(opts.publicURL, "/") + path; here == scan {
		here = ""
	}
	return scan, here
}

func printLink(w io.Writer, opts options, path string) {
	scan, here := ownerLinks(opts, path)
	_, _ = fmt.Fprintln(w, "\nScan within 30 minutes to become an owner (single use):")
	if err := qrterm.Render(w, scan); err != nil {
		_, _ = fmt.Fprintln(w, "(no QR code:", err, ")")
	}
	_, _ = fmt.Fprintf(w, "%s\n", scan)
	if here != "" {
		_, _ = fmt.Fprintf(w, "or on this computer: %s\n", here)
	}
	_, _ = fmt.Fprintln(w)
}
