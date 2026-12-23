package coreaudio

import (
	"bytes"
	"fmt"
	"sync"
	"unsafe"

	"github.com/ebitengine/purego"
)

const (
	systemObject      = 1
	flagSignedInteger = 1 << 2
	flagPacked        = 1 << 3
	encodingUTF8      = 0x08000100
)

// streamFormat is AudioStreamBasicDescription.
type streamFormat struct {
	sampleRate      float64
	formatID        uint32
	formatFlags     uint32
	bytesPerPacket  uint32
	framesPerPacket uint32
	bytesPerFrame   uint32
	channels        uint32
	bitsPerChannel  uint32
	_               uint32
}

// propertyAddress is AudioObjectPropertyAddress.
type propertyAddress struct {
	selector uint32
	scope    uint32
	_        uint32
}

// queueBuffer is the leading part of AudioQueueBuffer.
type queueBuffer struct {
	_    uint32
	data unsafe.Pointer
	size uint32
}

type device struct {
	id   uint32
	name string
}

type library struct {
	propertySize     func(object uint32, addr *propertyAddress, qualifierSize uint32, qualifier uintptr, size *uint32) int32
	property         func(object uint32, addr *propertyAddress, qualifierSize uint32, qualifier uintptr, size *uint32, out unsafe.Pointer) int32
	queueNewInput    func(format *streamFormat, callback, userData, runLoop, mode uintptr, flags uint32, queue *uintptr) int32
	queueSetProperty func(queue uintptr, id uint32, data unsafe.Pointer, size uint32) int32
	queueAllocate    func(queue uintptr, size uint32, buffer **queueBuffer) int32
	queueEnqueue     func(queue uintptr, buffer *queueBuffer, packets uint32, descriptions uintptr) int32
	queueStart       func(queue, startTime uintptr) int32
	queueDispose     func(queue uintptr, immediate bool) int32
	stringBytes      func(str uintptr, buf *byte, size int, encoding uint32) bool
	release          func(ref uintptr)
	onBuffer         uintptr
}

var load = sync.OnceValues(func() (*library, error) {
	lib := &library{}
	for _, f := range []struct {
		framework string
		symbols   map[string]any
	}{
		{"CoreAudio", map[string]any{
			"AudioObjectGetPropertyDataSize": &lib.propertySize,
			"AudioObjectGetPropertyData":     &lib.property,
		}},
		{"AudioToolbox", map[string]any{
			"AudioQueueNewInput":       &lib.queueNewInput,
			"AudioQueueSetProperty":    &lib.queueSetProperty,
			"AudioQueueAllocateBuffer": &lib.queueAllocate,
			"AudioQueueEnqueueBuffer":  &lib.queueEnqueue,
			"AudioQueueStart":          &lib.queueStart,
			"AudioQueueDispose":        &lib.queueDispose,
		}},
		{"CoreFoundation", map[string]any{
			"CFStringGetCString": &lib.stringBytes,
			"CFRelease":          &lib.release,
		}},
	} {
		h, err := purego.Dlopen("/System/Library/Frameworks/"+f.framework+".framework/"+f.framework, purego.RTLD_NOW|purego.RTLD_GLOBAL)
		if err != nil {
			return nil, fmt.Errorf("coreaudio: %w", err)
		}
		for name, fn := range f.symbols {
			purego.RegisterLibFunc(fn, h, name)
		}
	}
	// purego never frees callbacks, so every capture shares this one.
	lib.onBuffer = purego.NewCallback(func(handle, queue uintptr, b *queueBuffer, _ uintptr, _ uint32, _ uintptr) {
		c, ok := captures.Load(handle)
		if !ok {
			return
		}
		c.(*capture).deliver(unsafe.Slice((*byte)(b.data), b.size))
		lib.queueEnqueue(queue, b, 0, 0)
	})
	return lib, nil
})

func (l *library) inputs() ([]device, error) {
	addr := propertyAddress{selector: fourCC("dev#"), scope: fourCC("glob")}
	var size uint32
	if err := check("list devices", l.propertySize(systemObject, &addr, 0, 0, &size)); err != nil {
		return nil, err
	}
	if size == 0 {
		return nil, nil
	}
	ids := make([]uint32, size/4)
	if err := check("list devices", l.property(systemObject, &addr, 0, 0, &size, unsafe.Pointer(&ids[0]))); err != nil {
		return nil, err
	}
	var out []device
	for _, id := range ids[:size/4] {
		streams := propertyAddress{selector: fourCC("stm#"), scope: fourCC("inpt")}
		var n uint32
		if l.propertySize(id, &streams, 0, 0, &n) != 0 || n == 0 {
			continue
		}
		ref, err := l.stringProperty(id, "lnam")
		if err != nil {
			continue
		}
		out = append(out, device{id: id, name: l.goString(ref)})
		l.release(ref)
	}
	return out, nil
}

// stringProperty returns a CFString the caller must release.
func (l *library) stringProperty(id uint32, selector string) (uintptr, error) {
	addr := propertyAddress{selector: fourCC(selector), scope: fourCC("glob")}
	var ref uintptr
	size := uint32(unsafe.Sizeof(ref))
	if err := check("read device "+selector, l.property(id, &addr, 0, 0, &size, unsafe.Pointer(&ref))); err != nil {
		return 0, err
	}
	if ref == 0 {
		return 0, fmt.Errorf("coreaudio: device %d has no %s", id, selector)
	}
	return ref, nil
}

func (l *library) goString(ref uintptr) string {
	buf := make([]byte, 1024)
	if !l.stringBytes(ref, &buf[0], len(buf), encodingUTF8) {
		return ""
	}
	s, _, _ := bytes.Cut(buf, []byte{0})
	return string(s)
}

func fourCC(s string) uint32 {
	return uint32(s[0])<<24 | uint32(s[1])<<16 | uint32(s[2])<<8 | uint32(s[3])
}

func check(op string, status int32) error {
	if status != 0 {
		return fmt.Errorf("coreaudio: %s: OSStatus %d", op, status)
	}
	return nil
}
