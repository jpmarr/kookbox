package room

import (
	"slices"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

const (
	checkpointHistoryMs = 60_000
	maxCheckpoints      = 128
)

// checkpoint is progress broadcast after the event numbered seq and before the next.
type checkpoint struct {
	seq      uint64
	entryID  string
	progress *kookboxv1.Progress
}

func (r *Room) recordCheckpoint() {
	if r.progress == nil || r.playingPos == nil || r.progressOf != r.playing {
		return
	}
	r.checkpoints = append(r.checkpoints, checkpoint{seq: r.seq, entryID: r.progressOf, progress: r.progress})
	newest := r.progress.AtStreamPosMs
	first := 0
	for i, c := range r.checkpoints {
		if newest >= checkpointHistoryMs && c.progress.AtStreamPosMs <= newest-checkpointHistoryMs {
			first = max(first, i)
		}
		if len(r.ring) > 0 && c.seq+1 < r.ring[0].Seq {
			first = max(first, i+1)
		}
	}
	if first > 0 && r.checkpoints[first-1].seq+1 >= r.checkpointsLost {
		r.checkpointsLost = 0
	}
	if over := len(r.checkpoints) - maxCheckpoints; over > first {
		first = over
		r.checkpointsLost = r.checkpoints[over-1].seq + 1
	}
	r.checkpoints = slices.Delete(r.checkpoints, 0, first)
}

// checkpointsFrom is what a client that saw up to event lastSeq may have missed.
func (r *Room) checkpointsFrom(lastSeq uint64) []checkpoint {
	for i, c := range r.checkpoints {
		if c.seq >= lastSeq {
			return r.checkpoints[i:]
		}
	}
	return nil
}
