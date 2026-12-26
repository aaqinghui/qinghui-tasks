// Instance-admin read API behind the web console: overview metrics, user
// listing/detail and CLI invocation audit. Every handler runs behind
// adminAuthenticate and intentionally queries across workspaces, so it must not
// reuse the workspace-scoped task helpers. Date ranges and page sizes are
// bounded to keep the aggregate queries predictable on large instances.

package httpapi

import (
	"errors"
	"fmt"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

const (
	defaultAdminPageSize = 20
	maxAdminPageSize     = 100
	maxAdminRangeDays    = 90
)

type adminDateRange struct {
	From         time.Time
	End          time.Time
	FromDate     string
	ToDate       string
	TimezoneName string
}

type adminUserItem struct {
	ID            string  `json:"id"`
	Email         string  `json:"email"`
	DisplayName   string  `json:"displayName"`
	Status        string  `json:"status"`
	InstanceRole  string  `json:"instanceRole"`
	WorkspaceID   string  `json:"workspaceId"`
	WorkspaceName string  `json:"workspaceName"`
	CreatedAt     string  `json:"createdAt"`
	LastLoginAt   *string `json:"lastLoginAt"`
	LastActiveAt  *string `json:"lastActiveAt"`
	TaskCount     int64   `json:"taskCount"`
	SessionCount  int64   `json:"sessionCount"`
	CLICallCount  int64   `json:"cliCallCount"`
}

type adminAuditItem struct {
	ID            string `json:"id"`
	OccurredAt    string `json:"occurredAt"`
	RequestID     string `json:"requestId"`
	UserID        string `json:"userId"`
	UserEmail     string `json:"userEmail"`
	WorkspaceID   string `json:"workspaceId"`
	DeviceID      string `json:"deviceId"`
	ClientKind    string `json:"clientKind"`
	ClientVersion string `json:"clientVersion"`
	Command       string `json:"command"`
	Method        string `json:"method"`
	Route         string `json:"route"`
	StatusCode    int    `json:"statusCode"`
	ErrorCode     string `json:"errorCode"`
	DurationMs    int64  `json:"durationMs"`
}

func (s *Server) adminOverview(w http.ResponseWriter, r *http.Request) {
	dateRange, err := s.parseAdminDateRange(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", err.Error())
		return
	}
	var totalUsers, newUsers, disabledUsers int64
	if err := s.DB.Model(&store.User{}).Count(&totalUsers).Error; err != nil {
		internalError(w, err)
		return
	}
	if err := s.DB.Model(&store.User{}).
		Where("created_at >= ? AND created_at < ?", dateRange.From, dateRange.End).
		Count(&newUsers).Error; err != nil {
		internalError(w, err)
		return
	}
	if err := s.DB.Model(&store.User{}).Where("status <> ?", "active").Count(&disabledUsers).Error; err != nil {
		internalError(w, err)
		return
	}
	var activeUsers int64
	if err := s.DB.Model(&store.AuditEvent{}).
		Where("occurred_at >= ? AND occurred_at < ? AND user_id <> ''", dateRange.From, dateRange.End).
		Distinct("user_id").Count(&activeUsers).Error; err != nil {
		internalError(w, err)
		return
	}
	var cliCalls, successfulCalls, activeDevices int64
	if err := s.DB.Model(&store.AuditEvent{}).
		Where("client_kind = ? AND occurred_at >= ? AND occurred_at < ?", "cli", dateRange.From, dateRange.End).
		Count(&cliCalls).Error; err != nil {
		internalError(w, err)
		return
	}
	if err := s.DB.Model(&store.AuditEvent{}).
		Where("client_kind = ? AND occurred_at >= ? AND occurred_at < ? AND status_code < 400", "cli", dateRange.From, dateRange.End).
		Count(&successfulCalls).Error; err != nil {
		internalError(w, err)
		return
	}
	if err := s.DB.Model(&store.AuditEvent{}).
		Where("client_kind = ? AND occurred_at >= ? AND occurred_at < ? AND device_id <> ''", "cli", dateRange.From, dateRange.End).
		Distinct("device_id").Count(&activeDevices).Error; err != nil {
		internalError(w, err)
		return
	}
	var durations []int64
	// Percentiles use at most the newest 10000 calls to bound memory; totals
	// above still count every call in the range.
	if err := s.DB.Model(&store.AuditEvent{}).
		Where("client_kind = ? AND occurred_at >= ? AND occurred_at < ?", "cli", dateRange.From, dateRange.End).
		Order("occurred_at DESC").Limit(10000).Pluck("duration_ms", &durations).Error; err != nil {
		internalError(w, err)
		return
	}
	sort.Slice(durations, func(i, j int) bool { return durations[i] < durations[j] })
	successRate := 0.0
	if cliCalls > 0 {
		successRate = float64(successfulCalls) / float64(cliCalls)
	}
	registrations, err := s.adminRegistrationSeries(dateRange)
	if err != nil {
		internalError(w, err)
		return
	}
	cliSeries, err := s.adminCLISeries(dateRange)
	if err != nil {
		internalError(w, err)
		return
	}
	var recentErrors []adminAuditItem
	var events []store.AuditEvent
	if err := s.DB.Where(
		"client_kind = ? AND status_code >= 400 AND occurred_at >= ? AND occurred_at < ?",
		"cli", dateRange.From, dateRange.End,
	).Order("occurred_at DESC").Limit(10).Find(&events).Error; err != nil {
		internalError(w, err)
		return
	}
	emails, _ := s.adminUserEmails(events)
	for _, event := range events {
		recentErrors = append(recentErrors, adminAuditItemFromStore(event, emails[event.UserID]))
	}
	if recentErrors == nil {
		recentErrors = []adminAuditItem{}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"range": map[string]string{
			"from": dateRange.FromDate, "to": dateRange.ToDate, "timezone": dateRange.TimezoneName,
		},
		"users": map[string]any{
			"total": totalUsers, "new": newUsers, "active": activeUsers, "disabled": disabledUsers,
		},
		"cli": map[string]any{
			"calls": cliCalls, "successRate": successRate,
			"p50DurationMs": percentile(durations, 0.50),
			"p95DurationMs": percentile(durations, 0.95),
			"activeDevices": activeDevices,
		},
		"series": map[string]any{
			"registrations": registrations,
			"cliCalls":      cliSeries,
		},
		"recentErrors": recentErrors,
	})
}

