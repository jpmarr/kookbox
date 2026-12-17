package seal

import (
	"bytes"
	"errors"
	"fmt"
	"testing"
)

func mustKey(t *testing.T) Key {
	t.Helper()
	k, err := ParseKey(GenerateKey())
	if err != nil {
		t.Fatal(err)
	}
	return k
}

func TestRoundTrip(t *testing.T) {
	k := mustKey(t)
	sealed, err := k.Seal([]byte("refresh-token-value"), "ad")
	if err != nil {
		t.Fatal(err)
	}
	if bytes.Contains(sealed, []byte("refresh-token-value")) {
		t.Fatal("plaintext visible in sealed value")
	}
	got, err := k.Open(sealed, "ad")
	if err != nil || string(got) != "refresh-token-value" {
		t.Fatalf("Open = %q, %v", got, err)
	}
}

func TestFreshNonces(t *testing.T) {
	k := mustKey(t)
	a, _ := k.Seal([]byte("x"), "ad")
	b, _ := k.Seal([]byte("x"), "ad")
	if bytes.Equal(a, b) {
		t.Fatal("two seals of the same value are identical")
	}
}

func TestOpenRejects(t *testing.T) {
	k := mustKey(t)
	sealed, _ := k.Seal([]byte("secret"), "ad")
	tampered := bytes.Clone(sealed)
	tampered[len(tampered)-1] ^= 1
	cases := map[string]func() ([]byte, error){
		"tampered":  func() ([]byte, error) { return k.Open(tampered, "ad") },
		"wrong ad":  func() ([]byte, error) { return k.Open(sealed, "other") },
		"wrong key": func() ([]byte, error) { return mustKey(t).Open(sealed, "ad") },
		"short":     func() ([]byte, error) { return k.Open(sealed[:5], "ad") },
	}
	for name, open := range cases {
		if _, err := open(); !errors.Is(err, ErrOpen) {
			t.Errorf("%s: err = %v, want ErrOpen", name, err)
		}
	}
}

func TestParseKey(t *testing.T) {
	for _, bad := range []string{"", "not base64!", "c2hvcnQ="} {
		if _, err := ParseKey(bad); err == nil {
			t.Errorf("ParseKey(%q) succeeded", bad)
		}
	}
}

func TestZeroKey(t *testing.T) {
	var k Key
	if k.Valid() {
		t.Fatal("zero key is valid")
	}
	if _, err := k.Seal([]byte("x"), ""); err == nil {
		t.Fatal("zero key sealed")
	}
}

func TestKeyHidden(t *testing.T) {
	k := mustKey(t)
	for _, s := range []string{fmt.Sprint(k), fmt.Sprintf("%#v", k), fmt.Sprintf("%+v", k)} {
		if s != "REDACTED" {
			t.Errorf("formatted key = %q", s)
		}
	}
}
