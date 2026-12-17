package mixer

import "sync"

const (
	// BlockFrames is the number of frames in each PCMBlock.
	BlockFrames = blockFrames

	tapBuffer      = 50
	maxSubscribers = 8
)

// PCMBlock is one paced block of the room stream: BlockFrames frames of s16le stereo at SampleRate, starting at Pos.
// Data is shared between subscribers and must not be modified.
type PCMBlock struct {
	Pos  StreamPos
	Data []byte
}

type pcmTap struct {
	mu     sync.Mutex
	subs   map[chan PCMBlock]struct{}
	closed bool
}

// SubscribePCM returns the room stream's PCM from the next block on. The channel is closed when cancel is called,
// when the mixer stops, or when the subscriber falls a second behind; it is returned closed if the subscriber limit is reached.
func (m *Mixer) SubscribePCM() (blocks <-chan PCMBlock, cancel func()) {
	return m.tap.subscribe()
}

func (t *pcmTap) subscribe() (<-chan PCMBlock, func()) {
	t.mu.Lock()
	defer t.mu.Unlock()
	ch := make(chan PCMBlock, tapBuffer)
	if t.closed || len(t.subs) >= maxSubscribers {
		close(ch)
		return ch, func() {}
	}
	if t.subs == nil {
		t.subs = map[chan PCMBlock]struct{}{}
	}
	t.subs[ch] = struct{}{}
	return ch, func() { t.unsubscribe(ch) }
}

func (t *pcmTap) unsubscribe(ch chan PCMBlock) {
	t.mu.Lock()
	defer t.mu.Unlock()
	if _, ok := t.subs[ch]; ok {
		delete(t.subs, ch)
		close(ch)
	}
}

func (t *pcmTap) publish(b PCMBlock) (dropped int) {
	t.mu.Lock()
	defer t.mu.Unlock()
	for ch := range t.subs {
		select {
		case ch <- b:
		default:
			delete(t.subs, ch)
			close(ch)
			dropped++
		}
	}
	return dropped
}

func (t *pcmTap) close() {
	t.mu.Lock()
	defer t.mu.Unlock()
	t.closed = true
	for ch := range t.subs {
		delete(t.subs, ch)
		close(ch)
	}
}
