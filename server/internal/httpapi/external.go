// Workspace-scoped external calendar subscriptions (ICS/WebCal/CalDAV).
// Credentials and URLs are encrypted at rest and only normalized, expanded
// occurrences are exposed; external events never enter the task table, the
// matrix/today counts or the task sync oplog. A failed refresh degrades into a
// subscription status and message, it does not break task reads.

package httpapi

import (
	"errors"
	"net/http"
	"net/url"
	"sort"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/secure"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

func (s *Server) listExternalSubscriptions(w http.ResponseWriter, r *http.Request) {
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var subscriptions []store.ExternalSubscription
	if err := s.DB.Preload("Calendars").
		Where("workspace_id = ?", workspace.ID).
		Order("created_at").Find(&subscriptions).Error; err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"subscriptions": s.externalSubscriptionMaps(subscriptions),
	})
}

func (s *Server) createExternalSubscription(w http.ResponseWriter, r *http.Request) {
	var payload externalCreateRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	kind := strings.ToLower(strings.TrimSpace(payload.Kind))
	if kind != "ics" && kind != "caldav" {
		writeError(w, http.StatusBadRequest, "VALIDATION", "kind must be ics or caldav")
		return
	}
	endpoint := strings.TrimSpace(payload.URL)
	// webcal:// is a display scheme; the fetch pipeline only speaks http(s).
	if kind == "ics" && strings.HasPrefix(strings.ToLower(endpoint), "webcal://") {
		endpoint = "https://" + endpoint[len("webcal://"):]
	}
	parsed, parseErr := url.Parse(endpoint)
	if parseErr != nil || (parsed.Scheme != "http" && parsed.Scheme != "https") {
		writeError(w, http.StatusBadRequest, "VALIDATION", "subscription URL must use http, https or webcal")
		return
	}
	enabled := true
	if payload.Enabled != nil {
		enabled = *payload.Enabled
	}
	name := strings.TrimSpace(payload.Name)
	if name == "" {
		name = parsed.Host
	}
	color := normalizeColor(payload.Color)
	secret, err := s.External.Box.Encrypt(payload.Password)
	if err != nil {
		internalError(w, err)
		return
	}
	encryptedURL, err := encryptExternalValue(s.External.Box, endpoint)
	if err != nil {
		internalError(w, err)
		return
	}
	now := time.Now().UTC()
	subscription := store.ExternalSubscription{
		ID: newID("sub"), WorkspaceID: workspace.ID, Kind: kind, Name: name,
		URLEncrypted: encryptedURL, Username: strings.TrimSpace(payload.Username), SecretEnc: secret,
		Color: color, Enabled: enabled, Status: "pending", CreatedAt: now, UpdatedAt: now,
	}
	if err := s.DB.Create(&subscription).Error; err != nil {
		internalError(w, err)
		return
	}
	if enabled {
		// First sync is best-effort: a slow or unreachable feed must not fail the
		// create, and the background sync will retry it later.
		_ = s.External.SyncSubscription(r.Context(), workspace.ID, subscription.ID)
	}
	if err := s.DB.Preload("Calendars").Where("id = ?", subscription.ID).First(&subscription).Error; err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{
		"subscription": s.externalSubscriptionMap(subscription),
	})
}

func (s *Server) patchExternalSubscription(w http.ResponseWriter, r *http.Request) {
	var payload externalPatchRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	id, _ := requiredID(r, "id")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var subscription store.ExternalSubscription
	if err := s.DB.Where("workspace_id = ? AND id = ?", workspace.ID, id).First(&subscription).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Subscription not found")
		} else {
			internalError(w, err)
		}
		return
	}
	needsSync := false
	if payload.Name != nil {
		subscription.Name = strings.TrimSpace(*payload.Name)
	}
	if payload.Color != nil {
		subscription.Color = normalizeColor(*payload.Color)
	}
	if payload.Enabled != nil {
		subscription.Enabled = *payload.Enabled
		needsSync = *payload.Enabled
	}
	if payload.URL != nil {
		endpoint := strings.TrimSpace(*payload.URL)
		if strings.HasPrefix(strings.ToLower(endpoint), "webcal://") {
			endpoint = "https://" + endpoint[len("webcal://"):]
		}
		parsed, parseErr := url.Parse(endpoint)
		if parseErr != nil || (parsed.Scheme != "http" && parsed.Scheme != "https") {
			writeError(w, http.StatusBadRequest, "VALIDATION", "subscription URL must use http, https or webcal")
			return
		}
		encrypted, encryptErr := encryptExternalValue(s.External.Box, endpoint)
		if encryptErr != nil {
			internalError(w, encryptErr)
			return
		}
		subscription.URLEncrypted = encrypted
		needsSync = true
	}
	if payload.Username != nil {
		subscription.Username = strings.TrimSpace(*payload.Username)
		needsSync = true
	}
	if payload.Password != nil {
		secret, encryptErr := s.External.Box.Encrypt(*payload.Password)
		if encryptErr != nil {
			internalError(w, encryptErr)
			return
		}
		subscription.SecretEnc = secret
		needsSync = true
	}
	subscription.UpdatedAt = time.Now().UTC()
	if err := s.DB.Save(&subscription).Error; err != nil {
		internalError(w, err)
		return
	}
	if payload.Color != nil {
		// Calendar rows cache their own color; keep them in step with the
		// subscription so list views do not mix old and new colors.
		if err := s.DB.Model(&store.ExternalCalendar{}).
			Where("workspace_id = ? AND subscription_id = ?", workspace.ID, subscription.ID).
			Update("color", subscription.Color).Error; err != nil {
			internalError(w, err)
			return
		}
	}
	if needsSync && subscription.Enabled {
		_ = s.External.SyncSubscription(r.Context(), workspace.ID, subscription.ID)
	}
	if err := s.DB.Preload("Calendars").Where("id = ?", subscription.ID).First(&subscription).Error; err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"subscription": s.externalSubscriptionMap(subscription),
	})
}

