package sink

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"time"
)

const (
	statusPoll     = 10 * time.Second
	notifyCoalesce = time.Second
	controlRetry   = 5 * time.Second
	maxRPCMessage  = 4 << 20
	rpcTimeout     = 5 * time.Second
)

type rpcMessage struct {
	ID     *int64          `json:"id"`
	Method string          `json:"method"`
	Result json.RawMessage `json:"result"`
	Error  *struct {
		Message string `json:"message"`
	} `json:"error"`
}

type serverStatus struct {
	Server struct {
		Groups []struct {
			StreamID string `json:"stream_id"`
			Clients  []struct {
				Connected bool `json:"connected"`
			} `json:"clients"`
		} `json:"groups"`
		Streams []struct {
			ID     string `json:"id"`
			Status string `json:"status"`
		} `json:"streams"`
	} `json:"server"`
}

type streamState struct {
	found   bool
	status  string
	clients int
}

func (st *serverStatus) stream(id string) streamState {
	var s streamState
	for _, str := range st.Server.Streams {
		if str.ID == id {
			s.found, s.status = true, str.Status
		}
	}
	for _, g := range st.Server.Groups {
		if g.StreamID != id {
			continue
		}
		for _, c := range g.Clients {
			if c.Connected {
				s.clients++
			}
		}
	}
	return s
}

func (s *Snapcast) monitor(ctx context.Context) {
	var last *streamState
	for {
		err := s.watchControl(ctx, func(st streamState) {
			if last != nil && *last == st {
				return
			}
			last = &st
			if !st.found {
				s.Log.Warn("snapcast: snapserver has no stream for kookbox; add it to snapserver.conf",
					"stream", s.Stream, "source", fmt.Sprintf("tcp://<addr>:<port>?name=%s&mode=server&sampleformat=48000:16:2", s.Stream))
				return
			}
			s.Log.Info("snapcast: stream status", "stream", s.Stream, "status", st.status, "clients", st.clients)
		})
		if ctx.Err() != nil {
			return
		}
		s.Log.Debug("snapcast: control connection failed", "addr", s.Control, "err", err)
		t := time.NewTimer(controlRetry)
		select {
		case <-ctx.Done():
			t.Stop()
			return
		case <-t.C:
		}
	}
}

func (s *Snapcast) watchControl(ctx context.Context, report func(streamState)) error {
	d := net.Dialer{Timeout: dialTimeout}
	conn, err := d.DialContext(ctx, "tcp", s.Control)
	if err != nil {
		return err
	}
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	stop := context.AfterFunc(ctx, func() { _ = conn.Close() })
	defer stop()
	defer func() { _ = conn.Close() }()

	lines := make(chan []byte)
	readErr := make(chan error, 1)
	go func() {
		sc := bufio.NewScanner(conn)
		sc.Buffer(make([]byte, 64<<10), maxRPCMessage)
		for sc.Scan() {
			select {
			case lines <- append([]byte(nil), sc.Bytes()...):
			case <-ctx.Done():
				return
			}
		}
		readErr <- errors.Join(sc.Err(), errors.New("snapcast: control connection closed"))
	}()

	var nextID, pending int64
	want := true
	reply := time.NewTimer(rpcTimeout)
	reply.Stop()
	send := func() error {
		if !want || pending != 0 {
			return nil
		}
		want = false
		nextID++
		pending = nextID
		req, _ := json.Marshal(map[string]any{"id": nextID, "jsonrpc": "2.0", "method": "Server.GetStatus"})
		if err := conn.SetWriteDeadline(time.Now().Add(writeTimeout)); err != nil {
			return err
		}
		reply.Reset(rpcTimeout)
		_, err := conn.Write(append(req, '\n'))
		return err
	}
	poll := time.NewTicker(statusPoll)
	defer poll.Stop()
	coalesce := time.NewTimer(notifyCoalesce)
	coalesce.Stop()
	coalescing := false
	for {
		if err := send(); err != nil {
			return err
		}
		select {
		case <-ctx.Done():
			return nil
		case err := <-readErr:
			return err
		case <-reply.C:
			return errors.New("snapcast: Server.GetStatus timed out")
		case <-poll.C:
			want = true
		case <-coalesce.C:
			coalescing = false
			want = true
		case line := <-lines:
			var msg rpcMessage
			if err := json.Unmarshal(line, &msg); err != nil {
				return fmt.Errorf("snapcast: bad control message: %w", err)
			}
			switch {
			case msg.ID == nil && msg.Method != "":
				if !coalescing {
					coalescing = true
					coalesce.Reset(notifyCoalesce)
				}
			case msg.ID != nil && *msg.ID == pending:
				pending = 0
				reply.Stop()
				if msg.Error != nil {
					return fmt.Errorf("snapcast: Server.GetStatus: %s", msg.Error.Message)
				}
				var st serverStatus
				if err := json.Unmarshal(msg.Result, &st); err != nil {
					return fmt.Errorf("snapcast: bad Server.GetStatus result: %w", err)
				}
				report(st.stream(s.Stream))
			}
		}
	}
}
