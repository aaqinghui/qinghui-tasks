// Versioned writes for organizer metadata shared by the mobile and desktop
// clients: categories, tags, day plans, list templates and board columns.
// Mutation receipts make retries idempotent; a mutation ID may only be replayed
// for the identical intent. Each accepted write bumps the workspace revision
// and appends an "upsert" SyncChange consumed by organizerChanges.

package httpapi

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"reflect"
	"strconv"
	"strings"
	"time"
	"unicode"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

type organizerWrite struct {
	MutationID  string          `json:"mutationId"`
	BaseVersion *int64          `json:"baseVersion"`
	UpdatedAt   int64           `json:"updatedAt"`
	UpdatedBy   string          `json:"updatedBy"`
	Data        json.RawMessage `json:"data"`
}
type organizerEntity struct {
	Kind       string          `json:"kind"`
	ID         string          `json:"id"`
	Version    int64           `json:"version"`
	ModifiedAt int64           `json:"modifiedAt"`
	Data       json.RawMessage `json:"data"`
}
type organizerResult struct {
	Revision int64           `json:"revision"`
	Entity   organizerEntity `json:"entity"`
}

var errCategoryInUse = errors.New("category still has tasks")

func digestKey(data []byte) string {
	digest := sha256.Sum256(data)
	return hex.EncodeToString(digest[:])
}

func (s *Server) writeOrganizer(w http.ResponseWriter, r *http.Request) {
	kind, id := r.PathValue("kind"), r.PathValue("id")
	raw, ok := decodeRawJSON(w, r)
	if !ok {
		return
	}
	if kind == "projectFolder" && !folderCapable(r) {
		writeError(w, 400, "VALIDATION", "project-folder-sync capability is required")
		return
	}
	var cmd organizerWrite
	if strictJSON(raw, &cmd) != nil || cmd.BaseVersion == nil || *cmd.BaseVersion < 0 || cmd.UpdatedAt <= 0 ||
		len(cmd.MutationID) < 8 || len(cmd.MutationID) > 128 || strings.IndexFunc(cmd.MutationID, unicode.IsControl) >= 0 || cmd.MutationID != strings.TrimSpace(cmd.MutationID) {
		writeError(w, 400, "VALIDATION", "Provide a valid mutationId, baseVersion and updatedAt")
		return
	}
	var err error
	cmd.Data, err = normalizeOrganizerData(kind, id, cmd.Data)
	if err != nil {
		writeValidationOrInvariant(w, err)
		return
	}
	cmd.UpdatedBy, err = resolveSyncDeviceID(cmd.UpdatedBy, r.Header.Get("X-Device-Id"))
	if err != nil {
		writeError(w, 400, "VALIDATION", "Invalid device ID")
		return
	}
	principal := principalFromContext(r.Context())
	var result organizerResult
	err = s.DB.Transaction(func(tx *gorm.DB) error {
		var e error
		result, e = applyOrganizer(tx, principal.Workspace.ID, principal.User.ID, kind, id, cmd)
		return e
	})
	switch {
	case errors.Is(err, errVersionConflict):
		writeJSON(w, 409, map[string]any{"error": map[string]string{"code": "CONFLICT", "message": "Organizer version is stale"}, "revision": result.Revision, "entity": result.Entity})
	case errors.Is(err, errProjectMutationReused):
		writeError(w, 409, "MUTATION_REUSED", "Use a new mutationId for a different edit")
	case errors.Is(err, errFolderValidation):
		writeError(w, 400, "VALIDATION", err.Error())
	case errors.Is(err, errCategoryInUse):
		writeError(w, http.StatusConflict, "CATEGORY_IN_USE", "Category still has tasks")
	case errors.Is(err, errInvariant):
		writeValidationOrInvariant(w, err)
	case err != nil:
		internalError(w, err)
	default:
		writeJSON(w, 200, result)
	}
}

