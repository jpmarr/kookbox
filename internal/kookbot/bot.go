package kookbot

import (
	"context"
	"errors"
	"fmt"
	"math/rand/v2"
	"strings"
	"time"

	"github.com/coder/websocket"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

// Bot is one simulated listener with a personality.
type Bot struct {
	Name        string
	Personality string

	cfg   *Config
	stats *Stats
	model *Model
	pool  *Pool
	rng   *rand.Rand
	conn  *Conn
}

func newBot(cfg *Config, stats *Stats, pool *Pool, personality string, n int, stream uint64) *Bot {
	name := fmt.Sprintf("%s-%02d", personality, n)
	b := &Bot{Name: name, Personality: personality, cfg: cfg, stats: stats, pool: pool,
		rng: rand.New(rand.NewPCG(cfg.Seed, stream))}
	historySize := 0
	if personality == "auditor" {
		historySize = 2048
	}
	b.model = newModel(name, cfg.Room, stats.Violate, stats.Count, historySize)
	return b
}

func (b *Bot) userID() string { return "dev:" + strings.ToLower(b.Name) }

func (b *Bot) violate(kind, format string, args ...any) {
	b.stats.Violate(Violation{Kind: kind, Bot: b.Name, Detail: fmt.Sprintf(format, args...)})
}

func expected(kind, outcome string) bool {
	switch outcome {
	case OutcomeOK, "DENIED", "QUOTA", "CONFLICT", "BANNED":
		return true
	case "INVALID":
		return kind == "vote"
	}
	return false
}

func (b *Bot) do(kind string, cmd *kookboxv1.Command) (*kookboxv1.Result, error) {
	start := time.Now()
	res, err := b.conn.Do(cmd)
	outcome := b.stats.Command(kind, res, err, time.Since(start))
	if !errors.Is(err, ErrClosed) && !expected(kind, outcome) {
		b.violate("command", "%s: %s %s", kind, outcome, res.GetError().GetDetail())
	}
	return res, err
}

func (b *Bot) connect(ctx context.Context) error {
	epoch, seq := b.model.Cursor()
	c, err := Dial(ctx, b.cfg.URL, b.Name, b.cfg.CommandTimeout, b.model)
	if err != nil {
		if ctx.Err() == nil {
			b.violate("dial", "%v", err)
		}
		return err
	}
	b.conn = c
	b.model.joining()
	res, err := b.do("join", &kookboxv1.Command{Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{
		RoomId: b.cfg.Room, Epoch: epoch, LastSeq: seq}}})
	if err == nil && res.GetJoinRoom() == nil {
		err = fmt.Errorf("join: %s", res.GetError().GetDetail())
	}
	if err == nil && !b.awaitReady() {
		err = errors.New("join never caught up")
	}
	if err != nil {
		b.checkConn()
		b.drop(false)
		return err
	}
	return nil
}

// awaitReady waits for the join's snapshot or full replay, as the web client does before showing the room.
func (b *Bot) awaitReady() bool {
	deadline := time.Now().Add(b.cfg.CommandTimeout)
	for !b.model.Ready() {
		select {
		case <-b.conn.Done():
			return false
		default:
		}
		if b.model.Broken() {
			return false
		}
		if time.Now().After(deadline) {
			epoch, seq := b.model.Cursor()
			b.violate("join", "no snapshot or replay to the joined seq within %s (model at %q/%d)", b.cfg.CommandTimeout, epoch, seq)
			return false
		}
		time.Sleep(10 * time.Millisecond)
	}
	return true
}

func (b *Bot) drop(clean bool) {
	if b.conn != nil {
		b.conn.Close(clean)
		b.conn = nil
	}
}

func (b *Bot) checkConn() {
	if b.conn == nil {
		return
	}
	if bad, status := b.conn.Unexpected(); bad {
		b.stats.Close(closeName(status))
		b.violate("close", "server ended the connection: %s", closeName(status))
		b.conn = nil
		b.model.Forget()
		return
	}
	if b.model.Broken() {
		b.drop(false)
	}
}

