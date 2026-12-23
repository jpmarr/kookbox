package gateway

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"sync/atomic"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/protocol"
)

type endReason int

const (
	endGone endReason = iota
	endResync
	endReload
	endShutdown
	endUnsupported
	endInvalid
	endFlood
	endRevoked
	endAccess
)

var endNames = [...]string{"gone", "resync", "reload", "shutdown", "unsupported", "invalid", "flood", "revoked", "access"}

func (r endReason) String() string { return endNames[r] }

const reloadTimeout = 5 * time.Second

type queued struct {
	cmd *kookboxv1.Command
	at  time.Time
}

type outbound struct {
	env *kookboxv1.Envelope
	ev  *kookboxv1.Event
}

type session struct {
	g         *Gateway
	conn      *websocket.Conn
	principal auth.Principal
	ctx       context.Context

	out  chan outbound
	cmds chan queued

	endOnce    sync.Once
	end        endReason
	endErr     error
	readErr    error
	handled    atomic.Int64
	ended      chan struct{}
	cmdCtx     context.Context
	cancelCmds context.CancelFunc

	room     Room
	sub      *subscription
	roomSlug atomic.Pointer[string]
}

func newSession(g *Gateway, conn *websocket.Conn, p auth.Principal) *session {
	cmdCtx, cancelCmds := context.WithCancel(context.Background())
	return &session{
		g:          g,
		conn:       conn,
		principal:  p,
		out:        make(chan outbound, g.cfg.SendBuffer),
		cmds:       make(chan queued, commandBuffer),
		ended:      make(chan struct{}),
		cmdCtx:     cmdCtx,
		cancelCmds: cancelCmds,
	}
}

// Cancelling ctx during conn.Read drops the socket without a close status.
func (s *session) run() {
	ctx, cancel := context.WithCancel(context.Background())
	s.ctx = ctx
	started := time.Now()
	var wg sync.WaitGroup
	wg.Go(s.read)
	wg.Go(s.dispatch)
	wg.Go(s.ping)
	s.write()
	cancel()
	wg.Wait()
	s.logEnd(started)
}

func (s *session) logEnd(started time.Time) {
	if s.end == endShutdown {
		return
	}
	err := s.endErr
	var ce websocket.CloseError
	if errors.As(s.readErr, &ce) {
		err = s.readErr
		if ce.Reason == "" && (ce.Code == websocket.StatusNormalClosure || ce.Code == websocket.StatusGoingAway) {
			return
		}
	}
	s.g.cfg.Log.Info("session ended", "reason", s.end.String(), "err", err,
		"user", s.principal.UserID, "device", s.principal.DeviceID,
		"age", time.Since(started).Round(time.Second), "commands", s.handled.Load())
}

func (s *session) terminate(r endReason) { s.terminateErr(r, nil) }

func (s *session) terminateErr(r endReason, err error) {
	s.endOnce.Do(func() {
		s.end = r
		s.endErr = err
		close(s.ended)
		s.cancelCmds()
	})
}

func (s *session) enqueue(o outbound) bool {
	select {
	case <-s.ended:
		return false
	default:
	}
	select {
	case s.out <- o:
		return true
	default:
		s.terminate(endResync)
		return false
	}
}

func (s *session) reply(res *kookboxv1.Result) bool {
	return s.enqueue(outbound{env: &kookboxv1.Envelope{
		Protocol: protocol.Version,
		Body:     &kookboxv1.Envelope_Result{Result: res},
	}})
}

func (s *session) write() {
	for {
		select {
		case <-s.ended:
			s.finish()
			return
		case o := <-s.out:
			if s.g.cfg.beforeWrite != nil {
				s.g.cfg.beforeWrite()
			}
			select {
			case <-s.ended:
				s.finish()
				return
			default:
			}
			if err := s.send(o); err != nil {
				s.terminateErr(endGone, err)
				s.finish()
				return
			}
		}
	}
}

func (s *session) send(o outbound) error {
	env := o.env
	if o.ev != nil {
		env = &kookboxv1.Envelope{
			Protocol: protocol.Version,
			Body:     &kookboxv1.Envelope_Event{Event: s.g.cfg.Projector(s.principal, o.ev)},
		}
	}
	data, err := proto.Marshal(env)
	if err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(s.ctx, writeTimeout)
	defer cancel()
	return s.conn.Write(ctx, websocket.MessageBinary, data)
}

