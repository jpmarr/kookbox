package protocol

import (
	"testing"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

func TestCheck(t *testing.T) {
	tests := []struct {
		name       string
		protocol   uint32
		wantReload bool
	}{
		{"matching", Version, false},
		{"newer client", Version + 1, true},
		{"missing", 0, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := Check(&kookboxv1.Envelope{Protocol: tt.protocol})
			if !tt.wantReload {
				if got != nil {
					t.Fatalf("Check() = %v, want nil", got)
				}
				return
			}
			if got.GetProtocol() != Version {
				t.Errorf("protocol = %d, want %d", got.GetProtocol(), Version)
			}
			ev := got.GetEvent()
			if ev.GetRoomId() != "" || ev.GetSeq() != 0 {
				t.Errorf("reload must be connection-scoped, got room %q seq %d", ev.GetRoomId(), ev.GetSeq())
			}
			if ev.GetReload().GetServerProtocol() != Version {
				t.Errorf("server_protocol = %d, want %d", ev.GetReload().GetServerProtocol(), Version)
			}
		})
	}
}

func TestCheckNil(t *testing.T) {
	if Check(nil) == nil {
		t.Fatal("Check(nil) must ask for a reload")
	}
}