func closeName(s websocket.StatusCode) string {
	if s < 0 {
		return "no-status"
	}
	return fmt.Sprintf("%d", int(s))
}

// ensure connects and joins when the bot has no usable session. It reports whether one is ready.
func (b *Bot) ensure(ctx context.Context) bool {
	b.checkConn()
	if b.conn != nil {
		return true
	}
	if ctx.Err() != nil {
		return false
	}
	if err := b.connect(ctx); err != nil {
		sleep(ctx, time.Second)
		return false
	}
	return true
}

func (b *Bot) finish() {
	b.checkConn()
	b.drop(true)
}

func sleep(ctx context.Context, d time.Duration) bool {
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-ctx.Done():
		return false
	case <-t.C:
		return true
	}
}

func (b *Bot) jitter(lo, hi time.Duration) time.Duration {
	return lo + time.Duration(b.rng.Int64N(int64(hi-lo)+1))
}

func (b *Bot) every(ctx context.Context, interval func() time.Duration, act func()) {
	for sleep(ctx, interval()) {
		if b.ensure(ctx) {
			act()
		}
	}
}

var personalities = map[string]func(context.Context, *Bot){
	"skipper": crazySkippingGimp,
	"lemming": lemmingRequesterGimp,
	"voter":   voteSpammerGimp,
	"flapper": reconnectFlapperGimp,
	"auditor": auditor,
}

func crazySkippingGimp(ctx context.Context, b *Bot) {
	b.every(ctx, func() time.Duration { return 750 * time.Millisecond }, func() {
		if now := b.model.view().Now; now != nil {
			_, _ = b.do("skip", &kookboxv1.Command{Kind: &kookboxv1.Command_Skip{Skip: &kookboxv1.Skip{EntryId: now.GetId()}}})
		}
	})
}

func lemmingRequesterGimp(ctx context.Context, b *Bot) {
	b.every(ctx, func() time.Duration { return b.jitter(time.Second, 2*time.Second) }, func() { b.request("request") })
}

func (b *Bot) request(kind string) {
	if b.rng.IntN(10) == 0 {
		_, _ = b.do("search", &kookboxv1.Command{Kind: &kookboxv1.Command_Search{Search: &kookboxv1.Search{
			Query: b.pool.word(b.rng), PageSize: 20}}})
		return
	}
	ref := b.pool.track(b.rng)
	if ref == nil {
		return
	}
	_, _ = b.do(kind, &kookboxv1.Command{Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{
		Target: &kookboxv1.Request_Track{Track: ref}}}})
}

func voteSpammerGimp(ctx context.Context, b *Bot) {
	b.every(ctx, func() time.Duration { return b.jitter(300*time.Millisecond, 700*time.Millisecond) }, func() { b.vote() })
}

func (b *Bot) vote() {
	v := b.model.view()
	entries := v.Queue
	if v.Now != nil {
		entries = append(entries, v.Now)
	}
	var open, fresh []*kookboxv1.QueueEntry
	nowMs := time.Now().UnixMilli()
	for _, e := range entries {
		p := e.GetPoll()
		switch {
		case e.GetLocked():
		case p == nil:
			fresh = append(fresh, e)
		case p.GetOutcome() == kookboxv1.PollOutcome_POLL_OUTCOME_UNSPECIFIED && p.GetEndsAtUnixMs() > nowMs && !b.votedIn(p):
			open = append(open, e)
		}
	}
	switch {
	case len(open) > 0:
		e := open[b.rng.IntN(len(open))]
		choice := kookboxv1.VoteChoice_VOTE_CHOICE_KEEP
		if b.rng.IntN(2) == 0 {
			choice = kookboxv1.VoteChoice_VOTE_CHOICE_SKIP
		}
		_, _ = b.do("vote", voteCmd(e.GetId(), choice))
	case len(fresh) > 0:
		e := fresh[b.rng.IntN(len(fresh))]
		res, err := b.do("vote_start", voteCmd(e.GetId(), kookboxv1.VoteChoice_VOTE_CHOICE_SKIP))
		switch {
		case err != nil || res.GetVote() == nil:
		case res.GetVote().GetStarted():
			b.stats.Count("polls_started")
		default:
			b.stats.Count("polls_joined")
		}
	}
}