func (s *Server) adminUsers(w http.ResponseWriter, r *http.Request) {
	page, pageSize := adminPage(r)
	query := s.DB.Model(&store.User{})
	if value := strings.TrimSpace(r.URL.Query().Get("query")); value != "" {
		pattern := "%" + strings.ToLower(value) + "%"
		query = query.Where("LOWER(email) LIKE ? OR LOWER(display_name) LIKE ?", pattern, pattern)
	}
	if value := strings.TrimSpace(r.URL.Query().Get("status")); value != "" {
		if value != "active" && value != "disabled" {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid status filter")
			return
		}
		if value == "active" {
			query = query.Where("status = ?", "active")
		} else {
			query = query.Where("status <> ?", "active")
		}
	}
	if value := strings.TrimSpace(r.URL.Query().Get("role")); value != "" {
		if value != store.InstanceRoleUser && value != store.InstanceRoleAdmin {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid role filter")
			return
		}
		query = query.Where("instance_role = ?", value)
	}
	if raw := strings.TrimSpace(r.URL.Query().Get("from")); raw != "" {
		from, err := time.ParseInLocation("2006-01-02", raw, s.Config.Timezone)
		if err != nil {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid from date")
			return
		}
		query = query.Where("created_at >= ?", from.UTC())
	}
	if raw := strings.TrimSpace(r.URL.Query().Get("to")); raw != "" {
		to, err := time.ParseInLocation("2006-01-02", raw, s.Config.Timezone)
		if err != nil {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid to date")
			return
		}
		query = query.Where("created_at < ?", to.AddDate(0, 0, 1).UTC())
	}
	var total int64
	if err := query.Count(&total).Error; err != nil {
		internalError(w, err)
		return
	}
	var users []store.User
	if err := query.Order("created_at DESC").Offset((page - 1) * pageSize).
		Limit(pageSize).Find(&users).Error; err != nil {
		internalError(w, err)
		return
	}
	items := make([]adminUserItem, 0, len(users))
	for _, user := range users {
		item, err := s.adminUserItem(user)
		if err != nil {
			internalError(w, err)
			return
		}
		items = append(items, item)
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"items": items, "page": page, "pageSize": pageSize, "total": total,
	})
}

