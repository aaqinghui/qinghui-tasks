package external

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/secure"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

type Manager struct {
	DB       *gorm.DB
	Box      *secure.Box
	Timezone string
}

func (m *Manager) SyncAll(ctx context.Context, workspaceID string) {
	var subscriptions []store.ExternalSubscription
	if err := m.DB.Where("workspace_id = ? AND enabled = ?", workspaceID, true).Find(&subscriptions).Error; err != nil {
		return
	}
	for i := range subscriptions {
		_ = m.SyncSubscription(ctx, workspaceID, subscriptions[i].ID)
	}
}

func (m *Manager) SyncAllWorkspaces(ctx context.Context) {
	var workspaceIDs []string
	if err := m.DB.Model(&store.ExternalSubscription{}).
		Where("enabled = ?", true).
		Distinct("workspace_id").
		Pluck("workspace_id", &workspaceIDs).Error; err != nil {
		return
	}
	for _, workspaceID := range workspaceIDs {
		m.SyncAll(ctx, workspaceID)
	}
}

func (m *Manager) SyncSubscription(ctx context.Context, workspaceID, subscriptionID string) error {
	var subscription store.ExternalSubscription
	if err := m.DB.Where("workspace_id = ? AND id = ?", workspaceID, subscriptionID).First(&subscription).Error; err != nil {
		return err
	}
	if !subscription.Enabled {
		return nil
	}
	endpoint, err := decryptValue(m.Box, subscription.URLEncrypted)
	if err != nil {
		m.recordError(&subscription, err)
		return err
	}
	secret, err := m.Box.Decrypt(subscription.SecretEnc)
	if err != nil {
		m.recordError(&subscription, err)
		return err
	}
	var calendars []FetchedCalendar
	switch subscription.Kind {
	case "ics":
		source, events, fetchErr := FetchICS(ctx, endpoint, subscription.Username, secret, subscription.Color, m.Timezone)
		if fetchErr != nil {
			m.recordError(&subscription, fetchErr)
			return fetchErr
		}
		calendars = []FetchedCalendar{{Source: source, Events: events}}
	case "caldav":
		calendars, err = FetchCalDAV(ctx, endpoint, subscription.Username, secret, subscription.Color, m.Timezone)
		if err != nil {
			m.recordError(&subscription, err)
			return err
		}
	default:
		err = fmt.Errorf("unsupported subscription kind %q", subscription.Kind)
		m.recordError(&subscription, err)
		return err
	}

	now := time.Now().UTC()
	err = m.DB.Transaction(func(tx *gorm.DB) error {
		remoteIDs := make(map[string]bool, len(calendars))
		for _, fetched := range calendars {
			remoteIDs[fetched.Source.RemoteID] = true
			var calendar store.ExternalCalendar
			err := tx.Where(
				"workspace_id = ? AND subscription_id = ? AND remote_id = ?",
				workspaceID, subscription.ID, fetched.Source.RemoteID,
			).First(&calendar).Error
			if errors.Is(err, gorm.ErrRecordNotFound) {
				calendar = store.ExternalCalendar{
					ID:             stableID("cal", subscription.ID, fetched.Source.RemoteID),
					WorkspaceID:    workspaceID,
					SubscriptionID: subscription.ID,
					RemoteID:       fetched.Source.RemoteID,
					Enabled:        true,
					CreatedAt:      now,
				}
				if createErr := tx.Create(&calendar).Error; createErr != nil {
					return createErr
				}
			} else if err != nil {
				return err
			}
			calendar.Name = firstNonBlank(fetched.Source.Name, calendar.Name, fetched.Source.RemoteID)
			calendar.Description = fetched.Source.Description
			calendar.Color = firstNonBlank(subscription.Color, fetched.Source.Color, "#5479D4")
			calendar.ReadOnly = fetched.Source.ReadOnly
			calendar.UpdatedAt = now
			if err := tx.Save(&calendar).Error; err != nil {
				return err
			}
			if err := tx.Where("calendar_id = ?", calendar.ID).Delete(&store.ExternalEvent{}).Error; err != nil {
				return err
			}
			rows := make([]store.ExternalEvent, 0, len(fetched.Events))
			for _, event := range fetched.Events {
				rules, _ := json.Marshal(event.RRules)
				rdates, _ := json.Marshal(event.RDates)
				exdates, _ := json.Marshal(event.ExDates)
				rows = append(rows, store.ExternalEvent{
					ID:           stableID("evt", calendar.ID, event.UID, event.RecurrenceID),
					WorkspaceID:  workspaceID,
					CalendarID:   calendar.ID,
					UID:          event.UID,
					RecurrenceID: event.RecurrenceID,
					ETag:         event.ETag,
					Summary:      firstNonBlank(event.Summary, "未命名日程"),
					Description:  event.Description,
					Location:     event.Location,
					StartAt:      event.StartAt.UTC(),
					EndAt:        event.EndAt.UTC(),
					AllDay:       event.AllDay,
					Timezone:     firstNonBlank(event.Timezone, m.Timezone, "UTC"),
					RRules:       datatypes.JSON(rules),
					RDates:       datatypes.JSON(rdates),
					ExDates:      datatypes.JSON(exdates),
					Status:       firstNonBlank(event.Status, "confirmed"),
					URL:          event.URL,
					SourceName:   firstNonBlank(event.SourceName, fetched.Source.Name),
					CreatedAt:    now,
					UpdatedAt:    now,
				})
			}
			if len(rows) > 0 {
				if err := tx.CreateInBatches(rows, 250).Error; err != nil {
					return err
				}
			}
		}
		var existing []store.ExternalCalendar
		if err := tx.Where("workspace_id = ? AND subscription_id = ?", workspaceID, subscription.ID).Find(&existing).Error; err != nil {
			return err
		}
		for _, calendar := range existing {
			if remoteIDs[calendar.RemoteID] {
				continue
			}
			if err := tx.Where("calendar_id = ?", calendar.ID).Delete(&store.ExternalEvent{}).Error; err != nil {
				return err
			}
			if err := tx.Delete(&store.ExternalCalendar{}, "id = ?", calendar.ID).Error; err != nil {
				return err
			}
		}
		return tx.Model(&store.ExternalSubscription{}).
			Where("id = ?", subscription.ID).
			Updates(map[string]any{
				"status":         "ok",
				"last_error":     "",
				"last_synced_at": now,
				"updated_at":     now,
			}).Error
	})
	if err != nil {
		m.recordError(&subscription, err)
	}
	return err
}