func (s *Server) deleteExternalSubscription(w http.ResponseWriter, r *http.Request) {
	id, _ := requiredID(r, "id")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	err = s.DB.Transaction(func(tx *gorm.DB) error {
		var subscription store.ExternalSubscription
		if err := tx.Where("workspace_id = ? AND id = ?", workspace.ID, id).First(&subscription).Error; err != nil {
			return err
		}
		// Delete in dependency order inside one transaction: events, calendars,
		// then the subscription, so a partial failure leaves no orphans.
		var calendars []store.ExternalCalendar
		if err := tx.Where("subscription_id = ?", subscription.ID).Find(&calendars).Error; err != nil {
			return err
		}
		for _, calendar := range calendars {
			if err := tx.Where("calendar_id = ?", calendar.ID).Delete(&store.ExternalEvent{}).Error; err != nil {
				return err
			}
		}
		if err := tx.Where("subscription_id = ?", subscription.ID).Delete(&store.ExternalCalendar{}).Error; err != nil {
			return err
		}
		return tx.Delete(&subscription).Error
	})
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Subscription not found")
		} else {
			internalError(w, err)
		}
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) refreshExternalSubscription(w http.ResponseWriter, r *http.Request) {
	id, _ := requiredID(r, "id")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	if err := s.External.SyncSubscription(r.Context(), workspace.ID, id); err != nil {
		writeError(w, http.StatusBadGateway, "UPSTREAM", err.Error())
		return
	}
	var subscription store.ExternalSubscription
	if err := s.DB.Preload("Calendars").Where("workspace_id = ? AND id = ?", workspace.ID, id).First(&subscription).Error; err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"subscription": s.externalSubscriptionMap(subscription)})
}

func (s *Server) patchExternalCalendar(w http.ResponseWriter, r *http.Request) {
	var payload externalCalendarPatchRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	subscriptionID, _ := requiredID(r, "id")
	calendarID, _ := requiredID(r, "calendarID")
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var calendar store.ExternalCalendar
	if err := s.DB.Where(
		"workspace_id = ? AND subscription_id = ? AND id = ?",
		workspace.ID, subscriptionID, calendarID,
	).First(&calendar).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Calendar not found")
		} else {
			internalError(w, err)
		}
		return
	}
	if payload.Name != nil && strings.TrimSpace(*payload.Name) != "" {
		calendar.Name = strings.TrimSpace(*payload.Name)
	}
	if payload.Color != nil {
		calendar.Color = normalizeColor(*payload.Color)
	}
	if payload.Enabled != nil {
		calendar.Enabled = *payload.Enabled
	}
	calendar.UpdatedAt = time.Now().UTC()
	if err := s.DB.Save(&calendar).Error; err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"calendar": externalCalendarMap(calendar)})
}

