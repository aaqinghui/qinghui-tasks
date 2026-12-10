// Package secure encrypts small secrets at rest with AES-256-GCM. The key is
// derived from the instance secret, so ciphertext is only readable by a server
// configured with the same secret. Empty values pass through unchanged.
package secure

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"io"
)

// Box encrypts and decrypts with one fixed key. It is safe for concurrent use.
type Box struct {
	key [32]byte
}

// New derives a 256-bit key from the instance secret material. The derivation is
// deliberately simple because the secret is high-entropy; it must stay stable or
// existing encrypted credentials become unreadable.
func New(material string) *Box {
	return &Box{key: sha256.Sum256([]byte(material))}
}

// Encrypt returns a base64 nonce+ciphertext string, or "" for an empty input.
// Two encryptions of the same plaintext differ because the nonce is random.
func (b *Box) Encrypt(plain string) (string, error) {
	if plain == "" {
		return "", nil
	}
	block, err := aes.NewCipher(b.key[:])
	if err != nil {
		return "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return "", err
	}
	sealed := gcm.Seal(nonce, nonce, []byte(plain), nil)
	return base64.RawStdEncoding.EncodeToString(sealed), nil
}

// Decrypt reverses Encrypt and fails on a malformed value or on a key mismatch,
// which is how a rotated instance secret surfaces.
func (b *Box) Decrypt(encoded string) (string, error) {
	if encoded == "" {
		return "", nil
	}
	payload, err := base64.RawStdEncoding.DecodeString(encoded)
	if err != nil {
		return "", err
	}
	block, err := aes.NewCipher(b.key[:])
	if err != nil {
		return "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", err
	}
	if len(payload) < gcm.NonceSize() {
		return "", errors.New("encrypted secret is malformed")
	}
	nonce, ciphertext := payload[:gcm.NonceSize()], payload[gcm.NonceSize():]
	plain, err := gcm.Open(nil, nonce, ciphertext, nil)
	if err != nil {
		return "", err
	}
	return string(plain), nil
}
