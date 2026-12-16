//go:build !linux

package library

import (
	"log/slog"
	"time"
)

func defaultWatcher(interval time.Duration, _ *slog.Logger) watcher {
	return pollWatcher{interval: interval}
}
