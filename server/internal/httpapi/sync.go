// Incremental sync used by Android, HarmonyOS and the CLI. Pull pages
// SyncChange rows by workspace revision; push applies mutations inside one
// workspace write transaction and deduplicates them through mutation receipts,
// so a retry after a timeout is safe. A version mismatch returns CONFLICT with
// the server entity instead of overwriting another device's edit.

package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

const undoCapability = "guarded-import-undo-v1"
const scheduleCapability = "task-schedule-reminder-v1"

// Old planners create an alarm from every clock, including a muted one.
// Once a workspace has saved that choice, a legacy client cannot safely pull.
func requiresAlarmUpgrade(w http.ResponseWriter, r *http.Request, workspace store.Workspace) bool {
	if !workspace.RequiresAlarmFlag || supportsCapability(r, scheduleCapability) {
		return false
	}
	writeError(w, http.StatusUpgradeRequired, "UPGRADE_REQUIRED", "请升级清辉以保留排程提醒设置")
	return true
}

func (s *Server) syncPull(w http.ResponseWriter, r *http.Request) {
	var payload syncPullRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	if payload.Limit <= 0 {
		payload.Limit = 200
	}
	// Clamp the page so a pull cannot scan an unbounded oplog in one request.
	if payload.Limit > 1000 {
		payload.Limit = 1000
	}
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	if requiresAlarmUpgrade(w, r, workspace) {
		return
	}
	var rows []store.SyncChange
	changesQuery := s.DB.Where("workspace_id = ? AND revision > ?", workspace.ID, payload.SinceRevision)
	if payload.IncludeProjects {
		changesQuery = changesQuery.Where("entity_type IN ?", []string{"task", "project"})
	} else {
		changesQuery = changesQuery.Where("entity_type = ?", "task")
	}
	if err := changesQuery.Order("revision").Limit(payload.Limit).Find(&rows).Error; err != nil {
		internalError(w, err)
		return
	}
	hasMore := len(rows) == payload.Limit
	revision := workspace.Revision
	nextCursor := payload.SinceRevision
	// hasMore is inferred from a full page: the client must pull again and will
	// either receive more rows or advance its cursor to the workspace revision.
	if len(rows) > 0 {
		revision = rows[len(rows)-1].Revision
		nextCursor = revision
	} else if revision > nextCursor {
		nextCursor = revision
	}
	quarantine := supportsCapability(r, repeatQuarantineCapability)
	changes := make([]map[string]any, 0, len(rows))
	for _, row := range rows {
		var entity any
		_ = json.Unmarshal(row.PayloadJSON, &entity)
		if quarantine && row.EntityType == "task" {
			isolateInvalidRepeat(entity)
		}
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

// Negotiated full upserts carry both keys. JSON null is reserved for an
// unknown completion; unknown creation uses the epoch like the local reader.
func validTaskClocks(fields map[string]json.RawMessage) bool {
	for _, key := range []string{"createdAt", "completedAt"} {
		raw, ok := fields[key]
		if !ok {
			return false
		}
		if key == "completedAt" && string(raw) == "null" {
			continue
		}
		var stamp string
		if json.Unmarshal(raw, &stamp) != nil {
			return false
		}
		if _, err := time.Parse(time.RFC3339, stamp); err != nil {
			return false
		}
	}
	return true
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
	if requiresAlarmUpgrade(w, r, workspace) {
		return
	}
	device, err := resolveSyncDeviceID(payload.DeviceID, r.Header.Get("X-Device-Id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "VALIDATION", "Invalid device ID")
		return
	}
	accepted := []string{}
	duplicates := []string{}
	entities := []map[string]any{}
	var conflict *syncConflict
	stage := r.Header.Get("X-Qinghui-History-Stage")
	if stage != "" && (!historyCapable(r, historyCapability) || len(payload.Mutations) != 1 || payload.Mutations[0].History != nil) {
		writeError(w, 400, "HISTORY_STAGE", "Expected one staged mutation")
		return
	}
	err = s.writeInWorkspace(&workspace, func(base *gorm.DB) error {
		for _, mutation := range payload.Mutations {
			if mutation.History != nil && !historyCapable(r, historyCapability) {
				return errInvalidMutation
			}
			tx := base.WithContext(context.WithValue(base.Statement.Context, historyAttached{}, mutation.History != nil || stage != ""))
			mutation.MutationID = strings.TrimSpace(mutation.MutationID)
			mutation.EntityID = strings.TrimSpace(mutation.EntityID)
			// Minimum key length keeps receipts from colliding trivially; the only
			// entity type is task (projects use their own versioned endpoint).
			if len(mutation.MutationID) < 8 || mutation.EntityID == "" {
				return errInvalidMutation
			}
			if mutation.EntityType != "" && mutation.EntityType != "task" {
				return errInvalidMutation
			}
			var restoreProjectID, restoreIntent, deleteIntent string
			final := false
			if mutation.Op == "delete" {
				var fields struct {
					Final bool `json:"purgeFinal"`
				}
				if len(mutation.Entity) > 0 && json.Unmarshal(mutation.Entity, &fields) != nil {
					return errInvalidMutation
				}
				final = fields.Final
				present, at, err := readPurgedAt(mutation.Entity)
				if err != nil {
					return err
				}
				if final && (!present || at == nil || mutation.BaseVersion <= 0) {
					return errInvalidMutation
				}
				raw, _ := json.Marshal([]any{"delete", mutation.BaseVersion, present, at, final})
				deleteIntent = digestKey(raw)
			}
			if mutation.Op == "restore" {
				var err error
				restoreProjectID, err = readRestoreProject(mutation.Entity)
				if err != nil {
					return err
				}
				identity, _ := json.Marshal([]any{mutation.BaseVersion, restoreProjectID})
				restoreIntent = digestKey(identity)
			}
			var receipt store.MutationReceipt
			// Keep recognizing v5 receipts while allowing two workspaces to use
			// the same client key. The v6 key is scoped by workspace.
			receiptID := "v6:" + digestKey([]byte(workspace.ID+"\x00"+mutation.MutationID))
			if err := tx.Where("workspace_id = ? AND mutation_id IN ?", workspace.ID, []string{receiptID, mutation.MutationID}).First(&receipt).Error; err == nil {
				// A receipt with the same ID but a different intent means the
				// caller reused a key for another edit; replaying it would be wrong.
				if (receipt.Operation != "" && (receipt.Operation != mutation.Op || receipt.EntityID != mutation.EntityID)) ||
					(receipt.RestoreIntent != "" && receipt.RestoreIntent != restoreIntent) ||
					(receipt.DeleteIntent != "" && receipt.DeleteIntent != deleteIntent) ||
					(final && receipt.DeleteIntent == "") {
					return errProjectMutationReused
				}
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
			if stage != "" {
				facts, err := consumeStage(tx, workspace.ID, mutation.MutationID, stage)
				if err != nil {
					return err
				}
				mutation.History = facts
			}
			existing, existingErr := s.loadTask(tx.Where("workspace_id = ?", workspace.ID), mutation.EntityID, true)
			existingExists := existingErr == nil
			if !existingExists && !errors.Is(existingErr, gorm.ErrRecordNotFound) {
				return existingErr
			}
			if existingExists && existing.PurgeFinal {
				conflict = newSyncConflict(mutation, existing)
				return errTaskPurged
			}
			var task store.Task
			switch mutation.Op {
			case "delete":
				if !existingExists {
					return gorm.ErrRecordNotFound
				}
				if mutation.BaseVersion > 0 && mutation.BaseVersion != existing.Version {
					conflict = newSyncConflict(mutation, existing)
					return errVersionConflict
				}
				var guard struct {
					ImportUndo string `json:"importUndo"`
				}
				if len(mutation.Entity) > 0 {
					_ = json.Unmarshal(mutation.Entity, &guard)
				}
				if guard.ImportUndo != "" {
					if !supportsCapability(r, undoCapability) || mutation.BaseVersion <= 0 {
						return errInvalidMutation
					}
					// The workspace lock serializes this check with child creation.
					// A grouped undo is sent in child-first order in one transaction.
					var active int64
					if err := tx.Model(&store.Task{}).Where("workspace_id=? AND parent_id=? AND deleted_at IS NULL AND purged_at IS NULL", workspace.ID, existing.ID).Count(&active).Error; err != nil {
						return err
					}
					if active > 0 {
						conflict = newSyncConflict(mutation, existing)
						return errVersionConflict
					}
				}
				// purgePresent carries the tombstone's purgedAt: clients that saw
				// the purge must reproduce it, otherwise the delete stays a plain
				// soft delete. A purge on an active row is invalid.
				purgePresent, purgedAt, purgeErr := readPurgedAt(mutation.Entity)
				if purgeErr != nil {
					return purgeErr
				}
				if purgePresent {
					if mutation.BaseVersion != existing.Version {
						conflict = newSyncConflict(mutation, existing)
						return errVersionConflict
					}
					if purgedAt != nil && existing.DeletedAt == nil {
						return errInvalidMutation
					}
				}
				now := time.Now().UTC()
				existing.DeletedAt = &now
				if final {
					existing.PurgeFinal = true
					existing.PurgeRevision = workspace.Revision + 1
				}
				if purgePresent {
					existing.PurgedAt = purgedAt
				} else {
					existing.PurgedAt = nil
				}
				existing.UpdatedAt = now
				existing.UpdatedBy = device
				existing.Version++
				if err := tx.Model(&store.Task{}).Where("id = ?", existing.ID).Updates(map[string]any{
					"deleted_at": now, "purged_at": existing.PurgedAt, "purge_final": existing.PurgeFinal, "purge_revision": existing.PurgeRevision, "updated_at": now,
					"updated_by": device, "version": existing.Version,
				}).Error; err != nil {
					return err
				}
				if err := s.recordTaskChange(tx, &workspace, existing, "delete", "api", device); err != nil {
					return err
				}
				task = existing
			case "restore":
				if !existingExists {
					return gorm.ErrRecordNotFound
				}
				if existing.PurgedAt != nil {
					return errTaskPurged
				}
				// Restore requires an explicit, current base version; without it
				// the client may be restoring an outdated tombstone.
				if existing.DeletedAt == nil || mutation.BaseVersion <= 0 || mutation.BaseVersion != existing.Version {
					conflict = newSyncConflict(mutation, existing)
					return errVersionConflict
				}
				var restoreErr error
				task, restoreErr = s.restoreTaskTx(tx, &workspace, existing, restoreProjectID, device)
				if restoreErr != nil {
					return restoreErr
				}
			case "upsert":
				if existingExists && existing.DeletedAt != nil {
					// Upserting a tombstone would resurrect it without the
					// optimistic version check restore performs.
					conflict = newSyncConflict(mutation, existing)
					return errVersionConflict
				}
				if len(mutation.Entity) == 0 || string(mutation.Entity) == "null" {
					return errInvalidMutation
				}
				var object map[string]json.RawMessage
				if err := json.Unmarshal(mutation.Entity, &object); err != nil {
					return errInvalidMutation
				}
				if raw := object["parentId"]; raw != nil {
					var parentID string
					if json.Unmarshal(raw, &parentID) == nil && parentID != "" {
						var parent store.Task
						if e := tx.Where("workspace_id=? AND id=?", workspace.ID, parentID).First(&parent).Error; e == nil && parent.DeletedAt != nil {
							// Keep a recoverable tombstone rather than rejecting the
							// offline create as an invalid, permanently lost child.
							if !existingExists {
								existing.ID = mutation.EntityID
								existing.WorkspaceID = workspace.ID
							}
							conflict = newSyncConflict(mutation, existing)
							conflict.ServerEntity["parentConflict"] = taskMap(parent)
							return errVersionConflict
						}
					}
				}
				object["id"] = json.RawMessage(strconvQuote(mutation.EntityID))
				if string(object["scheduleReminderEnabled"]) == "null" {
					return errInvalidMutation
				}
				var rule struct {
					Instances map[string]map[string]json.RawMessage
				}
				if len(object["repeat"]) > 0 {
					_ = json.Unmarshal(object["repeat"], &rule)
				}
				protected := string(object["scheduleReminderEnabled"]) == "false"
				for _, instance := range rule.Instances {
					if b, ok := instance["scheduleReminderEnabled"]; ok {
						if string(b) != "false" && string(b) != "true" {
							return errInvalidMutation
						}
						protected = true
					}
				}
				if protected && !supportsCapability(r, scheduleCapability) {
					return errInvalidMutation
				}
				// Backup imports distinguish an explicit unknown time from a command
				// that asks the server to timestamp a new completion.
				negotiated := supportsCapability(r, taskTimeCapability)
				if negotiated && !validTaskClocks(object) {
					return errInvalidMutation
				}
				unknownCompletion := negotiated && string(object["completedAt"]) == "null"
				normalizedEntity, _ := json.Marshal(object)
				if !existingExists {
					var create taskCreate
					if err := json.Unmarshal(normalizedEntity, &create); err != nil {
						return errInvalidMutation
					}
					create.unknownCompletion = unknownCompletion
					var createErr error
					task, createErr = s.createTaskTx(tx, &workspace, create, "api", device, device)
					if createErr != nil {
						return createErr
					}
				} else {
					if mutation.BaseVersion > 0 && mutation.BaseVersion != existing.Version {
						conflict = newSyncConflict(mutation, existing)
						return errVersionConflict
					}
					object["version"] = json.RawMessage(strconvFormatInt(existing.Version))
					normalizedEntity, _ = json.Marshal(object)
					var patch taskPatch
					if err := json.Unmarshal(normalizedEntity, &patch); err != nil {
						return errInvalidMutation
					}
					patch.unknownCompletion = unknownCompletion
					// Older Android clients send zero on every edit, including title-only updates.
					// An explicit sortOrder=0 is preserved through SortOrderExplicit.
					if patch.SortOrder != nil && *patch.SortOrder == 0 && !patch.SortOrderExplicit {
						patch.SortOrder = nil
					}
					var updateErr error
					task, updateErr = s.updateTaskTx(
						tx, &workspace, existing, patch, object, "api", device, device,
					)
					if updateErr != nil {
						return updateErr
					}
				}
			default:
				return errInvalidMutation
			}
			for _, event := range mutation.History {
				if event["taskId"] != mutation.EntityID || event["mutationId"] != mutation.MutationID {
					return errInvalidMutation
				}
				if err := putHistoryEvent(tx, workspace.ID, event); err != nil {
					return err
				}
				if err := bindHistoryVersion(tx, workspace.ID, historyID(event["eventId"]), task.ID, task.Version); err != nil {
					return err
				}
			}
			receipt = store.MutationReceipt{
				MutationID: receiptID, WorkspaceID: workspace.ID, DeviceID: device, Operation: mutation.Op, EntityID: mutation.EntityID,
				RestoreIntent: restoreIntent, DeleteIntent: deleteIntent, Revision: workspace.Revision, CreatedAt: time.Now().UTC(),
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
		case errors.Is(err, errHistoryConflict):
			writeError(w, http.StatusConflict, "HISTORY_CONFLICT", "History identity conflict")
		case errors.Is(err, errVersionConflict):
			if conflict == nil {
				internalError(w, err)
				return
			}
			revision, revisionErr := s.currentWorkspaceRevision(workspace.ID)
			if revisionErr != nil {
				internalError(w, revisionErr)
				return
			}
			writeSyncConflict(w, revision, conflict)
		case errors.Is(err, errProjectMutationReused):
			writeError(w, 409, "MUTATION_REUSED", "Use a new mutationId for a different edit")
		case errors.Is(err, errTaskPurged):
			if conflict != nil {
				w.Header().Set("X-Qinghui-Error-Code", "TASK_PURGED")
				writeJSON(w, http.StatusConflict, map[string]any{"error": map[string]any{"code": "TASK_PURGED", "message": "Task was permanently deleted"}, "entity": conflict.ServerEntity})
				return
			}
			writeError(w, http.StatusConflict, "TASK_PURGED", "Task was permanently deleted and cannot be restored")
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
	errInvalidDeviceID = errors.New("invalid sync device id")
)

type syncConflict struct {
	MutationID   string
	EntityType   string
	EntityID     string
	ServerEntity map[string]any
}

func resolveSyncDeviceID(payloadDeviceID, headerDeviceID string) (string, error) {
	device := strings.TrimSpace(payloadDeviceID)
	if device == "" {
		device = strings.TrimSpace(headerDeviceID)
	}
	if device == "" {
		return "unknown", nil
	}
	if len(device) > 64 {
		return "", errInvalidDeviceID
	}
	return device, nil
}

func newSyncConflict(mutation syncMutation, existing store.Task) *syncConflict {
	entityType := mutation.EntityType
	if entityType == "" {
		entityType = "task"
	}
	return &syncConflict{
		MutationID: mutation.MutationID, EntityType: entityType, EntityID: mutation.EntityID,
		ServerEntity: taskMap(existing),
	}
}

func (s *Server) currentWorkspaceRevision(workspaceID string) (int64, error) {
	var workspace store.Workspace
	if err := s.DB.Select("revision").Where("id = ?", workspaceID).First(&workspace).Error; err != nil {
		return 0, err
	}
	return workspace.Revision, nil
}

func writeSyncConflict(w http.ResponseWriter, revision int64, conflict *syncConflict) {
	writeJSON(w, http.StatusConflict, map[string]any{
		"error":    map[string]string{"code": "CONFLICT", "message": "Task version is stale"},
		"revision": revision,
		"conflicts": []map[string]any{{
			"mutationId": conflict.MutationID, "entityType": conflict.EntityType,
			"entityId": conflict.EntityID, "serverEntity": conflict.ServerEntity,
		}},
	})
}

func strconvQuote(value string) string {
	return `"` + strings.ReplaceAll(strings.ReplaceAll(value, `\`, `\\`), `"`, `\"`) + `"`
}

func readRestoreProject(raw json.RawMessage) (string, error) {
	var request struct {
		ProjectID *string `json:"projectId"`
	}
	if len(raw) > 0 && string(raw) != "null" {
		if strictJSON(raw, &request) != nil {
			return "", errInvalidMutation
		}
	}
	if request.ProjectID == nil {
		return "", nil
	}
	id := strings.TrimSpace(*request.ProjectID)
	if !validOrganizerID(id) {
		return "", errInvalidMutation
	}
	return id, nil
}

func readPurgedAt(raw json.RawMessage) (bool, *time.Time, error) {
	if len(raw) == 0 || string(raw) == "null" {
		return false, nil, nil
	}
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(raw, &fields); err != nil {
		return false, nil, errInvalidMutation
	}
	value, present := fields["purgedAt"]
	if !present {
		return false, nil, nil
	}
	if string(value) == "null" {
		return true, nil, nil
	}
	var encoded string
	if err := json.Unmarshal(value, &encoded); err != nil || strings.TrimSpace(encoded) == "" {
		return false, nil, errInvalidMutation
	}
	parsed, err := time.Parse(time.RFC3339, encoded)
	if err != nil {
		return false, nil, errInvalidMutation
	}
	parsed = parsed.UTC()
	return true, &parsed, nil
}

// Restore just this task from its tombstone, preserving checklist, reminders and parent links.
func (s *Server) restoreTaskTx(tx *gorm.DB, workspace *store.Workspace, task store.Task, destination, device string) (store.Task, error) {
	explicitDestination := destination != ""
	if destination == "" {
		destination = task.ProjectID
	}
	activeProject := func(id string) error {
		var project store.Project
		return tx.Select("id").Take(&project, "workspace_id = ? AND id = ? AND archived = ? AND deleted_at IS NULL", workspace.ID, id, false).Error
	}
	err := activeProject(destination)
	if errors.Is(err, gorm.ErrRecordNotFound) && (!explicitDestination || destination == task.ProjectID) && destination != "inbox" {
		// The task's own list may have been archived or deleted while it sat in
		// recently deleted; keep the restore usable by falling back to the inbox.
		destination = "inbox"
		err = activeProject(destination)
	}
	if err != nil {
		return store.Task{}, err
	}
	fields := map[string]json.RawMessage{}
	patch := taskPatch{}
	if destination != task.ProjectID {
		patch.ProjectID = &destination
		fields["projectId"], _ = json.Marshal(destination)
		empty := []string{}
		patch.TagIDs = &empty
	}
	if task.CategoryID != nil && *task.CategoryID != "" {
		var category store.Category
		err := tx.Select("id").Take(&category, "workspace_id = ? AND id = ? AND deleted_at IS NULL", workspace.ID, *task.CategoryID).Error
		if errors.Is(err, gorm.ErrRecordNotFound) {
			fields["categoryId"] = json.RawMessage("null")
		} else if err != nil {
			return store.Task{}, err
		}
	}
	return s.updateTaskTx(tx, workspace, task, patch, fields, "api", device, device)
}
