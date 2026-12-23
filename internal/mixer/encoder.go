package mixer

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"os/exec"
	"strconv"
	"sync"
	"sync/atomic"
	"time"

	"github.com/jpmarr/kookbox/internal/procio"
)

const (
	mp3FrameBytes   = 960
	mp3FrameSamples = 1152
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
		stderr := procio.NewStderr()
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
	stderr *procio.CappedBuffer
	cancel context.CancelFunc
	once   sync.Once
	err    error
}

func (e *ffmpegEncoder) Write(p []byte) (int, error) { return e.stdin.Write(p) }

func (e *ffmpegEncoder) Read(p []byte) (int, error) {
	n, err := e.stdout.Read(p)
	if errors.Is(err, io.EOF) {
		if werr := e.wait(); werr != nil {
			return n, fmt.Errorf("ffmpeg: %w: %s", werr, e.stderr.Text())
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

func validFrame(b []byte) bool {
	return len(b) >= 4 && b[0] == 0xFF && b[1]&0xFE == 0xFA &&
		b[2]>>4 == 0xE && (b[2]>>2)&3 == 1 && b[2]&2 == 0
}

// mp3Output encodes paced PCM and fans the MP3 out to its listeners.
type mp3Output struct {
	encoder   EncoderFactory
	log       *slog.Logger
	pcm       chan PCMBlock
	stall     chan struct{}
	fan       *fanout
	restarts  atomic.Int64
	overflows atomic.Int64
	encErr    atomic.Pointer[error]
}

func newMP3Output(encoder EncoderFactory, log *slog.Logger) *mp3Output {
	return &mp3Output{encoder: encoder, log: log, pcm: make(chan PCMBlock, 50), stall: make(chan struct{}, 1), fan: newFanout()}
}

// EncoderErr reports why the room stream's encoder is not running, or nil while it is.
func (m *Mixer) EncoderErr() error { return m.out.err() }

func (m *Mixer) closeStreams() {
	m.out.fan.close()
	m.full.fan.close()
}

func (o *mp3Output) send(b PCMBlock) {
	select {
	case o.pcm <- b:
	default:
		o.overflows.Add(1)
		select {
		case o.stall <- struct{}{}:
		default:
		}
	}
}

func (o *mp3Output) supervise(ctx context.Context) {
	if o.encoder == nil {
		o.setErr(ErrEncoderUnavailable)
		o.discard(ctx, -1)
		return
	}
	failures := 0
	for ctx.Err() == nil {
		enc, err := o.encoder(ctx)
		if err == nil {
			o.setErr(nil)
			began := time.Now()
			err = o.run(ctx, enc, failures > 0)
			o.fan.reset()
			if ctx.Err() != nil {
				return
			}
			o.restarts.Add(1)
			if time.Since(began) > healthyRun {
				failures = 0
			}
		}
		failures++
		o.setErr(fmt.Errorf("%w: %w", ErrEncoderUnavailable, err))
		if failures == 1 || failures%60 == 0 {
			o.log.Error("mixer: encoder failed; restarting", "err", err, "failures", failures)
		}
		o.discard(ctx, min(time.Duration(failures)*250*time.Millisecond, 5*time.Second))
	}
}

func (o *mp3Output) setErr(err error) {
	if err == nil {
		o.encErr.Store(nil)
		return
	}
	o.encErr.Store(&err)
}

func (o *mp3Output) err() error {
	if p := o.encErr.Load(); p != nil {
		return *p
	}
	return nil
}

func (o *mp3Output) discard(ctx context.Context, d time.Duration) {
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
		case <-o.pcm:
		case <-o.stall:
		}
	}
}

func (o *mp3Output) run(ctx context.Context, enc Encoder, recovering bool) error {
	ectx, cancel := context.WithCancel(ctx)
	defer cancel()
	for (recovering || len(o.stall) > 0) && len(o.pcm) > 0 {
		<-o.pcm
	}
	for len(o.stall) > 0 {
		<-o.stall
	}
	run := &encoderRun{enc: enc, origin: time.Now(), started: make(chan struct{}), errc: make(chan error, 2)}
	run.lastOutput.Store(int64(encoderStartup))
	var wg sync.WaitGroup
	wg.Go(func() { run.write(ectx, o.pcm) })
	wg.Go(func() { run.read(ectx, o.fan) })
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
		case <-o.stall:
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

func (r *encoderRun) write(ctx context.Context, pcm <-chan PCMBlock) {
	var want StreamPos
	for first := true; ; first = false {
		var b PCMBlock
		select {
		case <-ctx.Done():
			return
		case b = <-pcm:
		}
		if first {
			r.base.Store(int64(b.Pos))
			close(r.started)
		} else if b.Pos != want {
			r.errc <- errPCMGap
			return
		}
		want = b.Pos + blockFrames
		if _, err := r.enc.Write(b.Data); err != nil {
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
