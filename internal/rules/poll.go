package rules

import "slices"

// Choice is one vote in a poll.
type Choice int

// Choices.
const (
	Keep Choice = iota + 1
	SkipIt
)

// MinVotesAgainst is the fewest skip votes that can vote a track off.
const MinVotesAgainst = 1

// Tally is a poll's votes, by user id.
type Tally struct {
	Keep []string
	Skip []string
}

// Open starts a poll with the starter's skip vote. Someone else's request starts with its requester's keep vote.
func Open(starter, requester string) Tally {
	t := Tally{Skip: []string{starter}}
	if requester != "" && requester != starter {
		t.Keep = []string{requester}
	}
	return t
}

// Voted reports whether the user has voted.
func (t Tally) Voted(user string) bool {
	return slices.Contains(t.Keep, user) || slices.Contains(t.Skip, user)
}

// Add records a vote; false if the user has already voted.
func (t *Tally) Add(user string, c Choice) bool {
	if t.Voted(user) {
		return false
	}
	if c == Keep {
		t.Keep = append(t.Keep, user)
	} else {
		t.Skip = append(t.Skip, user)
	}
	return true
}

// Outcome is how a poll ended.
type Outcome int

// Outcomes.
const (
	Kept Outcome = iota + 1
	Tied
	VotedOff
)

// Resolve decides a finished poll.
func Resolve(t Tally) Outcome {
	keep, skip := len(t.Keep), len(t.Skip)
	switch {
	case skip > keep && skip >= MinVotesAgainst:
		return VotedOff
	case skip == keep:
		return Tied
	}
	return Kept
}