func (s *Server) adminUserDetail(w http.ResponseWriter, r *http.Request) {
	id := strings.TrimSpace(r.PathValue("id"))
	if id == "" {
		writeError(w, http.StatusBadRequest, "VALIDATION", "user id is required")
		return
	}
	var user store.User
	if err := s.DB.Where("id = ?", id).First(&user).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusNotFound, "NOT_FOUND", "User not found")
		} else {
			internalError(w, err)
		}
		return
	}
	item, err := s.adminUserItem(user)
	if err != nil {
		internalError(w, err)
		return
	}
	var sessions []store.AuthSession
	if err := s.DB.Where("user_id = ?", user.ID).Order("created_at DESC").Limit(10).Find(&sessions).Error; err != nil {
		internalError(w, err)
		return
	}
	var events []store.AuditEvent
	if err := s.DB.Where("user_id = ?", user.ID).Order("occurred_at DESC").Limit(10).Find(&events).Error; err != nil {
		internalError(w, err)
		return
	}
	emails := map[string]string{user.ID: user.Email}
	auditItems := make([]adminAuditItem, 0, len(events))
	for _, event := range events {
		auditItems = append(auditItems, adminAuditItemFromStore(event, emails[event.UserID]))
	}
	sessionItems := make([]map[string]any, 0, len(sessions))
	for _, session := range sessions {
		sessionItems = append(sessionItems, map[string]any{
			"id": session.ID, "deviceId": session.DeviceID, "deviceName": session.DeviceName,
			"createdAt":  session.CreatedAt.UTC().Format(time.RFC3339),
			"lastUsedAt": nullableTime(session.LastUsedAt),
			"expiresAt":  session.ExpiresAt.UTC().Format(time.RFC3339),
			"revokedAt":  nullableTime(session.RevokedAt),
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"user": item, "sessions": sessionItems, "recentAudit": auditItems,
	})
}

func (s *Server) adminCLIInvocations(w http.ResponseWriter, r *http.Request) {
	dateRange, err := s.parseAdminDateRange(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", err.Error())
		return
	}
	page, pageSize := adminPage(r)
	query := s.DB.Model(&store.AuditEvent{}).
		Where("client_kind = ? AND occurred_at >= ? AND occurred_at < ?", "cli", dateRange.From, dateRange.End)
	if value := strings.TrimSpace(r.URL.Query().Get("userId")); value != "" {
		query = query.Where("user_id = ?", value)
	}
	if value := strings.TrimSpace(r.URL.Query().Get("deviceId")); value != "" {
		query = query.Where("device_id = ?", value)
	}
	if value := strings.TrimSpace(r.URL.Query().Get("command")); value != "" {
		query = query.Where("command = ?", value)
	}
	if value := strings.TrimSpace(r.URL.Query().Get("status")); value != "" {
		switch value {
		case "success":
			query = query.Where("status_code < 400")
		case "error":
			query = query.Where("status_code >= 400")
		default:
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid status filter")
			return
		}
	}
	if value := strings.TrimSpace(r.URL.Query().Get("statusCode")); value != "" {
		code, parseErr := strconv.Atoi(value)
		if parseErr != nil {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid statusCode filter")
			return
		}
		query = query.Where("status_code = ?", code)
	}
	if value := strings.TrimSpace(r.URL.Query().Get("errorCode")); value != "" {
		query = query.Where("error_code = ?", value)
	}
	var total int64
	if err := query.Count(&total).Error; err != nil {
		internalError(w, err)
		return
	}
	var events []store.AuditEvent
	if err := query.Order("occurred_at DESC").Offset((page - 1) * pageSize).
		Limit(pageSize).Find(&events).Error; err != nil {
		internalError(w, err)
		return
	}
	emails, err := s.adminUserEmails(events)
	if err != nil {
		internalError(w, err)
		return
	}
	items := make([]adminAuditItem, 0, len(events))
	for _, event := range events {
		items = append(items, adminAuditItemFromStore(event, emails[event.UserID]))
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"items": items, "page": page, "pageSize": pageSize, "total": total,
	})
}

func (s *Server) adminMetaFilters(w http.ResponseWriter, r *http.Request) {
	var commands, devices, versions, errorCodes []string
	const queryLimit = 200
	if err := s.DB.Model(&store.AuditEvent{}).Where("client_kind = ? AND command <> ''", "cli").
		Distinct().Order("command").Limit(queryLimit).Pluck("command", &commands).Error; err != nil {
		internalError(w, err)
		return
	}
	if err := s.DB.Model(&store.AuditEvent{}).Where("client_kind = ? AND device_id <> ''", "cli").
		Distinct().Order("device_id").Limit(queryLimit).Pluck("device_id", &devices).Error; err != nil {
		internalError(w, err)
		return
	}
	if err := s.DB.Model(&store.AuditEvent{}).Where("client_kind = ? AND client_version <> ''", "cli").
		Distinct().Order("client_version").Limit(queryLimit).Pluck("client_version", &versions).Error; err != nil {
		internalError(w, err)
		return
	}
	if err := s.DB.Model(&store.AuditEvent{}).Where("client_kind = ? AND error_code <> ''", "cli").
		Distinct().Order("error_code").Limit(queryLimit).Pluck("error_code", &errorCodes).Error; err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"commands": emptyStrings(commands), "devices": emptyStrings(devices),
		"versions": emptyStrings(versions), "errorCodes": emptyStrings(errorCodes),
	})
}

