package procio

import "testing"

func TestCappedBuffer(t *testing.T) {
	c := &CappedBuffer{Limit: 5}
	for _, s := range []string{" ab", "cdef", "gh"} {
		if n, err := c.Write([]byte(s)); n != len(s) || err != nil {
			t.Fatalf("Write(%q) = %d, %v", s, n, err)
		}
	}
	if got := string(c.Bytes()); got != " abcd" {
		t.Fatalf("Bytes = %q", got)
	}
	if got := c.Text(); got != "abcd" {
		t.Fatalf("Text = %q", got)
	}
}