func (m *Manager) recordError(subscription *store.ExternalSubscription, err error) {
	if subscription == nil {
		return
	}
	_ = m.DB.Model(&store.ExternalSubscription{}).
		Where("id = ?", subscription.ID).
		Updates(map[string]any{
			"status":     "error",
			"last_error": err.Error(),
			"updated_at": time.Now().UTC(),
		}).Error
}

func (m *Manager) Occurrences(workspaceID string, from, to time.Time) ([]Occurrence, error) {
	var calendars []store.ExternalCalendar
	err := m.DB.
		Joins("JOIN external_subscriptions ON external_subscriptions.id = external_calendars.subscription_id").
		Where(
			"external_calendars.workspace_id = ? AND external_calendars.enabled = ? AND external_subscriptions.enabled = ?",
			workspaceID, true, true,
		).
		Find(&calendars).Error
	if err != nil {
		return nil, err
	}
	if len(calendars) == 0 {
		return []Occurrence{}, nil
	}
	calendarByID := make(map[string]store.ExternalCalendar, len(calendars))
	ids := make([]string, 0, len(calendars))
	for _, calendar := range calendars {
		calendarByID[calendar.ID] = calendar
		ids = append(ids, calendar.ID)
	}
	var events []store.ExternalEvent
	if err := m.DB.Where("calendar_id IN ?", ids).Find(&events).Error; err != nil {
		return nil, err
	}
	converted := make([]StoredEvent, 0, len(events))
	for _, event := range events {
		calendar := calendarByID[event.CalendarID]
		converted = append(converted, StoredEvent{
			ID:             event.ID,
			SubscriptionID: calendar.SubscriptionID,
			CalendarID:     event.CalendarID,
			CalendarName:   calendar.Name,
			CalendarColor:  calendar.Color,
			UID:            event.UID,
			RecurrenceID:   event.RecurrenceID,
			Summary:        event.Summary,
			Description:    event.Description,
			Location:       event.Location,
			StartAt:        event.StartAt,
			EndAt:          event.EndAt,
			AllDay:         event.AllDay,
			Timezone:       event.Timezone,
			RRules:         decodeStrings(event.RRules),
			RDates:         decodeStrings(event.RDates),
			ExDates:        decodeStrings(event.ExDates),
			Status:         event.Status,
			URL:            event.URL,
			SourceName:     event.SourceName,
		})
	}
	occurrences := Expand(converted, from, to)
	if occurrences == nil {
		occurrences = []Occurrence{}
	}
	return occurrences, nil
}

func stableID(prefix string, parts ...string) string {
	sum := sha256.Sum256([]byte(strings.Join(parts, "\x00")))
	return prefix + "_" + hex.EncodeToString(sum[:16])
}

func decodeStrings(raw datatypes.JSON) []string {
	var values []string
	_ = json.Unmarshal(raw, &values)
	return values
}

func firstNonBlank(values ...string) string {
	for _, value := range values {
		if strings.TrimSpace(value) != "" {
			return strings.TrimSpace(value)
		}
	}
	return ""
}

func decryptValue(box *secure.Box, value string) (string, error) {
	if !strings.HasPrefix(value, "enc:") {
		return value, nil
	}
	return box.Decrypt(strings.TrimPrefix(value, "enc:"))
}