func (s *Server) adminUserItem(user store.User) (adminUserItem, error) {
	var member store.WorkspaceMember
	if err := s.DB.Where("user_id = ?", user.ID).Order("created_at").First(&member).Error; err != nil {
		return adminUserItem{}, err
	}
	var workspace store.Workspace
	if err := s.DB.Where("id = ?", member.WorkspaceID).First(&workspace).Error; err != nil {
		return adminUserItem{}, err
	}
	now := time.Now().UTC()
	var taskCount, sessionCount, cliCallCount int64
	if err := s.DB.Model(&store.Task{}).
		Where("workspace_id = ? AND deleted_at IS NULL", workspace.ID).
		Count(&taskCount).Error; err != nil {
		return adminUserItem{}, err
	}
	if err := s.DB.Model(&store.AuthSession{}).
		Where("user_id = ? AND revoked_at IS NULL AND expires_at > ?", user.ID, now).
		Count(&sessionCount).Error; err != nil {
		return adminUserItem{}, err
	}
	if err := s.DB.Model(&store.AuditEvent{}).
		Where("user_id = ? AND client_kind = ?", user.ID, "cli").
		Count(&cliCallCount).Error; err != nil {
		return adminUserItem{}, err
	}
	var latest struct{ OccurredAt time.Time }
	_ = s.DB.Model(&store.AuditEvent{}).
		Select("occurred_at").Where("user_id = ?", user.ID).
		Order("occurred_at DESC").Limit(1).Scan(&latest).Error
	lastActive := (*string)(nil)
	if !latest.OccurredAt.IsZero() {
		value := latest.OccurredAt.UTC().Format(time.RFC3339)
		lastActive = &value
	}
	return adminUserItem{
		ID: user.ID, Email: user.Email, DisplayName: user.DisplayName,
		Status: user.Status, InstanceRole: user.InstanceRole,
		WorkspaceID: workspace.ID, WorkspaceName: workspace.Name,
		CreatedAt:   user.CreatedAt.UTC().Format(time.RFC3339),
		LastLoginAt: nullableTime(user.LastLoginAt), LastActiveAt: lastActive,
		TaskCount: taskCount, SessionCount: sessionCount, CLICallCount: cliCallCount,
	}, nil
}

func (s *Server) adminUserEmails(events []store.AuditEvent) (map[string]string, error) {
	ids := map[string]struct{}{}
	for _, event := range events {
		if event.UserID != "" {
			ids[event.UserID] = struct{}{}
		}
	}
	if len(ids) == 0 {
		return map[string]string{}, nil
	}
	idList := make([]string, 0, len(ids))
	for id := range ids {
		idList = append(idList, id)
	}
	var users []store.User
	if err := s.DB.Where("id IN ?", idList).Find(&users).Error; err != nil {
		return nil, err
	}
	result := make(map[string]string, len(users))
	for _, user := range users {
		result[user.ID] = user.Email
	}
	return result, nil
}

func adminAuditItemFromStore(event store.AuditEvent, email string) adminAuditItem {
	return adminAuditItem{
		ID: event.ID, OccurredAt: event.OccurredAt.UTC().Format(time.RFC3339),
		RequestID: event.RequestID, UserID: event.UserID, UserEmail: email,
		WorkspaceID: event.WorkspaceID, DeviceID: event.DeviceID,
		ClientKind: event.ClientKind, ClientVersion: event.ClientVersion,
		Command: event.Command, Method: event.Method, Route: event.Route,
		StatusCode: event.StatusCode, ErrorCode: event.ErrorCode, DurationMs: event.DurationMs,
	}
}

