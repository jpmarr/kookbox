package mixer

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"os/exec"
	"strconv"
	"sync"
	"sync/atomic"
	"time"
)

const (
	mp3FrameBytes   = 960
	mp3FrameSamples = 1152
	stderrLimit     = 4 << 10
	encoderStartup  = 5 * time.Second
	outputTimeout   = 3 * time.Second
	healthyRun      = time.Minute
)

// Encoder turns PCM written to it into MP3 frames read from it: 320 kbps CBR, 48 kHz stereo, no bit reservoir.
type Encoder interface {
	io.Writer
	io.Reader
	Close() error
	// Delay is the number of priming frames before the first input sample appears in the output.
	Delay() int
}

// EncoderFactory starts an encoder. The mixer calls it again after a failure.
type EncoderFactory func(ctx context.Context) (Encoder, error)

// ErrEncoderUnavailable means no encoder is running, e.g. because ffmpeg is missing.
var ErrEncoderUnavailable = errors.New("mixer: encoder unavailable")

var (
	errEncoderStalled = errors.New("mixer: encoder stalled")
	errPCMGap         = errors.New("mixer: PCM dropped before the encoder")
)

// FFmpegEncoder encodes with ffmpeg's libmp3lame. An empty path means "ffmpeg" on PATH.
func FFmpegEncoder(path string) EncoderFactory {
	if path == "" {
		path = "ffmpeg"
	}
	return func(ctx context.Context) (Encoder, error) {
		bin, err := exec.LookPath(path)
		if err != nil {
			return nil, fmt.Errorf("%w: %w", ErrEncoderUnavailable, err)
		}
		ctx, cancel := context.WithCancel(ctx)
		cmd := exec.CommandContext(ctx, bin,
			"-nostdin", "-hide_banner", "-loglevel", "error",
			"-f", "s16le", "-ar", strconv.Itoa(SampleRate), "-ac", strconv.Itoa(channels), "-i", "pipe:0",
			"-c:a", "libmp3lame", "-b:a", "320k", "-reservoir", "0",
			"-f", "mp3", "-id3v2_version", "0", "-write_xing", "0", "-flush_packets", "1",
			"pipe:1")
		cmd.WaitDelay = 2 * time.Second
		stderr := &cappedBuffer{limit: stderrLimit}
		cmd.Stderr = stderr
		stdin, err := cmd.StdinPipe()
		if err != nil {
			cancel()
			return nil, err
		}
		stdout, err := cmd.StdoutPipe()
		if err != nil {
			cancel()
			return nil, err
		}
		if err := cmd.Start(); err != nil {
			cancel()
			return nil, err
		}
		return &ffmpegEncoder{cmd: cmd, stdin: stdin, stdout: stdout, stderr: stderr, cancel: cancel}, nil
	}
}

type ffmpegEncoder struct {
	cmd    *exec.Cmd
	stdin  io.WriteCloser
	stdout io.ReadCloser
	stderr *cappedBuffer
	cancel context.CancelFunc
	once   sync.Once
	err    error
}

func (e *ffmpegEncoder) Write(p []byte) (int, error) { return e.stdin.Write(p) }

func (e *ffmpegEncoder) Read(p []byte) (int, error) {
	n, err := e.stdout.Read(p)
	if errors.Is(err, io.EOF) {
		if werr := e.wait(); werr != nil {
			return n, fmt.Errorf("ffmpeg: %w: %s", werr, bytes.TrimSpace(e.stderr.Bytes()))
		}
	}
	return n, err
}

func (e *ffmpegEncoder) wait() error {
	e.once.Do(func() {
		e.err = e.cmd.Wait()
		e.cancel()
	})
	return e.err
}

func (e *ffmpegEncoder) Close() error {
	e.cancel()
	_ = e.wait()
	return nil
}

// Delay is libmp3lame's priming at 48 kHz, measured by TestFFmpegEncoderDelay.
func (e *ffmpegEncoder) Delay() int { return 1105 }

type cappedBuffer struct {
	mu    sync.Mutex
	buf   bytes.Buffer
	limit int
}

func (c *cappedBuffer) Write(p []byte) (int, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if room := c.limit - c.buf.Len(); room > 0 {
		c.buf.Write(p[:min(len(p), room)])
	}
	return len(p), nil
}

func (c *cappedBuffer) Bytes() []byte {
	c.mu.Lock()
	defer c.mu.Unlock()
	return bytes.Clone(c.buf.Bytes())
}

func validFrame(b []byte) bool {
	return len(b) >= 4 && b[0] == 0xFF && b[1]&0xFE == 0xFA &&
		b[2]>>4 == 0xE && (b[2]>>2)&3 == 1 && b[2]&2 == 0
}

