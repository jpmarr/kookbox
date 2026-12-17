package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"net/url"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestChallengeIsS256OfVerifier(t *testing.T) {
	v := newVerifier()
	if len(v) < 43 || len(v) > 128 {
		t.Fatalf("verifier length %d outside 43..128", len(v))
	}
	sum := sha256.Sum256([]byte(v))
	if got, want := challenge(v), base64.RawURLEncoding.EncodeToString(sum[:]); got != want {
		t.Fatalf("challenge = %q, want %q", got, want)
	}
}

func TestAuthorizeLinkCarriesPKCEAndNoSecret(t *testing.T) {
	u, err := url.Parse(authorizeLink("cid", "verifier", "st"))
	if err != nil {
		t.Fatal(err)
	}
	q := u.Query()
	for k, want := range map[string]string{
		"client_id": "cid", "redirect_uri": redirectURI, "code_challenge_method": "S256",
		"code_challenge": challenge("verifier"), "state": "st", "scope": scopes,
	} {
		if q.Get(k) != want {
			t.Errorf("%s = %q, want %q", k, q.Get(k), want)
		}
	}
	if q.Has("client_secret") {
		t.Error("authorize link must not carry a client secret")
	}
}

func TestTokenStoreRoundTripAndTamper(t *testing.T) {
	key := bytes.Repeat([]byte{7}, 32)
	s := tokenStore{path: filepath.Join(t.TempDir(), "token.db"), key: key}
	want := token{AccessToken: "a", RefreshToken: "r", Expiry: time.Unix(1, 0).UTC()}
	if err := s.save(want); err != nil {
		t.Fatal(err)
	}
	raw, _ := os.ReadFile(s.path)
	if bytes.Contains(raw, []byte(`"r"`)) {
		t.Fatal("refresh token stored in plaintext")
	}
	got, err := s.load()
	if err != nil || got != want {
		t.Fatalf("load = %+v, %v", got, err)
	}
	raw[len(raw)-1] ^= 1
	os.WriteFile(s.path, raw, 0o600)
	if _, err := s.load(); err == nil {
		t.Fatal("tampered store decrypted")
	}
	s.key = bytes.Repeat([]byte{8}, 32)
	if _, err := s.load(); err == nil {
		t.Fatal("wrong key decrypted")
	}
}

func TestLoadEnvFileDoesNotOverride(t *testing.T) {
	p := filepath.Join(t.TempDir(), ".env.local")
	os.WriteFile(p, []byte("# c\nSPIKE_A=from-file\nexport SPIKE_B=\"quoted\"\n"), 0o600)
	t.Setenv("SPIKE_A", "from-env")
	t.Setenv("SPIKE_B", "")
	os.Unsetenv("SPIKE_B")
	if err := loadEnvFile(p); err != nil {
		t.Fatal(err)
	}
	if os.Getenv("SPIKE_A") != "from-env" || os.Getenv("SPIKE_B") != "quoted" {
		t.Fatalf("A=%q B=%q", os.Getenv("SPIKE_A"), os.Getenv("SPIKE_B"))
	}
}

func TestGeneratedKeyGoesOnItsOwnLine(t *testing.T) {
	p := filepath.Join(t.TempDir(), ".env.local")
	os.WriteFile(p, []byte("SPIKE_ID=abc"), 0o600)
	t.Setenv("KOOKBOX_SECRET_KEY", "")
	os.Unsetenv("KOOKBOX_SECRET_KEY")
	key, err := secretKey(p)
	if err != nil {
		t.Fatal(err)
	}
	os.Unsetenv("KOOKBOX_SECRET_KEY")
	t.Setenv("SPIKE_ID", "")
	os.Unsetenv("SPIKE_ID")
	if err := loadEnvFile(p); err != nil {
		t.Fatal(err)
	}
	again, err := secretKey(p)
	if err != nil || !bytes.Equal(key, again) || os.Getenv("SPIKE_ID") != "abc" {
		t.Fatalf("key not reloaded or id corrupted: id=%q err=%v", os.Getenv("SPIKE_ID"), err)
	}
}

func TestPollIntervalTightensNearEnd(t *testing.T) {
	if pollInterval(3*time.Minute) <= pollInterval(10*time.Second) || pollInterval(10*time.Second) <= pollInterval(time.Second) {
		t.Fatal("poll interval must shrink as the end approaches")
	}
	if pollInterval(time.Second) > time.Second {
		t.Fatal("final approach must poll at least once a second")
	}
}

func TestQuotaExceededIsNotRetried(t *testing.T) {
	quota := &apiError{Status: 429, Body: `{"error":{"status":429,"reason":"QUOTA_EXCEEDED"}}`}
	if !isQuotaExceeded(quota) || isQuotaExceeded(&apiError{Status: 429, Body: "{}"}) || isQuotaExceeded(errors.New("x")) {
		t.Fatal("quota detection wrong")
	}
	if retryAfter("7") != 7*time.Second || retryAfter("") != time.Second {
		t.Fatal("retryAfter wrong")
	}
}
