package coreaudio

import (
	"errors"
	"io"
	"strings"
	"testing"
	"time"
)

func TestPickPrefersTheExactName(t *testing.T) {
	inputs := []device{{1, "BlackHole 2ch Extra"}, {2, "BlackHole 2ch"}, {3, "Microphone"}}
	for name, want := range map[string]uint32{"BlackHole 2ch": 2, "BlackHole": 1, "Micro": 3} {
		if got, err := pick(inputs, name); err != nil || got.id != want {
			t.Errorf("%q: got %+v %v, want id %d", name, got, err, want)
		}
	}
	for _, name := range []string{"", "1"} {
		if _, err := pick(inputs, name); err == nil || !strings.Contains(err.Error(), "BlackHole 2ch, Microphone") {
			t.Errorf("%q: want an error listing the inputs, got %v", name, err)
		}
	}
}

func TestOpenUnknownInput(t *testing.T) {
	if _, err := Open("no such kookbox input"); err == nil || !strings.Contains(err.Error(), "no audio input named") {
		t.Fatalf("got %v", err)
	}
}

func TestReadReturnsBuffersInOrder(t *testing.T) {
	c := newCapture(time.Second)
	shared := []byte("abcd")
	c.deliver(shared)
	copy(shared, "efgh")
	c.deliver(shared)
	got := make([]byte, 8)
	if _, err := io.ReadFull(io.MultiReader(io.LimitReader(c, 3), c), got); err != nil {
		t.Fatal(err)
	}
	if string(got) != "abcdefgh" {
		t.Fatalf("got %q", got)
	}
}

func TestReadFailsWhenTheInputStalls(t *testing.T) {
	if _, err := newCapture(time.Millisecond).Read(make([]byte, 4)); err == nil {
		t.Fatal("want an error")
	}
}

func TestCloseUnblocksRead(t *testing.T) {
	c := newCapture(time.Minute)
	time.AfterFunc(10*time.Millisecond, func() { _ = c.Close() })
	if _, err := c.Read(make([]byte, 4)); !errors.Is(err, io.ErrClosedPipe) {
		t.Fatalf("got %v", err)
	}
	if err := c.Close(); err != nil {
		t.Fatal(err)
	}
}