func (s *Server) parseAdminDateRange(r *http.Request) (adminDateRange, error) {
	now := time.Now().In(s.Config.Timezone)
	from := now.AddDate(0, 0, -6)
	to := now
	if raw := strings.TrimSpace(r.URL.Query().Get("from")); raw != "" {
		parsed, err := time.ParseInLocation("2006-01-02", raw, s.Config.Timezone)
		if err != nil {
			return adminDateRange{}, fmt.Errorf("invalid from date")
		}
		from = parsed
	}
	if raw := strings.TrimSpace(r.URL.Query().Get("to")); raw != "" {
		parsed, err := time.ParseInLocation("2006-01-02", raw, s.Config.Timezone)
		if err != nil {
			return adminDateRange{}, fmt.Errorf("invalid to date")
		}
		to = parsed
	}
	from = time.Date(from.Year(), from.Month(), from.Day(), 0, 0, 0, 0, s.Config.Timezone)
	to = time.Date(to.Year(), to.Month(), to.Day(), 0, 0, 0, 0, s.Config.Timezone)
	if to.Before(from) {
		return adminDateRange{}, fmt.Errorf("to date must not be before from date")
	}
	// Cap the window so overview aggregates cannot scan an unbounded audit table.
	if to.Sub(from) > time.Duration(maxAdminRangeDays-1)*24*time.Hour {
		return adminDateRange{}, fmt.Errorf("date range must not exceed %d days", maxAdminRangeDays)
	}
	return adminDateRange{
		From: from.UTC(), End: to.AddDate(0, 0, 1).UTC(),
		FromDate: from.Format("2006-01-02"), ToDate: to.Format("2006-01-02"),
		TimezoneName: s.Config.TimezoneName,
	}, nil
}

func (s *Server) adminRegistrationSeries(dateRange adminDateRange) ([]map[string]any, error) {
	var users []struct{ CreatedAt time.Time }
	if err := s.DB.Model(&store.User{}).
		Select("created_at").Where("created_at >= ? AND created_at < ?", dateRange.From, dateRange.End).
		Find(&users).Error; err != nil {
		return nil, err
	}
	counts := map[string]int{}
	for _, user := range users {
		counts[user.CreatedAt.In(s.Config.Timezone).Format("2006-01-02")]++
	}
	days := adminDayKeys(dateRange.FromDate, dateRange.ToDate)
	result := make([]map[string]any, 0, len(days))
	for _, day := range days {
		result = append(result, map[string]any{"date": day, "count": counts[day]})
	}
	return result, nil
}

type adminCLIDay struct {
	OccurredDate string
	Calls        int64
	Errors       int64
}

func (s *Server) adminCLISeries(dateRange adminDateRange) ([]map[string]any, error) {
	var rows []adminCLIDay
	if err := s.DB.Model(&store.AuditEvent{}).
		Select("occurred_date, count(*) as calls, sum(case when status_code >= 400 then 1 else 0 end) as errors").
		Where("client_kind = ? AND occurred_at >= ? AND occurred_at < ?", "cli", dateRange.From, dateRange.End).
		Group("occurred_date").Order("occurred_date").Scan(&rows).Error; err != nil {
		return nil, err
	}
	byDay := map[string]adminCLIDay{}
	for _, row := range rows {
		byDay[row.OccurredDate] = row
	}
	days := adminDayKeys(dateRange.FromDate, dateRange.ToDate)
	result := make([]map[string]any, 0, len(days))
	for _, day := range days {
		row := byDay[day]
		result = append(result, map[string]any{"date": day, "count": row.Calls, "errors": row.Errors})
	}
	return result, nil
}

func adminDayKeys(from, to string) []string {
	start, _ := time.Parse("2006-01-02", from)
	end, _ := time.Parse("2006-01-02", to)
	var days []string
	for current := start; !current.After(end); current = current.AddDate(0, 0, 1) {
		days = append(days, current.Format("2006-01-02"))
	}
	return days
}

func adminPage(r *http.Request) (int, int) {
	page, _ := strconv.Atoi(r.URL.Query().Get("page"))
	if page < 1 {
		page = 1
	}
	pageSize, _ := strconv.Atoi(r.URL.Query().Get("pageSize"))
	if pageSize < 1 {
		pageSize = defaultAdminPageSize
	}
	// The console cannot ask for more than the cap; out-of-range values are
	// clamped rather than rejected so old clients keep working.
	if pageSize > maxAdminPageSize {
		pageSize = maxAdminPageSize
	}
	return page, pageSize
}

func percentile(values []int64, fraction float64) int64 {
	if len(values) == 0 {
		return 0
	}
	index := int(float64(len(values)-1) * fraction)
	return values[index]
}

func nullableTime(value *time.Time) *string {
	if value == nil {
		return nil
	}
	formatted := value.UTC().Format(time.RFC3339)
	return &formatted
}

func emptyStrings(values []string) []string {
	if values == nil {
		return []string{}
	}
	return values
}