func applyOrganizer(tx *gorm.DB, workspaceID, actor, kind, id string, cmd organizerWrite) (organizerResult, error) {
	var result organizerResult
	workspace, err := lockWorkspace(tx, workspaceID)
	if err != nil {
		return result, err
	}
	key := digestKey([]byte(cmd.MutationID))
	identity, _ := json.Marshal([]any{kind, id, *cmd.BaseVersion, cmd.Data})
	intent := digestKey(identity)
	var receipt store.OrganizerReceipt
	err = tx.Take(&receipt, "workspace_id = ? AND mutation_key = ?", workspaceID, key).Error
	if err == nil {
		// The cached result is returned only when the intent matches; reusing a
		// key for different data must not replay the earlier edit.
		if receipt.IntentHash != intent {
			return result, errProjectMutationReused
		}
		err = json.Unmarshal(receipt.Result, &result)
		return result, err
	}
	if !errors.Is(err, gorm.ErrRecordNotFound) {
		return result, err
	}
	current, err := loadOrganizer(tx, workspaceID, kind, id)
	found := err == nil
	if !found && !errors.Is(err, gorm.ErrRecordNotFound) {
		return result, err
	}
	result = organizerResult{Revision: workspace.Revision, Entity: current}
	if !found && *cmd.BaseVersion != 0 {
		return result, gorm.ErrRecordNotFound
	}
	if found && *cmd.BaseVersion != current.Version {
		return result, errVersionConflict
	}
	data := cmd.Data
	if kind == "tag" {
		data, err = finalTagData(tx, workspaceID, current, found, data)
		if err != nil {
			return result, err
		}
	}
	if kind == "category" {
		var category organizerCategory
		if json.Unmarshal(data, &category) == nil && category.Deleted {
			// A category with live tasks cannot be deleted; the tombstone would
			// orphan them. Re-deleting an already deleted category is a no-op.
			alreadyDeleted := false
			if found {
				var prior organizerCategory
				alreadyDeleted = json.Unmarshal(current.Data, &prior) == nil && prior.Deleted
			}
			if !alreadyDeleted {
				var count int64
				if err := tx.Model(&store.Task{}).
					Where("workspace_id = ? AND category_id = ? AND deleted_at IS NULL", workspaceID, id).
					Count(&count).Error; err != nil {
					return result, err
				}
				if count > 0 {
					return result, errCategoryInUse
				}
			}
		}
	}
	if kind == "projectFolder" {
		if err := validateProjectFolderHierarchy(tx, workspaceID, id, data); err != nil {
			return result, err
		}
	}
	if !found || !sameJSON(current.Data, data) {
		// Validation that needs task/project lookups only runs when the document
		// actually changes, so replaying identical data stays cheap.
		if kind == "dayPlan" {
			if err := validateDayPlanTasks(tx, workspaceID, data); err != nil {
				return result, err
			}
		}
		if kind == "boardColumns" {
			if err := activeOrganizerProject(tx, workspaceID, id); err != nil {
				return result, err
			}
		}
		now := time.Now().UTC().Truncate(time.Millisecond)
		entity := organizerEntity{Kind: kind, ID: id, Version: current.Version + 1, ModifiedAt: millis(now), Data: data}
		if err := saveOrganizer(tx, workspaceID, entity, found, now); err != nil {
			return result, err
		}
		serialized, err := json.Marshal(entity)
		if err != nil {
			return result, err
		}
		change := &store.SyncChange{EntityType: kind, EntityID: id, EntityVersion: entity.Version, Operation: "upsert", PayloadJSON: serialized, ActorID: actor, DeviceID: cmd.UpdatedBy}
		if err = appendSyncChange(tx, &workspace, change); err != nil {
			return result, err
		}
		if kind == "projectFolder" {
			var next, previous organizerProjectFolder
			if err := json.Unmarshal(data, &next); err != nil {
				return result, err
			}
			if found {
				if err := json.Unmarshal(current.Data, &previous); err != nil {
					return result, err
				}
			}
			if next.Deleted && !previous.Deleted {
				if err := detachFolderChildren(tx, &workspace, id, actor, cmd.UpdatedBy, now); err != nil {
					return result, err
				}
			}
		}
		result = organizerResult{Revision: workspace.Revision, Entity: entity}
	}
	original, err := json.Marshal(result)
	if err != nil {
		return result, err
	}
	receipt = store.OrganizerReceipt{WorkspaceID: workspaceID, MutationKey: key, IntentHash: intent, Result: original}
	return result, tx.Create(&receipt).Error
}

// MySQL is free to reorder object keys in JSON columns.
func sameJSON(a, b json.RawMessage) bool {
	var left, right any
	return json.Unmarshal(a, &left) == nil && json.Unmarshal(b, &right) == nil && reflect.DeepEqual(left, right)
}