func (s *session) finish() {
	switch s.end {
	case endReload:
		ctx, cancel := context.WithTimeout(s.ctx, reloadTimeout)
		err := s.writeEnvelope(ctx, protocol.Reload())
		cancel()
		if err != nil {
			_ = s.conn.CloseNow()
			return
		}
		_ = s.conn.Close(closeProtocol, "protocol version mismatch")
	case endResync:
		_ = s.conn.Close(closeResync, "resync")
	case endShutdown:
		_ = s.conn.Close(websocket.StatusGoingAway, "server shutting down")
	case endUnsupported:
		_ = s.conn.Close(websocket.StatusUnsupportedData, "binary frames only")
	case endInvalid:
		_ = s.conn.Close(websocket.StatusInvalidFramePayloadData, "malformed envelope")
	case endFlood:
		_ = s.conn.Close(websocket.StatusPolicyViolation, "too many pending commands")
	case endRevoked:
		_ = s.conn.Close(closeRevoked, "signed out")
	case endAccess:
		_ = s.conn.Close(closeAccess, "access changed")
	default:
		_ = s.conn.CloseNow()
	}
}

func (s *session) writeEnvelope(ctx context.Context, env *kookboxv1.Envelope) error {
	data, err := proto.Marshal(env)
	if err != nil {
		return err
	}
	return s.conn.Write(ctx, websocket.MessageBinary, data)
}

func (s *session) read() {
	for {
		typ, data, err := s.conn.Read(s.ctx)
		if err != nil {
			s.readErr = err
			s.terminateErr(endGone, err)
			return
		}
		if typ != websocket.MessageBinary {
			s.terminate(endUnsupported)
			return
		}
		var env kookboxv1.Envelope
		if err := proto.Unmarshal(data, &env); err != nil {
			s.terminate(endInvalid)
			return
		}
		if protocol.Check(&env) != nil {
			s.terminate(endReload)
			return
		}
		cmd := env.GetCommand()
		if cmd == nil {
			continue
		}
		if cmd.GetPing() != nil && cmd.GetId() != "" {
			s.reply(&kookboxv1.Result{CommandId: cmd.GetId(), Outcome: &kookboxv1.Result_Ping{Ping: &kookboxv1.PingResult{}}})
			continue
		}
		select {
		case s.cmds <- queued{cmd, time.Now()}:
		default:
			s.terminate(endFlood)
			return
		}
	}
}

func (s *session) ping() {
	t := time.NewTicker(pingInterval)
	defer t.Stop()
	for {
		select {
		case <-s.ended:
			return
		case <-t.C:
			ctx, cancel := context.WithTimeout(s.ctx, pingTimeout)
			err := s.conn.Ping(ctx)
			cancel()
			if err != nil {
				s.terminateErr(endGone, fmt.Errorf("ping: %w", err))
				return
			}
		}
	}
}

func (s *session) dispatch() {
	defer s.leave()
	for {
		select {
		case <-s.ended:
			return
		case q := <-s.cmds:
			select {
			case <-s.ended:
				return
			default:
			}
			start := time.Now()
			s.handle(q.cmd)
			s.handled.Add(1)
			s.logSlow(q, start)
		}
	}
}

func (s *session) logSlow(q queued, start time.Time) {
	took := time.Since(start)
	waited := start.Sub(q.at)
	if waited+took < s.g.cfg.slowCommand {
		return
	}
	s.g.cfg.Log.Info("slow command", "kind", kindName(q.cmd), "queued", waited.Round(time.Millisecond),
		"took", took.Round(time.Millisecond), "user", s.principal.UserID, "device", s.principal.DeviceID)
}

func kindName(cmd *kookboxv1.Command) string {
	if f := cmd.ProtoReflect().WhichOneof(cmd.ProtoReflect().Descriptor().Oneofs().ByName("kind")); f != nil {
		return string(f.Name())
	}
	return "unknown"
}

