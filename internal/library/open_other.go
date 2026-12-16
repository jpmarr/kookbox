//go:build !unix

package library

import "os"

func openNonblocking(path string) (*os.File, error) { return os.Open(path) }
