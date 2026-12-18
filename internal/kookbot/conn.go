// Package kookbot drives a kookbox server with protocol-speaking bots and checks it stays correct and bounded.
package kookbot

import (
	"context"
	"errors"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/protocol"
)

var (
	// ErrTimeout means no result arrived within the command timeout.
	ErrTimeout = errors.New("command timed out")
	// ErrClosed means the connection ended before the result arrived.
	ErrClosed = errors.New("connection closed")
)

const readLimit = 8 << 20

// Handler sees a connection's join results and events in arrival order, on the connection's read goroutine.
type Handler interface {
	Joined(req *kookboxv1.JoinRoom, res *kookboxv1.Result)
	Event(ev *kookboxv1.Event)
}

// Conn is one WebSocket session signed in by dev name.
type Conn struct {
	ws      *websocket.Conn
	h       Handler
	timeout time.Duration

	mu      sync.Mutex
	pending map[string]chan *kookboxv1.Result
	joins   map[string]*kookboxv1.JoinRoom
	next    uint64

	closing atomic.Bool
	done    chan struct{}
	readErr error
}

// WSURL turns a server base URL into its /ws endpoint for a dev-auth name.
func WSURL(base, name string) (string, error) {
	u, err := url.Parse(base)
	if err != nil {
		return "", err
	}
	switch u.Scheme {
	case "http":
		u.Scheme = "ws"
	case "https":
		u.Scheme = "wss"
	}
	u.Path = strings.TrimSuffix(u.Path, "/") + "/ws"
	u.RawQuery = url.Values{"dev_name": {name}}.Encode()
	return u.String(), nil
}

// Dial connects as dev user name. timeout bounds every command.
func Dial(ctx context.Context, base, name string, timeout time.Duration, h Handler) (*Conn, error) {
	target, err := WSURL(base, name)
	if err != nil {
		return nil, err
	}
	ws, resp, err := websocket.Dial(ctx, target, nil)
	if resp != nil && resp.Body != nil {
		_ = resp.Body.Close()
	}
	if err != nil {
		return nil, err
	}
	ws.SetReadLimit(readLimit)
	c := &Conn{ws: ws, h: h, timeout: timeout, pending: map[string]chan *kookboxv1.Result{},
		joins: map[string]*kookboxv1.JoinRoom{}, done: make(chan struct{})}
	go c.read()
	return c, nil
}

func (c *Conn) read() {
	defer close(c.done)
	for {
		_, data, err := c.ws.Read(context.Background())
		if err == nil {
			var env kookboxv1.Envelope
			if err = proto.Unmarshal(data, &env); err == nil {
				c.dispatch(&env)
				continue
			}
		}
		c.mu.Lock()
		c.readErr = err
		c.mu.Unlock()
		return
	}
}

func (c *Conn) dispatch(env *kookboxv1.Envelope) {
	switch b := env.GetBody().(type) {
	case *kookboxv1.Envelope_Event:
		c.h.Event(b.Event)
	case *kookboxv1.Envelope_Result:
		id := b.Result.GetCommandId()
		c.mu.Lock()
		ch := c.pending[id]
		delete(c.pending, id)
		join := c.joins[id]
		delete(c.joins, id)
		c.mu.Unlock()
		if join != nil {
			c.h.Joined(join, b.Result)
		}
		if ch != nil {
			ch <- b.Result
		}
	}
}

// Do sends cmd and waits for its result.
func (c *Conn) Do(cmd *kookboxv1.Command) (*kookboxv1.Result, error) {
	ch := make(chan *kookboxv1.Result, 1)
	c.mu.Lock()
	c.next++
	cmd.Id = strconv.FormatUint(c.next, 10)
	c.pending[cmd.Id] = ch
	if j := cmd.GetJoinRoom(); j != nil {
		c.joins[cmd.Id] = j
	}
	c.mu.Unlock()
	forget := func() {
		c.mu.Lock()
		delete(c.pending, cmd.Id)
		delete(c.joins, cmd.Id)
		c.mu.Unlock()
	}

	data, err := proto.Marshal(&kookboxv1.Envelope{Protocol: protocol.Version, Body: &kookboxv1.Envelope_Command{Command: cmd}})
	if err != nil {
		forget()
		return nil, err
	}
	ctx, cancel := context.WithTimeout(context.Background(), c.timeout)
	defer cancel()
	if err := c.ws.Write(ctx, websocket.MessageBinary, data); err != nil {
		forget()
		return nil, ErrClosed
	}
	select {
	case res := <-ch:
		return res, nil
	case <-c.done:
		select {
		case res := <-ch:
			return res, nil
		default:
			return nil, ErrClosed
		}
	case <-ctx.Done():
		forget()
		return nil, ErrTimeout
	}
}

// Close ends the session, cleanly or by dropping the socket, and waits for the reader to stop.
func (c *Conn) Close(clean bool) {
	c.closing.Store(true)
	if clean {
		_ = c.ws.Close(websocket.StatusNormalClosure, "")
	} else {
		_ = c.ws.CloseNow()
	}
	<-c.done
}

// Done is closed once the connection has ended.
func (c *Conn) Done() <-chan struct{} { return c.done }

// Unexpected reports a connection that ended without Close, and the close status the server sent (-1 if none).
func (c *Conn) Unexpected() (bool, websocket.StatusCode) {
	select {
	case <-c.done:
	default:
		return false, 0
	}
	if c.closing.Load() {
		return false, 0
	}
	c.mu.Lock()
	err := c.readErr
	c.mu.Unlock()
	return true, websocket.CloseStatus(err)
}
