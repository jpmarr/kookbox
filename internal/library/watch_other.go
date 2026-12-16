//go:build !linux

package library

import (
	"log/slog"
	"time"
)

// defaultWatcher polls: kqueue (macOS/BSD) needs an open descriptor per watched file.
func defaultWatcher(interval time.Duration, _ *slog.Logger) watcher {
	return pollWatcher{interval: interval}
}
