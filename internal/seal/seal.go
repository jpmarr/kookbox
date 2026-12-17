// Package seal encrypts small secrets at rest with AES-256-GCM.
package seal

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"encoding/base64"
	"errors"
	"fmt"
	"log/slog"
	"strings"
)

// KeySize is the key length in bytes.
const KeySize = 32

// ErrOpen means a sealed value was tampered with, sealed under another key, or bound to other associated data.
var ErrOpen = errors.New("seal: cannot open")

// Key seals and opens values. The zero Key is unusable.
type Key struct {
	aead cipher.AEAD
}

// ParseKey decodes a base64 key of KeySize bytes.
func ParseKey(s string) (Key, error) {
	raw, err := base64.StdEncoding.DecodeString(strings.TrimSpace(s))
	if err != nil || len(raw) != KeySize {
		return Key{}, fmt.Errorf("seal: want %d bytes, base64", KeySize)
	}
	return NewKey(raw)
}

// NewKey wraps raw key bytes.
func NewKey(raw []byte) (Key, error) {
	if len(raw) != KeySize {
		return Key{}, fmt.Errorf("seal: want a %d-byte key", KeySize)
	}
	block, err := aes.NewCipher(raw)
	if err != nil {
		return Key{}, err
	}
	aead, err := cipher.NewGCM(block)
	if err != nil {
		return Key{}, err
	}
	return Key{aead: aead}, nil
}

// GenerateKey returns a fresh random key, base64 encoded.
func GenerateKey() string {
	raw := make([]byte, KeySize)
	_, _ = rand.Read(raw)
	return base64.StdEncoding.EncodeToString(raw)
}

// Valid reports whether the key can be used.
func (k Key) Valid() bool { return k.aead != nil }

// Seal encrypts plaintext bound to ad under a fresh random nonce.
func (k Key) Seal(plaintext []byte, ad string) ([]byte, error) {
	if k.aead == nil {
		return nil, errors.New("seal: no key")
	}
	nonce := make([]byte, k.aead.NonceSize(), k.aead.NonceSize()+len(plaintext)+k.aead.Overhead())
	if _, err := rand.Read(nonce); err != nil {
		return nil, err
	}
	return k.aead.Seal(nonce, nonce, plaintext, []byte(ad)), nil
}

// Open decrypts a value sealed with the same key and ad.
func (k Key) Open(sealed []byte, ad string) ([]byte, error) {
	if k.aead == nil {
		return nil, errors.New("seal: no key")
	}
	n := k.aead.NonceSize()
	if len(sealed) < n+k.aead.Overhead() {
		return nil, ErrOpen
	}
	out, err := k.aead.Open(nil, sealed[:n], sealed[n:], []byte(ad))
	if err != nil {
		return nil, ErrOpen
	}
	return out, nil
}

// String hides the key.
func (Key) String() string { return "REDACTED" }

// GoString hides the key from %#v.
func (Key) GoString() string { return "REDACTED" }

// LogValue hides the key from slog.
func (Key) LogValue() slog.Value { return slog.StringValue("REDACTED") }
