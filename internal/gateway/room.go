package gateway

import (
	"context"
	"errors"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

// ErrNoRoom is returned by Hub.Room for an unknown room id.
var ErrNoRoom = errors.New("gateway: no such room")

// Hub finds rooms by id.
type Hub interface {
	Room(id string) (Room, error)
}

// Room is the gateway's view of a room actor.
//
// Join must answer on the actor goroutine within one actor turn: either
// sub.Joined(ok, nil) followed by the replayed events (when the gap fits
// sub.ReplayBudget()) or a single Snapshot, then live events; or
// sub.Joined(nil, err) and nothing else. The actor drops sub as soon as
// Joined or Deliver returns false.
type Room interface {
	Join(sub Subscription, epoch string, lastSeq uint64)
	Leave(sub Subscription)
	Request(ctx context.Context, p auth.Principal, req *kookboxv1.Request) (*kookboxv1.RequestResult, *kookboxv1.Error)
}

// Subscription is one connection's membership of one room.
type Subscription interface {
	Principal() auth.Principal
	ReplayBudget() int
	Joined(ok *kookboxv1.JoinRoomResult, err *kookboxv1.Error) bool
	// Deliver never blocks. Events are shared between subscribers and must not be mutated.
	Deliver(ev *kookboxv1.Event) bool
}

// Searcher answers library searches.
type Searcher interface {
	Search(ctx context.Context, p auth.Principal, q *kookboxv1.Search) (*kookboxv1.SearchResult, *kookboxv1.Error)
}

// NoRooms is a Hub with no rooms.
type NoRooms struct{}

// Room always returns ErrNoRoom.
func (NoRooms) Room(string) (Room, error) { return nil, ErrNoRoom }
