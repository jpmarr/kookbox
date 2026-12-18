package room

import (
	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

// EventKind is the kind of a play-log row.
type EventKind string

// Play-log kinds the room writes.
const (
	EventRequested EventKind = "requested"
	EventPlayed    EventKind = "played"
	EventSkipped   EventKind = "skipped"
	EventVotedOff  EventKind = "voted_off"
	EventBanned    EventKind = "banned"
)

// PlayEvent is a play-log row saved with its Change. Entry, when set, supplies the track and the entry id.
// UserID is who acted; Subject is whose request it was, or who was banned.
type PlayEvent struct {
	Kind    EventKind
	Entry   *Entry
	TrackID int64
	UserID  string
	Subject string
	Data    map[string]any
}

func requester(e *Entry) string {
	if e.Kind == Request {
		return e.RequestedBy
	}
	return ""
}

func entryEvent(kind EventKind, e *Entry, by string, data map[string]any) PlayEvent {
	return PlayEvent{Kind: kind, Entry: e, UserID: by, Subject: requester(e), Data: data}
}

func requestedEvents(added []*Entry) []PlayEvent {
	out := make([]PlayEvent, 0, len(added))
	for _, e := range added {
		out = append(out, entryEvent(EventRequested, e, e.RequestedBy, map[string]any{"dedication": e.Dedication != "", "locked": e.Locked}))
	}
	return out
}

func playedEvent(e *Entry) PlayEvent {
	return entryEvent(EventPlayed, e, "", map[string]any{"duration_ms": e.Track.Duration.Milliseconds()})
}

func skippedEvent(e *Entry, by string, current bool) PlayEvent {
	return entryEvent(EventSkipped, e, by, map[string]any{"current": current})
}

func (r *Room) votedOffEvent(e *Entry, by string) PlayEvent {
	data := map[string]any{}
	if p := r.polls[e.key()]; p != nil {
		data["keep"], data["skip"] = len(p.tally.Keep), len(p.tally.Skip)
	}
	return entryEvent(EventVotedOff, e, by, data)
}

// removalEvents records why the playing head is leaving: the skip or vote-off pending against it, if any.
func (r *Room) removalEvents(head *Entry) []PlayEvent {
	if head == nil || !r.skipping || r.skipEntry != head.key() {
		return nil
	}
	if r.skipReason == kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_VOTED {
		return []PlayEvent{r.votedOffEvent(head, r.skipBy)}
	}
	return []PlayEvent{skippedEvent(head, r.skipBy, true)}
}

func banEvent(b Ban) PlayEvent {
	var until any
	if !b.Until.IsZero() {
		until = b.Until.UnixMilli()
	}
	return PlayEvent{Kind: EventBanned, TrackID: b.Target.TrackID, UserID: b.By, Subject: b.Target.UserID, Data: map[string]any{"until": until}}
}