func loadOrganizer(tx *gorm.DB, workspace, kind, id string) (organizerEntity, error) {
	var entity organizerEntity
	if kind == "category" {
		var row store.Category
		if err := tx.Take(&row, "workspace_id = ? AND id = ?", workspace, id).Error; err != nil {
			return entity, err
		}
		data, err := json.Marshal(organizerCategory{row.Name, row.Color, row.Icon, row.DeletedAt != nil})
		return organizerEntity{Kind: kind, ID: id, Version: row.Version, ModifiedAt: millis(row.UpdatedAt), Data: data}, err
	}
	if kind == "tag" {
		tag, err := findAnyPublicTag(tx, workspace, id)
		if err != nil {
			return entity, err
		}
		data, err := json.Marshal(organizerTag{
			ProjectID: tag.ProjectID, Name: tag.Name, Color: tag.Color, Deleted: tag.DeletedAt != nil,
		})
		return organizerEntity{Kind: kind, ID: publicTagID(tag), Version: tag.Version, ModifiedAt: millis(tag.UpdatedAt), Data: data}, err
	}
	if kind == "projectFolder" {
		var row store.ProjectFolder
		if err := tx.Take(&row, "workspace_id = ? AND id = ?", workspace, id).Error; err != nil {
			return entity, err
		}
		data, err := json.Marshal(organizerProjectFolder{
			Name: row.Name, Icon: row.Icon, ParentID: row.ParentID, Sort: row.SortOrder,
			Collapsed: row.Collapsed, Deleted: row.DeletedAt != nil,
		})
		return organizerEntity{Kind: kind, ID: id, Version: row.Version, ModifiedAt: millis(row.UpdatedAt), Data: data}, err
	}
	var row store.OrganizerDocument
	if err := tx.Where("workspace_id = ? AND kind = ? AND id = ?", workspace, kind, id).Take(&row).Error; err != nil {
		return entity, err
	}
	return organizerEntity{Kind: kind, ID: row.ID, Version: row.Version, ModifiedAt: millis(row.UpdatedAt), Data: json.RawMessage(row.Data)}, nil
}
func finalTagData(tx *gorm.DB, workspace string, current organizerEntity, found bool, input json.RawMessage) (json.RawMessage, error) {
	var data organizerTag
	if err := json.Unmarshal(input, &data); err != nil {
		return nil, err
	}
	if found {
		var prior organizerTag
		if err := json.Unmarshal(current.Data, &prior); err != nil {
			return nil, err
		}
		if prior.ProjectID != data.ProjectID {
			return nil, fmt.Errorf("%w: Tag belongs to a different project", errInvariant)
		}
		if data.Color == "" {
			data.Color = prior.Color
		}
	}
	if !data.Deleted {
		if err := activeOrganizerProject(tx, workspace, data.ProjectID); err != nil {
			return nil, err
		}
	}
	if data.Color == "" {
		data.Color = "#4772FA"
	}
	return json.Marshal(data)
}
func saveOrganizer(tx *gorm.DB, workspace string, entity organizerEntity, found bool, now time.Time) error {
	if entity.Kind == "category" {
		var data organizerCategory
		if err := json.Unmarshal(entity.Data, &data); err != nil {
			return err
		}
		var deletedAt *time.Time
		if data.Deleted {
			deletedAt = &now
		}
		if !found {
			row := store.Category{WorkspaceID: workspace, ID: entity.ID, Name: data.Name, Color: data.Color, Icon: data.Icon, Version: entity.Version, CreatedAt: now, UpdatedAt: now, DeletedAt: deletedAt}
			return tx.Create(&row).Error
		}
		return tx.Model(&store.Category{}).Where("workspace_id = ? AND id = ?", workspace, entity.ID).UpdateColumns(map[string]any{"name": data.Name, "color": data.Color, "icon": data.Icon, "version": entity.Version, "updated_at": now, "deleted_at": deletedAt}).Error
	}
	if entity.Kind == "tag" {
		var data organizerTag
		if err := json.Unmarshal(entity.Data, &data); err != nil {
			return err
		}
		if !found {
			tag := clientTag(workspace, data.ProjectID, entity.ID, data.Name, data.Color, now)
			if data.Deleted {
				tag.DeletedAt = &now
			}
			return tx.Create(&tag).Error
		}
		tag, err := findAnyPublicTag(tx, workspace, entity.ID)
		if err != nil {
			return err
		}
		var deletedAt *time.Time
		if data.Deleted {
			deletedAt = &now
		}
		return tx.Model(&tag).UpdateColumns(map[string]any{
			"name": data.Name, "color": data.Color, "version": entity.Version, "updated_at": now, "deleted_at": deletedAt,
		}).Error
	}
	if entity.Kind == "projectFolder" {
		var data organizerProjectFolder
		if err := json.Unmarshal(entity.Data, &data); err != nil {
			return err
		}
		var deletedAt *time.Time
		if data.Deleted {
			deletedAt = &now
		}
		if !found {
			row := store.ProjectFolder{
				WorkspaceID: workspace, ID: entity.ID, ParentID: data.ParentID, Name: data.Name,
				Icon: data.Icon, SortOrder: data.Sort, Collapsed: data.Collapsed, Version: entity.Version,
				CreatedAt: now, UpdatedAt: now, DeletedAt: deletedAt,
			}
			return tx.Create(&row).Error
		}
		return tx.Model(&store.ProjectFolder{}).Where("workspace_id = ? AND id = ?", workspace, entity.ID).
			UpdateColumns(map[string]any{
				"parent_id": data.ParentID, "name": data.Name, "icon": data.Icon,
				"sort_order": data.Sort, "collapsed": data.Collapsed,
				"version": entity.Version, "updated_at": now, "deleted_at": deletedAt,
			}).Error
	}
	row := store.OrganizerDocument{WorkspaceID: workspace, Kind: entity.Kind, ID: entity.ID, Version: entity.Version, UpdatedAt: now}
	row.Data = []byte(entity.Data)
	if !found {
		return tx.Create(&row).Error
	}
	return tx.Model(&row).UpdateColumns(map[string]any{"data": row.Data, "version": row.Version, "updated_at": now}).Error
}

