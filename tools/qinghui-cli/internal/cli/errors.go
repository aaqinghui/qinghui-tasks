package cli

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/url"
	"strings"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
)

// Error is a CLI failure with a stable machine code and process exit code.
// Agents branch on the code and exit code, so existing pairings must not change:
// 1 internal, 2 usage, 3 auth, 4 not found, 5 conflict, 6 rate limited,
// 7 network/timeout, 8 validation.
type Error struct {
	Code      string
	ExitCode  int
	Err       error
	RequestID string
}

func (e *Error) Error() string {
	if e.Err == nil {
		return e.Code
	}
	return e.Err.Error()
}

func (e *Error) Unwrap() error {
	return e.Err
}

// NewError builds an Error with an explicit code and exit code.
func NewError(code string, exitCode int, err error) *Error {
	return &Error{Code: code, ExitCode: exitCode, Err: err}
}

// NewUsageError reports invalid flags or arguments; it exits 2 so agents can
// distinguish bad input from a server rejection.
func NewUsageError(message string) *Error {
	return NewError("USAGE", 2, errors.New(message))
}

// MapError converts command, API, timeout and network failures into an Error.
// Known CLI errors pass through unchanged; anything unrecognized becomes
// INTERNAL with exit 1.
func MapError(err error) *Error {
	if err == nil {
		return nil
	}
	var cliErr *Error
	if errors.As(err, &cliErr) {
		return cliErr
	}
	var apiErr *api.APIError
	if errors.As(err, &apiErr) {
		return &Error{
			Code: apiErr.Code, ExitCode: exitCodeForStatus(apiErr.Status),
			Err: apiErr, RequestID: apiErr.RequestID,
		}
	}
	if errors.Is(err, context.DeadlineExceeded) {
		return NewError("TIMEOUT", 7, errors.New("请求超时"))
	}
	var urlErr *url.Error
	if errors.As(err, &urlErr) {
		return NewError("NETWORK", 7, fmt.Errorf("无法连接服务器：%v", urlErr.Err))
	}
	var netErr net.Error
	if errors.As(err, &netErr) {
		return NewError("NETWORK", 7, fmt.Errorf("网络错误：%v", netErr))
	}
	message := err.Error()
	if strings.Contains(message, "unknown command") ||
		strings.Contains(message, "unknown flag") ||
		strings.Contains(message, "required argument") {
		return NewUsageError(message)
	}
	return NewError("INTERNAL", 1, err)
}

func exitCodeForStatus(status int) int {
	// Only client-visible statuses get a dedicated code; server errors (5xx) and
	// anything else exit 1.
	switch status {
	case 401, 403:
		return 3
	case 404:
		return 4
	case 409:
		return 5
	case 429:
		return 6
	case 400, 422:
		return 8
	default:
		return 1
	}
}

// PrintError writes the error to stderr (text or a JSON envelope) and returns the
// process exit code. stdout stays reserved for command results.
func (a *App) PrintError(err error) int {
	mapped := MapError(err)
	if mapped == nil {
		return 0
	}
	if a.JSONOutput() {
		message := localizedMessage(mapped)
		payload := map[string]any{
			"ok": false,
			"error": map[string]any{
				"code": mapped.Code, "message": message,
			},
		}
		if mapped.RequestID != "" {
			payload["error"].(map[string]any)["requestId"] = mapped.RequestID
		}
		encoder := json.NewEncoder(a.Err)
		encoder.SetIndent("", "  ")
		encoder.SetEscapeHTML(false)
		_ = encoder.Encode(payload)
	} else {
		fmt.Fprintln(a.Err, "错误："+localizedMessage(mapped))
	}
	return mapped.ExitCode
}

func localizedMessage(err *Error) string {
	// These are stable server codes from docs/API.md; keep the mapping in sync
	// with the server rather than surfacing raw English messages.
	var apiErr *api.APIError
	if errors.As(err, &apiErr) {
		switch apiErr.Code {
		case "UNAUTHORIZED":
			return "登录状态无效或已过期，请重新运行 auth login begin"
		case "FORBIDDEN":
			return "当前账号没有权限执行此操作"
		case "NOT_FOUND":
			return "资源不存在或已被删除"
		case "CONFLICT":
			return "数据版本冲突，请重新查询后再试"
		case "RATE_LIMITED":
			return "请求过于频繁，请稍后再试"
		case "VALIDATION", "INVARIANT":
			return "参数校验失败：" + apiErr.Message
		case "TASK_PURGED":
			return "任务已被彻底删除，无法恢复"
		case "TASK_NOT_DELETED":
			return "任务不在最近删除中，无法彻底删除"
		case "CATEGORY_IN_USE":
			return "分类仍被任务使用，请先移动这些任务"
		case "MUTATION_REUSED":
			return "同一幂等键已用于不同内容，请换一个键"
		case "FILTER_ID_CONFLICT":
			return "筛选器编号已被其他工作区占用，请换一个幂等键"
		}
	}
	return err.Error()
}