func (s *Server) listExternalEvents(w http.ResponseWriter, r *http.Request) {
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	now := time.Now().In(s.Config.Timezone)
	// Default window mirrors the CLI defaults (30 days back, 90 days forward);
	// callers may narrow it but not exceed the cap below.
	fromDate := now.AddDate(0, 0, -30).Format("2006-01-02")
	toDate := now.AddDate(0, 0, 90).Format("2006-01-02")
	if value := strings.TrimSpace(r.URL.Query().Get("from")); value != "" {
		fromDate = value
	}
	if value := strings.TrimSpace(r.URL.Query().Get("to")); value != "" {
		toDate = value
	}
	from, err := time.ParseInLocation("2006-01-02", fromDate, s.Config.Timezone)
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid from date")
		return
	}
	to, err := time.ParseInLocation("2006-01-02", toDate, s.Config.Timezone)
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid to date")
		return
	}
	if to.Before(from) || to.Sub(from) > 3660*24*time.Hour {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid external calendar range")
		return
	}
	// Widen the candidate interval to cover floating all-day dates in other zones.
	// Absolute instants are clipped below, independently of the server timezone.
	lower, upper := from, to.AddDate(0, 0, 1)
	exact := r.URL.Query().Has("startUtc") || r.URL.Query().Has("endUtc")
	var lo, hi time.Time
	if exact {
		var e1, e2, e3 error
		lo, e1 = time.Parse(time.RFC3339, r.URL.Query().Get("startUtc"))
		hi, e2 = time.Parse(time.RFC3339, r.URL.Query().Get("endUtc"))
		zone := r.URL.Query().Get("viewerZone")
		_, e3 = time.LoadLocation(zone)
		if zone == "" || e1 != nil || e2 != nil || e3 != nil || !hi.After(lo) || hi.Sub(lo) > 3662*24*time.Hour {
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid instant range")
			return
		}
		lower, upper = lo.Add(-48*time.Hour), hi.Add(48*time.Hour)
	}
	events, err := s.External.Occurrences(workspace.ID, lower, upper)
	if err != nil {
		internalError(w, err)
		return
	}
	truncated := len(events) >= 5000
	bySeries := map[string]int{}
	for _, ev := range events {
		k := ev.CalendarID + "\x00" + ev.UID
		bySeries[k]++
		if ev.Recurring && bySeries[k] >= 1000 {
			truncated = true
		}
	}
	if exact {
		visible := events[:0]
		for _, ev := range events {
			if ev.AllDay {
				if ev.StartDate <= toDate && ev.EndDayExclusive > fromDate {
					visible = append(visible, ev)
				}
			} else {
				a, _ := time.Parse(time.RFC3339, ev.StartUTC)
				b, _ := time.Parse(time.RFC3339, ev.EndUTC)
				if a.Before(hi) && (b.After(lo) || a.Equal(b) && !a.Before(lo)) {
					visible = append(visible, ev)
				}
			}
		}
		events = visible
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"truncated": truncated, "instants": exact,
		"events": events, "from": fromDate, "to": toDate,
	})
}

func (s *Server) externalSubscriptionMaps(subscriptions []store.ExternalSubscription) []map[string]any {
	sort.Slice(subscriptions, func(i, j int) bool {
		return subscriptions[i].CreatedAt.Before(subscriptions[j].CreatedAt)
	})
	items := make([]map[string]any, 0, len(subscriptions))
	for _, subscription := range subscriptions {
		items = append(items, s.externalSubscriptionMap(subscription))
	}
	return items
}

func (s *Server) externalSubscriptionMap(subscription store.ExternalSubscription) map[string]any {
	calendars := append([]store.ExternalCalendar(nil), subscription.Calendars...)
	sort.Slice(calendars, func(i, j int) bool { return calendars[i].Name < calendars[j].Name })
	calendarItems := make([]map[string]any, 0, len(calendars))
	for _, calendar := range calendars {
		calendarItems = append(calendarItems, externalCalendarMap(calendar))
	}
	plainURL, _ := decryptExternalValue(s.External.Box, subscription.URLEncrypted)
	return map[string]any{
		"id": subscription.ID, "kind": subscription.Kind, "name": subscription.Name,
		"url": plainURL, "username": subscription.Username, "color": subscription.Color,
		"enabled": subscription.Enabled, "status": subscription.Status,
		"lastError": subscription.LastError, "lastSyncedAt": isoPtr(subscription.LastSyncedAt),
		"createdAt": iso(subscription.CreatedAt), "updatedAt": iso(subscription.UpdatedAt),
		"calendars": calendarItems,
	}
}

func externalCalendarMap(calendar store.ExternalCalendar) map[string]any {
	return map[string]any{
		"id": calendar.ID, "name": calendar.Name, "description": calendar.Description,
		"color": calendar.Color, "enabled": calendar.Enabled, "readOnly": calendar.ReadOnly,
		"updatedAt": iso(calendar.UpdatedAt),
	}
}

func normalizeColor(value string) string {
	value = strings.TrimSpace(value)
	if len(value) == 7 && strings.HasPrefix(value, "#") {
		return value
	}
	return "#5479D4"
}

func encryptExternalValue(box *secure.Box, value string) (string, error) {
	encrypted, err := box.Encrypt(value)
	if err != nil {
		return "", err
	}
	return "enc:" + encrypted, nil
}

func decryptExternalValue(box *secure.Box, value string) (string, error) {
	// Rows written before encryption used plaintext; they stay readable until the
	// next save rewrites them with the "enc:" prefix.
	if !strings.HasPrefix(value, "enc:") {
		return value, nil
	}
	return box.Decrypt(strings.TrimPrefix(value, "enc:"))
}
