package api

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"
)

type APIError struct {
	Status     int
	Code       string
	Message    string
	RequestID  string
	RetryAfter time.Duration
	Raw        string
}

func (e *APIError) Error() string {
	if e.RequestID != "" {
		return fmt.Sprintf("%s（HTTP %d，requestId: %s）", e.Message, e.Status, e.RequestID)
	}
	return fmt.Sprintf("%s（HTTP %d）", e.Message, e.Status)
}

type Client struct {
	BaseURL    string
	Token      string
	DeviceID   string
	Version    string
	Command    string
	HTTPClient *http.Client
}

func NewClient(baseURL, token, deviceID, version string, timeout time.Duration) *Client {
	if timeout <= 0 {
		timeout = 20 * time.Second
	}
	return &Client{
		BaseURL: strings.TrimRight(baseURL, "/"),
		Token:   token, DeviceID: deviceID, Version: version,
		HTTPClient: &http.Client{Timeout: timeout},
	}
}

func (c *Client) WithCommand(command string) *Client {
	clone := *c
	clone.Command = command
	return &clone
}

func (c *Client) Do(
	ctx context.Context,
	method, path string,
	query url.Values,
	payload any,
	idempotencyKey string,
) ([]byte, error) {
	target, err := c.endpoint(path, query)
	if err != nil {
		return nil, err
	}
	var body io.Reader
	if payload != nil {
		raw, err := json.Marshal(payload)
		if err != nil {
			return nil, err
		}
		body = bytes.NewReader(raw)
	}
	request, err := http.NewRequestWithContext(ctx, method, target, body)
	if err != nil {
		return nil, err
	}
	request.Header.Set("Accept", "application/json")
	request.Header.Set("User-Agent", "qinghui-cli/"+c.Version)
	request.Header.Set("X-Qinghui-Client", "cli")
	request.Header.Set("X-Qinghui-Version", c.Version)
	request.Header.Set("X-Qinghui-Command", c.Command)
	request.Header.Set("X-Device-Id", c.DeviceID)
	request.Header.Set("X-Request-Id", newRequestID())
	if payload != nil {
		request.Header.Set("Content-Type", "application/json")
	}
	if c.Token != "" {
		request.Header.Set("Authorization", "Bearer "+c.Token)
	}
	if idempotencyKey != "" {
		request.Header.Set("Idempotency-Key", idempotencyKey)
	}
	response, err := c.HTTPClient.Do(request)
	if err != nil {
		return nil, err
	}
	defer response.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(response.Body, 8<<20))
	if err != nil {
		return nil, err
	}
	if response.StatusCode >= 200 && response.StatusCode < 300 {
		return raw, nil
	}
	apiErr := &APIError{Status: response.StatusCode, Raw: string(raw)}
	var envelope struct {
		Error struct {
			Code      string `json:"code"`
			Message   string `json:"message"`
			RequestID string `json:"requestId"`
		} `json:"error"`
	}
	if json.Unmarshal(raw, &envelope) == nil && envelope.Error.Code != "" {
		apiErr.Code = envelope.Error.Code
		apiErr.Message = envelope.Error.Message
		apiErr.RequestID = envelope.Error.RequestID
	} else {
		apiErr.Code = "HTTP_ERROR"
		apiErr.Message = strings.TrimSpace(string(raw))
	}
	if retryAfter := response.Header.Get("Retry-After"); retryAfter != "" {
		if seconds, parseErr := strconv.Atoi(retryAfter); parseErr == nil {
			apiErr.RetryAfter = time.Duration(seconds) * time.Second
		}
	}
	return nil, apiErr
}

func (c *Client) Get(ctx context.Context, path string, query url.Values, target any) error {
	raw, err := c.Do(ctx, http.MethodGet, path, query, nil, "")
	if err != nil {
		return err
	}
	return decode(raw, target)
}

func (c *Client) Post(ctx context.Context, path string, payload any, idempotencyKey string, target any) error {
	raw, err := c.Do(ctx, http.MethodPost, path, nil, payload, idempotencyKey)
	if err != nil {
		return err
	}
	return decode(raw, target)
}

func (c *Client) Patch(ctx context.Context, path string, payload any, target any) error {
	raw, err := c.Do(ctx, http.MethodPatch, path, nil, payload, "")
	if err != nil {
		return err
	}
	return decode(raw, target)
}

func (c *Client) Put(ctx context.Context, path string, payload any, target any) error {
	raw, err := c.Do(ctx, http.MethodPut, path, nil, payload, "")
	if err != nil {
		return err
	}
	return decode(raw, target)
}

func (c *Client) Delete(ctx context.Context, path string, query url.Values) error {
	_, err := c.Do(ctx, http.MethodDelete, path, query, nil, "")
	return err
}

func (c *Client) endpoint(path string, query url.Values) (string, error) {
	base, err := url.Parse(c.BaseURL)
	if err != nil {
		return "", fmt.Errorf("invalid server URL: %w", err)
	}
	base.Path = strings.TrimRight(base.Path, "/") + "/" + strings.TrimLeft(path, "/")
	if query != nil {
		base.RawQuery = query.Encode()
	}
	return base.String(), nil
}

func decode(raw []byte, target any) error {
	if target == nil || len(bytes.TrimSpace(raw)) == 0 {
		return nil
	}
	if err := json.Unmarshal(raw, target); err != nil {
		return fmt.Errorf("decode response: %w", err)
	}
	return nil
}

func newRequestID() string {
	raw := make([]byte, 12)
	if _, err := rand.Read(raw); err != nil {
		return fmt.Sprintf("req_%d", time.Now().UnixNano())
	}
	return "req_" + hex.EncodeToString(raw)
}

func IsAPIError(err error, code string) bool {
	var apiErr *APIError
	return errors.As(err, &apiErr) && apiErr.Code == code
}