func (s *session) handle(cmd *kookboxv1.Command) {
	id := cmd.GetId()
	if id == "" {
		s.reply(errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_INVALID, "missing command id"))
		return
	}
	switch kind := cmd.GetKind().(type) {
	case *kookboxv1.Command_JoinRoom:
		s.join(id, kind.JoinRoom)
	case *kookboxv1.Command_Request:
		roomCommand(s, id, kind.Request, Room.Request, func(ok *kookboxv1.RequestResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_Request{Request: ok}}
		})
	case *kookboxv1.Command_Skip:
		roomCommand(s, id, kind.Skip, Room.Skip, func(ok *kookboxv1.SkipResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_Skip{Skip: ok}}
		})
	case *kookboxv1.Command_ClearDedication:
		roomCommand(s, id, kind.ClearDedication, Room.ClearDedication, func(ok *kookboxv1.ClearDedicationResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_ClearDedication{ClearDedication: ok}}
		})
	case *kookboxv1.Command_Vote:
		roomCommand(s, id, kind.Vote, Room.Vote, func(ok *kookboxv1.VoteResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_Vote{Vote: ok}}
		})
	case *kookboxv1.Command_SetTransport:
		roomCommand(s, id, kind.SetTransport, Room.SetTransport, func(ok *kookboxv1.SetTransportResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_SetTransport{SetTransport: ok}}
		})
	case *kookboxv1.Command_SetVolume:
		roomCommand(s, id, kind.SetVolume, Room.SetVolume, func(ok *kookboxv1.SetVolumeResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_SetVolume{SetVolume: ok}}
		})
	case *kookboxv1.Command_Ban:
		roomCommand(s, id, kind.Ban, Room.Ban, func(ok *kookboxv1.BanResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_Ban{Ban: ok}}
		})
	case *kookboxv1.Command_Unban:
		roomCommand(s, id, kind.Unban, Room.Unban, func(ok *kookboxv1.UnbanResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_Unban{Unban: ok}}
		})
	case *kookboxv1.Command_GetPolicies:
		roomCommand(s, id, kind.GetPolicies, Room.GetPolicies, func(ok *kookboxv1.GetPoliciesResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_GetPolicies{GetPolicies: ok}}
		})
	case *kookboxv1.Command_SetPolicy:
		roomCommand(s, id, kind.SetPolicy, Room.SetPolicy, func(ok *kookboxv1.SetPolicyResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_SetPolicy{SetPolicy: ok}}
		})
	case *kookboxv1.Command_SetRoomTimeZone:
		roomCommand(s, id, kind.SetRoomTimeZone, Room.SetRoomTimeZone, func(ok *kookboxv1.SetRoomTimeZoneResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_SetRoomTimeZone{SetRoomTimeZone: ok}}
		})
	case *kookboxv1.Command_UpdateRoomTheme:
		roomCommand(s, id, kind.UpdateRoomTheme, Room.UpdateRoomTheme, func(ok *kookboxv1.UpdateRoomThemeResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_UpdateRoomTheme{UpdateRoomTheme: ok}}
		})
	case *kookboxv1.Command_ListSavedThemes:
		roomCommand(s, id, kind.ListSavedThemes, Room.ListSavedThemes, func(ok *kookboxv1.ListSavedThemesResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_ListSavedThemes{ListSavedThemes: ok}}
		})
	case *kookboxv1.Command_SaveTheme:
		roomCommand(s, id, kind.SaveTheme, Room.SaveTheme, func(ok *kookboxv1.SaveThemeResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_SaveTheme{SaveTheme: ok}}
		})
	case *kookboxv1.Command_RenameSavedTheme:
		roomCommand(s, id, kind.RenameSavedTheme, Room.RenameSavedTheme, func(ok *kookboxv1.RenameSavedThemeResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_RenameSavedTheme{RenameSavedTheme: ok}}
		})
	case *kookboxv1.Command_DeleteSavedTheme:
		roomCommand(s, id, kind.DeleteSavedTheme, Room.DeleteSavedTheme, func(ok *kookboxv1.DeleteSavedThemeResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_DeleteSavedTheme{DeleteSavedTheme: ok}}
		})
	case *kookboxv1.Command_PutRoomEvent:
		roomCommand(s, id, kind.PutRoomEvent, Room.PutRoomEvent, func(ok *kookboxv1.PutRoomEventResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_PutRoomEvent{PutRoomEvent: ok}}
		})
	case *kookboxv1.Command_DeleteRoomEvent:
		roomCommand(s, id, kind.DeleteRoomEvent, Room.DeleteRoomEvent, func(ok *kookboxv1.DeleteRoomEventResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_DeleteRoomEvent{DeleteRoomEvent: ok}}
		})
	case *kookboxv1.Command_ListRoomEvents:
		roomCommand(s, id, kind.ListRoomEvents, Room.ListRoomEvents, func(ok *kookboxv1.ListRoomEventsResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_ListRoomEvents{ListRoomEvents: ok}}
		})
	case *kookboxv1.Command_GetRoomTagFilter:
		roomCommand(s, id, kind.GetRoomTagFilter, Room.GetRoomTagFilter, func(ok *kookboxv1.RoomTagFilterResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_GetRoomTagFilter{GetRoomTagFilter: ok}}
		})
	case *kookboxv1.Command_SetRoomTagFilter:
		roomCommand(s, id, kind.SetRoomTagFilter, Room.SetRoomTagFilter, func(ok *kookboxv1.RoomTagFilterResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_SetRoomTagFilter{SetRoomTagFilter: ok}}
		})
	case *kookboxv1.Command_SetTrackSeasons:
		s.reply(errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_INVALID, "seasonal tracks are library tags now"))
	case *kookboxv1.Command_Search:
		if s.unavailable(id, s.g.cfg.Searcher == nil, "search is not available") {
			return
		}
		serviceCommand(s, id, kind.Search, s.g.cfg.Searcher.Search, func(ok *kookboxv1.SearchResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_Search{Search: ok}}
		})
	case *kookboxv1.Command_Browse:
		if s.unavailable(id, s.g.cfg.Browser == nil, "browsing is not available") {
			return
		}
		serviceCommand(s, id, kind.Browse, s.g.cfg.Browser.Browse, func(ok *kookboxv1.BrowseResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_Browse{Browse: ok}}
		})
	case *kookboxv1.Command_Rate:
		if s.unavailable(id, s.g.cfg.Rater == nil, "rating is not available") {
			return
		}
		serviceCommand(s, id, kind.Rate, s.g.cfg.Rater.Rate, func(ok *kookboxv1.RateResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_Rate{Rate: ok}}
		})
	case *kookboxv1.Command_ListTags, *kookboxv1.Command_CreateTag, *kookboxv1.Command_ApplyTags, *kookboxv1.Command_TagSummary,
		*kookboxv1.Command_RenameTag, *kookboxv1.Command_DeleteTag, *kookboxv1.Command_SetTagSeasonal:
		s.tagCommand(id, cmd)
	case *kookboxv1.Command_ListCharts:
		if s.unavailable(id, s.g.cfg.Charter == nil, "charts are not available") {
			return
		}
		serviceCommand(s, id, kind.ListCharts, s.g.cfg.Charter.ListCharts, func(ok *kookboxv1.ListChartsResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_ListCharts{ListCharts: ok}}
		})
	case *kookboxv1.Command_GetChart:
		if s.unavailable(id, s.g.cfg.Charter == nil, "charts are not available") {
			return
		}
		serviceCommand(s, id, kind.GetChart, s.g.cfg.Charter.GetChart, func(ok *kookboxv1.GetChartResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_GetChart{GetChart: ok}}
		})
	case *kookboxv1.Command_GetStats:
		if s.unavailable(id, s.g.cfg.Charter == nil, "stats are not available") {
			return
		}
		serviceCommand(s, id, kind.GetStats, s.g.cfg.Charter.GetStats, func(ok *kookboxv1.GetStatsResult) *kookboxv1.Result {
			return &kookboxv1.Result{Outcome: &kookboxv1.Result_GetStats{GetStats: ok}}
		})
	default:
		s.reply(errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown command"))
	}
}