func (s *Server) organizerChanges(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	since := int64(0)
	var err error
	if v := query.Get("since"); v != "" {
		since, err = strconv.ParseInt(v, 10, 64)
	}
	if err != nil || since < 0 {
		writeError(w, 400, "VALIDATION", "Invalid cursor")
		return
	}
	limit := 200
	if v := query.Get("limit"); v != "" {
		limit, err = strconv.Atoi(v)
	}
	if err != nil || limit < 1 || limit > 1000 {
		writeError(w, 400, "VALIDATION", "Limit must be 1 through 1000")
		return
	}
	workspace := principalFromContext(r.Context()).Workspace
	var rows []store.SyncChange
	entityTypes := []string{"project", "tag", "dayPlan", "listTemplate", "boardColumns"}
	if folderCapable(r) {
		entityTypes = append(entityTypes, "projectFolder")
	}
	if err := s.DB.Where("workspace_id = ? AND entity_type IN ? AND revision > ? AND revision <= ?", workspace.ID, entityTypes, since, workspace.Revision).Order("revision").Limit(limit + 1).Find(&rows).Error; err != nil {
		internalError(w, err)
		return
	}
	more := len(rows) > limit
	if more {
		// Fetch one extra row to distinguish "exactly a page" from "more pages"
		// without a second COUNT query.
		rows = rows[:limit]
	}
	results := make([]organizerResult, 0, len(rows))
	for _, row := range rows {
		var entity organizerEntity
		if row.EntityType == "project" {
			var project projectNameSnapshot
			if err := json.Unmarshal(row.PayloadJSON, &project); err != nil {
				internalError(w, err)
				return
			}
			var fields map[string]json.RawMessage
			_ = json.Unmarshal(row.PayloadJSON, &fields)
			_, hasArchived := fields["archived"]
			// Older project change rows lack color/archived; backfill from the
			// current row so clients never receive an incomplete snapshot.
			_, hasFolder := fields["folderId"]
			_, hasSort := fields["sort"]
			if project.Color == "" || !hasArchived || !hasFolder || !hasSort {
				var current store.Project
				err := s.DB.Select("id", "name", "color", "folder_id", "sort_order", "archived", "version", "updated_at").
					Where("workspace_id = ? AND id = ?", workspace.ID, project.ID).Take(&current).Error
				if err == nil {
					if project.Color == "" {
						project.Color = current.Color
					}
					if !hasFolder {
						project.FolderID = current.FolderID
					}
					if !hasSort {
						project.Sort = current.SortOrder
					}
					if !hasArchived {
						project.Archived = current.Archived
					}
				} else if !errors.Is(err, gorm.ErrRecordNotFound) {
					internalError(w, err)
					return
				}
			}
			if project.Color == "" {
				project.Color = "#4772FA"
			}
			data, _ := json.Marshal(map[string]any{
				"name": project.Name, "color": project.Color, "archived": project.Archived, "folderId": project.FolderID, "sort": project.Sort,
			})
			entity = organizerEntity{Kind: "project", ID: project.ID, Version: project.Version, ModifiedAt: project.ModifiedAt, Data: data}
		} else if err := json.Unmarshal(row.PayloadJSON, &entity); err != nil {
			internalError(w, err)
			return
		}
		results = append(results, organizerResult{Revision: row.Revision, Entity: entity})
	}
	next := max(since, workspace.Revision)
	if more {
		next = rows[len(rows)-1].Revision
	}
	writeJSON(w, 200, map[string]any{"changes": results, "nextCursor": next, "hasMore": more})
}
