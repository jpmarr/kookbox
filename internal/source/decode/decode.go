// Package decode turns any audio ffmpeg can read into source.PCM via an ffmpeg subprocess.
package decode

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os/exec"
	"strconv"
	"sync"
	"syscall"
	"time"

	"github.com/jpmarr/kookbox/internal/procio"
	"github.com/jpmarr/kookbox/internal/source"
)

// Input is what ffmpeg reads: a file path, a stream piped to its stdin, or a capture device read with the
// demuxer DeviceFormat (e.g. avfoundation, pulse, dshow).
// Formats, when set, restricts ffmpeg to those demuxers and to the input's own protocol.
type Input struct {
	Path         string
	Stream       io.ReadCloser
	Device       string
	DeviceFormat string
	Formats      string
}

// Decoder is a running ffmpeg producing PCM on Read. Close kills and reaps it.
type Decoder struct {
	cmd    *exec.Cmd
	stdout io.ReadCloser
	stderr *procio.CappedBuffer
	cancel context.CancelFunc
	stream io.ReadCloser

	once      sync.Once
	closeOnce sync.Once
	waitErr   error
	copied    chan struct{}
	copyErr   error
	closed    bool
}

// Start runs ffmpeg on in, beginning offset into the audio. It takes ownership of in.Stream.
func Start(ctx context.Context, ffmpeg string, in Input, offset time.Duration) (*Decoder, error) {
	if n := btoi(in.Path != "") + btoi(in.Stream != nil) + btoi(in.Device != ""); n != 1 {
		return nil, errors.New("decode: want exactly one of Path, Stream or Device")
	}
	if (in.Device == "") != (in.DeviceFormat == "") {
		return nil, errors.New("decode: a Device needs a DeviceFormat")
	}
	ctx, cancel := context.WithCancel(ctx)
	cmd := exec.CommandContext(ctx, ffmpeg, args(in, offset)...)
	cmd.WaitDelay = 2 * time.Second
	stderr := procio.NewStderr()
	cmd.Stderr = stderr
	d := &Decoder{cmd: cmd, stderr: stderr, cancel: cancel, stream: in.Stream}
	fail := func(err error) (*Decoder, error) {
		cancel()
		if in.Stream != nil {
			_ = in.Stream.Close()
		}
		return nil, err
	}
	var stdin io.WriteCloser
	if in.Stream != nil {
		var err error
		if stdin, err = cmd.StdinPipe(); err != nil {
			return fail(err)
		}
	}
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return fail(err)
	}
	d.stdout = stdout
	if err := cmd.Start(); err != nil {
		return fail(err)
	}
	if stdin != nil {
		d.copied = make(chan struct{})
		go d.feed(stdin)
	}
	context.AfterFunc(ctx, func() { _ = d.wait() })
	return d, nil
}

func args(in Input, offset time.Duration) []string {
	a := []string{"-nostdin", "-hide_banner", "-loglevel", "error"}
	var seek []string
	if offset > 0 {
		seek = []string{"-ss", strconv.FormatFloat(offset.Seconds(), 'f', 3, 64)}
	}
	if in.Formats != "" {
		proto := "file"
		if in.Stream != nil {
			proto = "pipe"
		}
		a = append(a, "-protocol_whitelist", proto, "-format_whitelist", in.Formats)
	}
	switch {
	case in.Device != "":
		if in.DeviceFormat == "dshow" {
			a = append(a, "-audio_buffer_size", "50")
		}
		a = append(a, "-f", in.DeviceFormat, "-i", in.Device)
	case in.Stream != nil:
		// Input-side seeking on a pipe lands short; seeking on the output decodes and discards exactly.
		a = append(a, "-i", "pipe:0")
		a = append(a, seek...)
	default:
		a = append(a, seek...)
		a = append(a, "-i", "file:"+in.Path)
	}
	return append(a, "-map", "0:a:0", "-vn",
		"-f", "s16le", "-acodec", "pcm_s16le",
		"-ac", strconv.Itoa(source.PCM.Channels), "-ar", strconv.Itoa(source.PCM.SampleRate),
		"pipe:1")
}

func (d *Decoder) feed(stdin io.WriteCloser) {
	defer close(d.copied)
	src := &readErr{r: d.stream}
	_, err := io.Copy(stdin, src)
	switch {
	case src.err != nil:
		d.copyErr = src.err
	case err != nil && !errors.Is(err, syscall.EPIPE) && !errors.Is(err, io.ErrClosedPipe):
		d.copyErr = err
	}
	_ = stdin.Close()
}

type readErr struct {
	r   io.Reader
	err error
}

func (r *readErr) Read(p []byte) (int, error) {
	n, err := r.r.Read(p)
	if err != nil && !errors.Is(err, io.EOF) {
		r.err = err
	}
	return n, err
}

func (d *Decoder) wait() error {
	d.once.Do(func() {
		d.waitErr = d.cmd.Wait()
		d.cancel()
		if d.stream != nil {
			d.closeStream()
			<-d.copied
		}
	})
	return d.waitErr
}

func (d *Decoder) closeStream() { d.closeOnce.Do(func() { _ = d.stream.Close() }) }

// Read returns io.EOF only when the input was read in full and ffmpeg exited cleanly.
func (d *Decoder) Read(p []byte) (int, error) {
	n, err := d.stdout.Read(p)
	if errors.Is(err, io.EOF) {
		werr := d.wait()
		if d.copyErr != nil {
			return n, fmt.Errorf("decode input: %w", d.copyErr)
		}
		if werr != nil {
			return n, fmt.Errorf("ffmpeg: %w: %s", werr, d.stderr.Text())
		}
	}
	return n, err
}

// Close stops reading the input, kills ffmpeg and waits for it.
func (d *Decoder) Close() error {
	if d.closed {
		return nil
	}
	d.closed = true
	if d.stream != nil {
		d.closeStream()
	}
	d.cancel()
	_ = d.wait()
	return nil
}

// PID is ffmpeg's process id.
func (d *Decoder) PID() int { return d.cmd.Process.Pid }

// Reaped reports whether ffmpeg has been waited for.
func (d *Decoder) Reaped() bool { return d.cmd.ProcessState != nil }

func btoi(b bool) int {
	if b {
		return 1
	}
	return 0
}
