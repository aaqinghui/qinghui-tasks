package httpapi

import (
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

func (s *Server) syncPull(w http.ResponseWriter, r *http.Request) {
	var payload syncPullRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	if payload.Limit <= 0 {
		payload.Limit = 200
	}
	if payload.Limit > 1000 {
		payload.Limit = 1000
	}
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var rows []store.SyncChange
	if err := s.DB.Where(
		"workspace_id = ? AND revision > ?", workspace.ID, payload.SinceRevision,
	).Order("revision").Limit(payload.Limit).Find(&rows).Error; err != nil {
		internalError(w, err)
		return
	}
	hasMore := len(rows) == payload.Limit
	revision := workspace.Revision
	nextCursor := payload.SinceRevision
	if len(rows) > 0 {
		revision = rows[len(rows)-1].Revision
		nextCursor = revision
	}
	changes := make([]map[string]any, 0, len(rows))
	for _, row := range rows {
		var entity any
		_ = json.Unmarshal(row.PayloadJSON, &entity)
		changes = append(changes, map[string]any{
			"revision": row.Revision, "entityType": row.EntityType, "entityId": row.EntityID,
			"operation": row.Operation, "entity": entity, "entityVersion": row.EntityVersion,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"revision": revision, "changes": changes, "hasMore": hasMore,
		"nextCursor": cursorString(nextCursor),
	})
}

func cursorString(value int64) string {
	return strconvFormatInt(value)
}

func strconvFormatInt(value int64) string {
	if value == 0 {
		return "0"
	}
	negative := value < 0
	if negative {
		value = -value
	}
	var buffer [24]byte
	index := len(buffer)
	for value > 0 {
		index--
		buffer[index] = byte('0' + value%10)
		value /= 10
	}
	if negative {
		index--
		buffer[index] = '-'
	}
	return string(buffer[index:])
}

func (s *Server) syncPush(w http.ResponseWriter, r *http.Request) {
	var payload syncPushRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	device := strings.TrimSpace(r.Header.Get("X-Device-Id"))
	if device == "" {
		device = strings.TrimSpace(payload.DeviceID)
	}
	if device == "" {
		device = "unknown"
	}
	accepted := []string{}
	duplicates := []string{}
	entities := []map[string]any{}
	err = s.DB.Transaction(func(tx *gorm.DB) error {
		for _, mutation := range payload.Mutations {
			mutation.MutationID = strings.TrimSpace(mutation.MutationID)
			mutation.EntityID = strings.TrimSpace(mutation.EntityID)
			if len(mutation.MutationID) < 8 || mutation.EntityID == "" {
				return errInvalidMutation
			}
			if mutation.EntityType != "" && mutation.EntityType != "task" {
				return errInvalidMutation
			}
			var receipt store.MutationReceipt
			if err := tx.Where("mutation_id = ?", mutation.MutationID).First(&receipt).Error; err == nil {
				task, loadErr := s.loadTask(tx.Where("workspace_id = ?", workspace.ID), mutation.EntityID, true)
				if loadErr != nil {
					return loadErr
				}
				entities = append(entities, taskMap(task))
				duplicates = append(duplicates, mutation.MutationID)
				continue
			} else if !errors.Is(err, gorm.ErrRecordNotFound) {
				return err
			}
			existing, existingErr := s.loadTask(tx.Where("workspace_id = ?", workspace.ID), mutation.EntityID, true)
			existingExists := existingErr == nil
			if !existingExists && !errors.Is(existingErr, gorm.ErrRecordNotFound) {
				return existingErr
			}
			var task store.Task
			switch mutation.Op {
			case "delete":
				if !existingExists {
					return gorm.ErrRecordNotFound
				}
				if mutation.BaseVersion > 0 && mutation.BaseVersion != existing.Version {
					return errVersionConflict
				}
				now := time.Now().UTC()
				existing.DeletedAt = &now
				existing.UpdatedAt = now
				existing.UpdatedBy = "api"
				existing.Version++
				if err := tx.Model(&store.Task{}).Where("id = ?", existing.ID).Updates(map[string]any{
					"deleted_at": now, "updated_at": now, "updated_by": "api", "version": existing.Version,
				}).Error; err != nil {
					return err
				}
				if err := s.recordTaskChange(tx, &workspace, existing, "delete", "api", device); err != nil {
					return err
				}
				task = existing
			case "upsert":
				if len(mutation.Entity) == 0 || string(mutation.Entity) == "null" {
					return errInvalidMutation
				}
				var object map[string]json.RawMessage
				if err := json.Unmarshal(mutation.Entity, &object); err != nil {
					return errInvalidMutation
				}
				object["id"] = json.RawMessage(strconvQuote(mutation.EntityID))
				normalizedEntity, _ := json.Marshal(object)
				if !existingExists {
					var create taskCreate
					if err := json.Unmarshal(normalizedEntity, &create); err != nil {
						return errInvalidMutation
					}
					var createErr error
					task, createErr = s.createTaskTx(tx, &workspace, create, "api", device)
					if createErr != nil {
						return createErr
					}
				} else {
					if mutation.BaseVersion > 0 && mutation.BaseVersion != existing.Version {
						return errVersionConflict
					}
					object["version"] = json.RawMessage(strconvFormatInt(existing.Version))
					normalizedEntity, _ = json.Marshal(object)
					var patch taskPatch
					if err := json.Unmarshal(normalizedEntity, &patch); err != nil {
						return errInvalidMutation
					}
					var presence map[string]json.RawMessage
					_ = json.Unmarshal(normalizedEntity, &presence)
					var updateErr error
					task, updateErr = s.updateTaskTx(tx, &workspace, existing, patch, presence, "api", device)
					if updateErr != nil {
						return updateErr
					}
				}
			default:
				return errInvalidMutation
			}
			receipt = store.MutationReceipt{
				MutationID: mutation.MutationID, WorkspaceID: workspace.ID, DeviceID: device,
				Revision: workspace.Revision, CreatedAt: time.Now().UTC(),
			}
			if err := tx.Create(&receipt).Error; err != nil {
				return err
			}
			accepted = append(accepted, mutation.MutationID)
			entities = append(entities, taskMap(task))
		}
		return nil
	})
	if err != nil {
		switch {
		case errors.Is(err, errVersionConflict):
			writeError(w, http.StatusConflict, "CONFLICT", "Task version is stale")
		case errors.Is(err, errInvalidMutation):
			writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid sync mutation")
		case errors.Is(err, gorm.ErrRecordNotFound):
			writeError(w, http.StatusNotFound, "NOT_FOUND", "Task not found")
		default:
			writeValidationOrInvariant(w, err)
		}
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"revision": workspace.Revision, "accepted": accepted, "duplicates": duplicates,
		"conflicts": []any{}, "entities": entities,
	})
}

var (
	errInvalidMutation = errors.New("invalid sync mutation")
)

func strconvQuote(value string) string {
	return `"` + strings.ReplaceAll(strings.ReplaceAll(value, `\`, `\\`), `"`, `\"`) + `"`
}
