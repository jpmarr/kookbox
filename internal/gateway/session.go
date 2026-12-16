package gateway

import (
	"context"
	"errors"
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
)

const reloadTimeout = 5 * time.Second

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
	cmds chan *kookboxv1.Command

	endOnce sync.Once
	end     endReason
	ended   chan struct{}

	room Room
	sub  *subscription
}

func newSession(g *Gateway, conn *websocket.Conn, p auth.Principal) *session {
	return &session{
		g:         g,
		conn:      conn,
		principal: p,
		out:       make(chan outbound, g.cfg.SendBuffer),
		cmds:      make(chan *kookboxv1.Command, commandBuffer),
		ended:     make(chan struct{}),
	}
}

// The context is cancelled only after the writer has closed the connection,
// because cancelling a pending conn.Read closes the socket without a status.
func (s *session) run() {
	ctx, cancel := context.WithCancel(context.Background())
	s.ctx = ctx
	var wg sync.WaitGroup
	wg.Go(s.read)
	wg.Go(s.dispatch)
	wg.Go(s.ping)
	s.write()
	cancel()
	wg.Wait()
}

func (s *session) terminate(r endReason) {
	s.endOnce.Do(func() {
		s.end = r
		close(s.ended)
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
				s.terminate(endGone)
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
		_ = s.conn.Close(CloseProtocol, "protocol version mismatch")
	case endResync:
		_ = s.conn.Close(CloseResync, "resync")
	case endShutdown:
		_ = s.conn.Close(websocket.StatusGoingAway, "server shutting down")
	case endUnsupported:
		_ = s.conn.Close(websocket.StatusUnsupportedData, "binary frames only")
	case endInvalid:
		_ = s.conn.Close(websocket.StatusInvalidFramePayloadData, "malformed envelope")
	case endFlood:
		_ = s.conn.Close(websocket.StatusPolicyViolation, "too many pending commands")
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
			s.terminate(endGone)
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
		select {
		case s.cmds <- cmd:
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
				s.terminate(endGone)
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
		case cmd := <-s.cmds:
			s.handle(cmd)
		}
	}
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
		if s.sub == nil {
			s.reply(errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_INVALID, "join a room first"))
			return
		}
		ctx, cancel := context.WithTimeout(s.ctx, commandTimeout)
		ok, e := s.room.Request(ctx, s.principal, kind.Request)
		cancel()
		res := outcome(id, e, ok != nil)
		if res.Outcome == nil {
			res.Outcome = &kookboxv1.Result_Request{Request: ok}
		}
		s.reply(res)
	case *kookboxv1.Command_Search:
		if s.g.cfg.Searcher == nil {
			s.reply(errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "search is not available"))
			return
		}
		ctx, cancel := context.WithTimeout(s.ctx, commandTimeout)
		ok, e := s.g.cfg.Searcher.Search(ctx, s.principal, kind.Search)
		cancel()
		res := outcome(id, e, ok != nil)
		if res.Outcome == nil {
			res.Outcome = &kookboxv1.Result_Search{Search: ok}
		}
		s.reply(res)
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

	sub := &subscription{s: s, commandID: id, answered: make(chan bool, 1)}
	room.Join(sub, j.GetEpoch(), j.GetLastSeq())

	timer := time.NewTimer(joinTimeout)
	defer timer.Stop()
	var joined bool
	select {
	case joined = <-sub.answered:
	case <-timer.C:
		if sub.state.CompareAndSwap(statePending, stateDead) {
			room.Leave(sub)
			s.reply(errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer"))
			return
		}
		joined = <-sub.answered
	case <-s.ended:
		sub.state.Store(stateDead)
		room.Leave(sub)
		return
	}
	if joined {
		s.room, s.sub = room, sub
	}
}

func (s *session) leave() {
	if s.sub == nil {
		return
	}
	s.sub.state.Store(stateDead)
	s.room.Leave(s.sub)
	s.room, s.sub = nil, nil
}

const (
	statePending int32 = iota
	stateActive
	stateDead
)

type subscription struct {
	s         *session
	commandID string
	state     atomic.Int32
	answered  chan bool
}

func (sub *subscription) Principal() auth.Principal { return sub.s.principal }

func (sub *subscription) ReplayBudget() int { return cap(sub.s.out) / 2 }

func (sub *subscription) Joined(ok *kookboxv1.JoinRoomResult, e *kookboxv1.Error) bool {
	next := stateActive
	if ok == nil {
		next = stateDead
	}
	if !sub.state.CompareAndSwap(statePending, next) {
		return false
	}
	res := outcome(sub.commandID, e, ok != nil)
	if res.Outcome == nil {
		res.Outcome = &kookboxv1.Result_JoinRoom{JoinRoom: ok}
	}
	accepted := sub.s.reply(res) && ok != nil
	if !accepted {
		sub.state.Store(stateDead)
	}
	sub.answered <- accepted
	return accepted
}

func (sub *subscription) Deliver(ev *kookboxv1.Event) bool {
	if sub.state.Load() != stateActive {
		return false
	}
	return sub.s.enqueue(outbound{ev: ev})
}

// outcome returns a Result carrying e, or an INTERNAL error when there is
// neither an error nor an ok payload, or an empty outcome for the caller to fill.
func outcome(id string, e *kookboxv1.Error, hasOK bool) *kookboxv1.Result {
	switch {
	case e != nil:
		return &kookboxv1.Result{CommandId: id, Outcome: &kookboxv1.Result_Error{Error: e}}
	case !hasOK:
		return errorResult(id, kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "no result")
	default:
		return &kookboxv1.Result{CommandId: id}
	}
}

func errorResult(id string, code kookboxv1.ErrorCode, detail string) *kookboxv1.Result {
	return &kookboxv1.Result{CommandId: id, Outcome: &kookboxv1.Result_Error{Error: &kookboxv1.Error{Code: code, Detail: detail}}}
}