func (m *Mixer) superviseEncoder(ctx context.Context) {
	if m.cfg.Encoder == nil {
		m.setEncoderErr(ErrEncoderUnavailable)
		m.discardPCM(ctx, -1)
		return
	}
	failures := 0
	for ctx.Err() == nil {
		enc, err := m.cfg.Encoder(ctx)
		if err == nil {
			m.setEncoderErr(nil)
			began := time.Now()
			err = m.runEncoder(ctx, enc, failures > 0)
			m.fan.reset()
			if ctx.Err() != nil {
				return
			}
			m.stats.restarts.Add(1)
			if time.Since(began) > healthyRun {
				failures = 0
			}
		}
		failures++
		m.setEncoderErr(fmt.Errorf("%w: %w", ErrEncoderUnavailable, err))
		if failures == 1 || failures%60 == 0 {
			m.log.Error("mixer: encoder failed; restarting", "err", err, "failures", failures)
		}
		m.discardPCM(ctx, min(time.Duration(failures)*250*time.Millisecond, 5*time.Second))
	}
}

func (m *Mixer) setEncoderErr(err error) {
	if err == nil {
		m.stats.encErr.Store(nil)
		return
	}
	m.stats.encErr.Store(&err)
}

// EncoderErr reports why the encoder is not running, or nil while it is.
func (m *Mixer) EncoderErr() error {
	if p := m.stats.encErr.Load(); p != nil {
		return *p
	}
	return nil
}

func (m *Mixer) discardPCM(ctx context.Context, d time.Duration) {
	var timeout <-chan time.Time
	if d >= 0 {
		t := time.NewTimer(d)
		defer t.Stop()
		timeout = t.C
	}
	for {
		select {
		case <-ctx.Done():
			return
		case <-timeout:
			return
		case <-m.pcm:
		case <-m.stall:
		}
	}
}

func (m *Mixer) runEncoder(ctx context.Context, enc Encoder, recovering bool) error {
	ectx, cancel := context.WithCancel(ctx)
	defer cancel()
	for (recovering || len(m.stall) > 0) && len(m.pcm) > 0 {
		<-m.pcm
	}
	for len(m.stall) > 0 {
		<-m.stall
	}
	run := &encoderRun{enc: enc, origin: time.Now(), started: make(chan struct{}), errc: make(chan error, 2)}
	run.lastOutput.Store(int64(encoderStartup))
	var wg sync.WaitGroup
	wg.Go(func() { run.write(ectx, m.pcm) })
	wg.Go(func() { run.read(ectx, m.fan) })
	watchdog := time.NewTicker(time.Second)
	defer watchdog.Stop()
	var err error
wait:
	for {
		select {
		case <-ctx.Done():
			break wait
		case err = <-run.errc:
			break wait
		case <-m.stall:
			err = errEncoderStalled
			break wait
		case <-watchdog.C:
			if run.silentFor() > outputTimeout {
				err = errEncoderStalled
				break wait
			}
		}
	}
	cancel()
	_ = enc.Close()
	wg.Wait()
	return err
}

type encoderRun struct {
	enc        Encoder
	origin     time.Time
	base       atomic.Int64
	lastOutput atomic.Int64
	started    chan struct{}
	errc       chan error
}

func (r *encoderRun) silentFor() time.Duration {
	return time.Since(r.origin) - time.Duration(r.lastOutput.Load())
}

func (r *encoderRun) write(ctx context.Context, pcm <-chan pcmBlock) {
	var want StreamPos
	for first := true; ; first = false {
		var b pcmBlock
		select {
		case <-ctx.Done():
			return
		case b = <-pcm:
		}
		if first {
			r.base.Store(int64(b.pos))
			close(r.started)
		} else if b.pos != want {
			r.errc <- errPCMGap
			return
		}
		want = b.pos + blockFrames
		if _, err := r.enc.Write(b.data); err != nil {
			r.errc <- err
			return
		}
	}
}

func (r *encoderRun) read(ctx context.Context, fan *fanout) {
	select {
	case <-ctx.Done():
		return
	case <-r.started:
	}
	delay := StreamPos(r.enc.Delay())
	for k := StreamPos(0); ; k++ {
		buf := make([]byte, mp3FrameBytes)
		if _, err := io.ReadFull(r.enc, buf); err != nil {
			r.errc <- err
			return
		}
		if !validFrame(buf) {
			r.errc <- fmt.Errorf("mixer: unexpected encoder output % x", buf[:4])
			return
		}
		r.lastOutput.Store(int64(time.Since(r.origin)))
		fan.publish(frame{data: buf, pos: StreamPos(r.base.Load()) + k*mp3FrameSamples - delay})
	}
}