func (s *session) join(id string, j *kookboxv1.JoinRoom) {
	s.leave()
	room, err := s.g.cfg.Hub.Room(j.GetRoomId())
	if err != nil {
		code := kookboxv1.ErrorCode_ERROR_CODE_INTERNAL
		if errors.Is(err, ErrNoRoom) {
			code = kookboxv1.ErrorCode_ERROR_CODE_INVALID
		}
		s.reply(errorResult(id, code, "unknown room"))
		return
	}

	slug := j.GetRoomId()
	s.roomSlug.Store(&slug)
	var joined bool
	defer func() {
		if !joined {
			s.roomSlug.Store(nil)
		}
	}()
	sub := &subscription{s: s, commandID: id, answered: make(chan bool, 1), policyWindows: j.GetPolicyWindows(), progress: j.GetProgress(), roomEvents: j.GetRoomEvents(), musicAdded: j.GetMusicAdded(), tags: j.GetTags()}
	room.Join(sub, j.GetEpoch(), j.GetLastSeq())

	timer := time.NewTimer(joinTimeout)
	defer timer.Stop()
	select {
	case joined = <-sub.answered:
	case <-timer.C:
		if sub.abandon() {
			room.Leave(sub)
			s.reply(errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer"))
			return
		}
		joined = <-sub.answered
	case <-s.ended:
		sub.kill()
		room.Leave(sub)
		return
	}
	if joined {
		s.room, s.sub = room, sub
	}
}

func (s *session) joinedRoom() string {
	if p := s.roomSlug.Load(); p != nil {
		return *p
	}
	return ""
}

func (s *session) leave() {
	if s.sub == nil {
		return
	}
	s.sub.kill()
	s.room.Leave(s.sub)
	s.room, s.sub = nil, nil
	s.roomSlug.Store(nil)
}

const (
	statePending = iota
	stateActive
	stateDead
)

// mu makes kill wait for any Deliver in progress, so no event from a room
// can be enqueued after the session has left it.
type subscription struct {
	s             *session
	commandID     string
	answered      chan bool
	policyWindows bool
	progress      bool
	roomEvents    bool
	musicAdded    bool
	tags          bool

	mu    sync.Mutex
	state int
}

func (sub *subscription) kill() {
	sub.mu.Lock()
	sub.state = stateDead
	sub.mu.Unlock()
}

func (sub *subscription) abandon() bool {
	sub.mu.Lock()
	defer sub.mu.Unlock()
	if sub.state != statePending {
		return false
	}
	sub.state = stateDead
	return true
}

func (sub *subscription) Principal() auth.Principal { return sub.s.principal }

func (sub *subscription) ReplayBudget() int { return cap(sub.s.out) / 2 }

func (sub *subscription) PolicyWindows() bool { return sub.policyWindows }

func (sub *subscription) Progress() bool { return sub.progress }

func (sub *subscription) RoomEvents() bool { return sub.roomEvents }

func (sub *subscription) MusicAdded() bool { return sub.musicAdded }

func (sub *subscription) Tags() bool { return sub.tags }

func (sub *subscription) Joined(ok *kookboxv1.JoinRoomResult, e *kookboxv1.Error) bool {
	sub.mu.Lock()
	defer sub.mu.Unlock()
	if sub.state != statePending {
		return false
	}
	res := failure(sub.commandID, e, ok == nil)
	if res == nil {
		ok.BuildId = sub.s.g.cfg.BuildID
		res = &kookboxv1.Result{CommandId: sub.commandID, Outcome: &kookboxv1.Result_JoinRoom{JoinRoom: ok}}
	}
	accepted := sub.s.reply(res) && ok != nil
	sub.state = stateDead
	if accepted {
		sub.state = stateActive
	}
	sub.answered <- accepted
	return accepted
}

func (sub *subscription) Deliver(ev *kookboxv1.Event) bool {
	sub.mu.Lock()
	defer sub.mu.Unlock()
	return sub.state == stateActive && sub.s.enqueue(outbound{ev: ev})
}

func roomCommand[Req, Res any](s *session, id string, req *Req,
	call func(Room, context.Context, auth.Principal, *Req) (*Res, *kookboxv1.Error),
	result func(*Res) *kookboxv1.Result) {
	if s.sub == nil {
		s.reply(errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_INVALID, "join a room first"))
		return
	}
	ctx, cancel := context.WithTimeout(s.cmdCtx, commandTimeout)
	ok, e := call(s.room, ctx, s.principal, req)
	cancel()
	if res := failure(id, e, ok == nil); res != nil {
		s.reply(res)
		return
	}
	res := result(ok)
	res.CommandId = id
	s.reply(res)
}