func (b *Bot) votedIn(p *kookboxv1.Poll) bool {
	id := b.userID()
	for _, ids := range [][]string{p.GetKeepUserIds(), p.GetSkipUserIds()} {
		for _, u := range ids {
			if u == id {
				return true
			}
		}
	}
	return false
}

func voteCmd(entryID string, choice kookboxv1.VoteChoice) *kookboxv1.Command {
	return &kookboxv1.Command{Kind: &kookboxv1.Command_Vote{Vote: &kookboxv1.Vote{EntryId: entryID, Choice: choice}}}
}

func reconnectFlapperGimp(ctx context.Context, b *Bot) {
	for ctx.Err() == nil {
		if b.rng.IntN(2) == 0 {
			b.model.Forget()
		}
		if !b.ensure(ctx) {
			continue
		}
		stay := b.jitter(b.cfg.FlapStay/5, b.cfg.FlapStay)
		if !sleep(ctx, stay/2) {
			return
		}
		if b.ensure(ctx) {
			b.request("flap_request")
		}
		if !sleep(ctx, stay/2) {
			return
		}
		b.checkConn()
		b.drop(b.rng.IntN(2) == 0)
		b.stats.Count("flaps")
	}
}

func auditor(ctx context.Context, b *Bot) {
	b.every(ctx, func() time.Duration { return b.cfg.AuditEvery }, func() { b.audit(ctx) })
}

type probe struct{ snap chan *kookboxv1.Event }

func (p probe) Joined(*kookboxv1.JoinRoom, *kookboxv1.Result) {}

func (p probe) Event(ev *kookboxv1.Event) {
	if ev.GetSnapshot() != nil {
		select {
		case p.snap <- ev:
		default:
		}
	}
}

// audit compares a fresh connection's snapshot with the queue this bot built from events at the same seq.
func (b *Bot) audit(ctx context.Context) {
	if !b.model.Ready() {
		return
	}
	p := probe{snap: make(chan *kookboxv1.Event, 1)}
	c, err := Dial(ctx, b.cfg.URL, b.Name+"-probe", b.cfg.CommandTimeout, p)
	if err != nil {
		if ctx.Err() == nil {
			b.violate("dial", "audit probe: %v", err)
		}
		return
	}
	defer c.Close(true)
	start := time.Now()
	res, err := c.Do(&kookboxv1.Command{Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: b.cfg.Room}}})
	outcome := b.stats.Command("audit_join", res, err, time.Since(start))
	if !expected("audit_join", outcome) || outcome != OutcomeOK {
		b.violate("command", "audit_join: %s %s", outcome, res.GetError().GetDetail())
		return
	}
	var ev *kookboxv1.Event
	select {
	case ev = <-p.snap:
	case <-time.After(b.cfg.CommandTimeout):
		b.violate("snapshot", "audit probe got no snapshot")
		return
	}
	epoch, seq, want := ev.GetSnapshot().GetEpoch(), ev.GetSeq(), fingerprint(ev.GetSnapshot())
	deadline := time.Now().Add(5 * time.Second)
	for {
		got, found, curEpoch, curSeq := b.model.lookup(epoch, seq)
		switch {
		case found && got == want:
			b.stats.Count("audits_matched")
			return
		case found:
			b.violate("divergence", "epoch %s seq %d: snapshot %q, events built %q", epoch, seq, want, got)
			return
		case curEpoch != epoch || curSeq > seq:
			b.stats.Count("audits_skipped")
			return
		case time.Now().After(deadline):
			b.violate("stall", "live stream stuck at seq %d for 5s while a fresh join saw %d", curSeq, seq)
			return
		}
		if !sleep(ctx, 50*time.Millisecond) {
			return
		}
	}
}
