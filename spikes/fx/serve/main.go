package main

import (
	"flag"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"time"
)

var unsafeLabel = regexp.MustCompile(`[^a-zA-Z0-9_-]+`)

func main() {
	dir := flag.String("dir", "../app/build/web", "built Flutter web app")
	results := flag.String("results", "../results", "where POSTed benchmark JSON is written")
	addr := flag.String("addr", ":8642", "listen address")
	coi := flag.Bool("coi", true, "send COOP/COEP so the page is cross-origin isolated")
	flag.Parse()

	files := http.FileServer(http.Dir(*dir))
	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		h := w.Header()
		if *coi {
			h.Set("Cross-Origin-Opener-Policy", "same-origin")
			h.Set("Cross-Origin-Embedder-Policy", "require-corp")
			h.Set("Cross-Origin-Resource-Policy", "same-origin")
		}
		h.Set("Cache-Control", "no-store")
		if r.Method == http.MethodPost && r.URL.Path == "/results" {
			saveResults(w, r, *results)
			return
		}
		files.ServeHTTP(w, r)
	})
	log.Printf("serving %s on %s (coi=%v)", *dir, *addr, *coi)
	log.Fatal(http.ListenAndServe(*addr, nil))
}

func saveResults(w http.ResponseWriter, r *http.Request, dir string) {
	body, err := io.ReadAll(io.LimitReader(r.Body, 4<<20))
	if err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	label := unsafeLabel.ReplaceAllString(r.URL.Query().Get("label"), "_")
	name := fmt.Sprintf("%s-%s.json", time.Now().Format("20060102-150405"), label)
	if err := os.WriteFile(filepath.Join(dir, name), body, 0o644); err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	log.Printf("saved %s", name)
}
