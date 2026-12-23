package coreaudio

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"
	"unsafe"

	"github.com/jpmarr/kookbox/internal/source"
)

const (
	bytesPerSample = 2
	bufferCount    = 8
	pendingBuffers = 50
	stallTimeout   = 2 * time.Second
)

var (
	captures   sync.Map
	lastHandle atomic.Uintptr
)

type capture struct {
	handle uintptr
	queue  uintptr
	chunks chan []byte
	rest   []byte
	stall  time.Duration
	closed chan struct{}
	once   sync.Once
}

func newCapture(stall time.Duration) *capture {
	return &capture{
		handle: lastHandle.Add(1),
		chunks: make(chan []byte, pendingBuffers),
		stall:  stall,
		closed: make(chan struct{}),
	}
}

// Open starts capturing from the input device called name, or failing that the first whose name starts with it.
func Open(name string) (io.ReadCloser, error) {
	lib, err := load()
	if err != nil {
		return nil, err
	}
	inputs, err := lib.inputs()
	if err != nil {
		return nil, err
	}
	in, err := pick(inputs, name)
	if err != nil {
		return nil, err
	}
	c := newCapture(stallTimeout)
	captures.Store(c.handle, c)
	if err := c.start(lib, in.id); err != nil {
		_ = c.Close()
		return nil, err
	}
	return c, nil
}

func pick(inputs []device, name string) (device, error) {
	i := slices.IndexFunc(inputs, func(d device) bool { return d.name == name })
	if i < 0 && name != "" {
		i = slices.IndexFunc(inputs, func(d device) bool { return strings.HasPrefix(d.name, name) })
	}
	if i < 0 {
		names := make([]string, len(inputs))
		for i, d := range inputs {
			names[i] = d.name
		}
		return device{}, fmt.Errorf("coreaudio: no audio input named %q; available: %s", name, strings.Join(names, ", "))
	}
	return inputs[i], nil
}

func (c *capture) start(lib *library, id uint32) error {
	frame := uint32(source.PCM.Channels * bytesPerSample)
	format := streamFormat{
		sampleRate:      float64(source.PCM.SampleRate),
		formatID:        fourCC("lpcm"),
		formatFlags:     flagSignedInteger | flagPacked,
		bytesPerPacket:  frame,
		framesPerPacket: 1,
		bytesPerFrame:   frame,
		channels:        uint32(source.PCM.Channels),
		bitsPerChannel:  bytesPerSample * 8,
	}
	if err := check("AudioQueueNewInput", lib.queueNewInput(&format, lib.onBuffer, c.handle, 0, 0, 0, &c.queue)); err != nil {
		return err
	}
	uid, err := lib.stringProperty(id, "uid ")
	if err != nil {
		return err
	}
	defer lib.release(uid)
	if err := check("select device", lib.queueSetProperty(c.queue, fourCC("aqcd"), unsafe.Pointer(&uid), uint32(unsafe.Sizeof(uid)))); err != nil {
		return err
	}
	size := frame * uint32(source.PCM.SampleRate/50)
	for range bufferCount {
		var b *queueBuffer
		if err := check("AudioQueueAllocateBuffer", lib.queueAllocate(c.queue, size, &b)); err != nil {
			return err
		}
		if err := check("AudioQueueEnqueueBuffer", lib.queueEnqueue(c.queue, b, 0, 0)); err != nil {
			return err
		}
	}
	return check("AudioQueueStart", lib.queueStart(c.queue, 0))
}

func (c *capture) deliver(p []byte) {
	if len(p) == 0 {
		return
	}
	select {
	case c.chunks <- bytes.Clone(p):
	default:
	}
}

func (c *capture) Read(p []byte) (int, error) {
	if len(c.rest) == 0 {
		stalled := time.NewTimer(c.stall)
		defer stalled.Stop()
		select {
		case <-c.closed:
			return 0, io.ErrClosedPipe
		case c.rest = <-c.chunks:
		case <-stalled.C:
			return 0, errors.New("coreaudio: the input stopped delivering audio")
		}
	}
	n := copy(p, c.rest)
	c.rest = c.rest[n:]
	return n, nil
}

func (c *capture) Close() error {
	c.once.Do(func() {
		close(c.closed)
		captures.Delete(c.handle)
		if c.queue != 0 {
			if lib, err := load(); err == nil {
				lib.queueDispose(c.queue, true)
			}
		}
	})
	return nil
}