func (s *session) unavailable(id string, missing bool, detail string) bool {
	if missing {
		s.reply(errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, detail))
	}
	return missing
}

func serviceCommand[Req, Res any](s *session, id string, req *Req,
	call func(context.Context, auth.Principal, string, *Req) (*Res, *kookboxv1.Error),
	result func(*Res) *kookboxv1.Result) {
	ctx, cancel := context.WithTimeout(s.cmdCtx, commandTimeout)
	ok, e := call(ctx, s.principal, s.joinedRoom(), req)
	cancel()
	if res := failure(id, e, ok == nil); res != nil {
		s.reply(res)
		return
	}
	res := result(ok)
	res.CommandId = id
	s.reply(res)
}

func failure(id string, e *kookboxv1.Error, missing bool) *kookboxv1.Result {
	switch {
	case e != nil:
		return &kookboxv1.Result{CommandId: id, Outcome: &kookboxv1.Result_Error{Error: e}}
	case missing:
		return errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "no result")
	default:
		return nil
	}
}

func errorResult(id string, code kookboxv1.ErrorCode, detail string) *kookboxv1.Result {
	return &kookboxv1.Result{CommandId: id, Outcome: &kookboxv1.Result_Error{Error: &kookboxv1.Error{Code: code, Detail: detail}}}
}
