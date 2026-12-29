package httpapi

import (
	"bytes"
	"encoding/json"
	"errors"
	"net/http"
	"sort"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

var errFilterIDConflict = errors.New("filter id belongs to another workspace")

func (s *Server) metadata(w http.ResponseWriter, r *http.Request) {
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	payload, err := s.metadataPayload(s.DB, workspace)
	if err != nil {
		internalError(w, err)
		return
	}
	if supportsCapability(r, taskTimeCapability) || historyCapable(r, historyCapability) {
		capabilities := payload["capabilities"].([]string)
		if supportsCapability(r, taskTimeCapability) {
			capabilities = append(capabilities, taskTimeCapability)
		}
		if historyCapable(r, historyCapability) {
			capabilities = append(capabilities, historyCapability, historyTextCapability)
		}
		payload["capabilities"] = capabilities
	}
	if supportsCapability(r, navigationCapability) {
		payload["capabilities"] = append(payload["capabilities"].([]string), navigationCapability)
	}
	if supportsCapability(r, matrixCapability) {
		payload["capabilities"] = append(payload["capabilities"].([]string), matrixCapability)
	}
	if supportsCapability(r, scheduleCapability) {
		payload["capabilities"] = append(payload["capabilities"].([]string), scheduleCapability)
	}
	if supportsCapability(r, profileCapability) {
		payload["capabilities"] = append(payload["capabilities"].([]string), profileCapability)
	}
	if supportsCapability(r, undoCapability) {
		payload["capabilities"] = append(payload["capabilities"].([]string), undoCapability)
	}
	writeJSON(w, http.StatusOK, payload)
}

func (s *Server) metadataPayload(tx *gorm.DB, workspace store.Workspace) (map[string]any, error) {
	var projects []store.Project
	if err := tx.Where("workspace_id = ? AND deleted_at IS NULL", workspace.ID).
		Order("sort_order").Order("name").Find(&projects).Error; err != nil {
		return nil, err
	}
	var tags []store.Tag
	if err := tx.Where("workspace_id = ? AND deleted_at IS NULL", workspace.ID).
		Order("project_id").Order("name").Find(&tags).Error; err != nil {
		return nil, err
	}
	tagsByProject := map[string][]map[string]any{}
	for _, tag := range tags {
		tagsByProject[tag.ProjectID] = append(tagsByProject[tag.ProjectID], map[string]any{
			"id": publicTagID(tag), "name": tag.Name, "color": tag.Color,
			"version": tag.Version, "modifiedAt": millis(tag.UpdatedAt),
		})
	}
	projectItems := make([]map[string]any, 0, len(projects))
	for _, project := range projects {
		tagItems := tagsByProject[project.ID]
		if tagItems == nil {
			tagItems = []map[string]any{}
		}
		projectItems = append(projectItems, map[string]any{
			"id": project.ID, "name": project.Name, "color": project.Color,
			"icon": project.Icon, "sort": project.SortOrder, "folderId": ptrString(project.FolderID),
			"archived": project.Archived, "modifiedAt": millis(project.UpdatedAt),
			"version": project.Version, "tags": tagItems,
		})
	}
	var categories []store.Category
	if err := tx.Where("workspace_id = ?", workspace.ID).
		Order("sort_order").Order("name").Find(&categories).Error; err != nil {
		return nil, err
	}
	categoryItems := make([]map[string]any, 0, len(categories))
	removedCategories := make([]map[string]any, 0)
	for _, category := range categories {
		// Deleted categories are returned as tombstones so a device that missed
		// the delete removes its cached copy instead of resurrecting it.
		item := map[string]any{
			"id": category.ID, "name": category.Name, "color": category.Color, "icon": category.Icon,
			"updatedAt": millis(category.UpdatedAt), "version": category.Version,
		}
		if category.DeletedAt != nil {
			item["deletedAt"] = millis(*category.DeletedAt)
			removedCategories = append(removedCategories, item)
		} else {
			categoryItems = append(categoryItems, item)
		}
	}
	var folders []store.ProjectFolder
	if err := tx.Where("workspace_id = ? AND deleted_at IS NULL", workspace.ID).
		Order("sort_order").Order("name").Find(&folders).Error; err != nil {
		return nil, err
	}
	folderItems := make([]map[string]any, 0, len(folders))
	for _, folder := range folders {
		folderItems = append(folderItems, map[string]any{
			"id": folder.ID, "name": folder.Name, "icon": folder.Icon,
			"parentId": ptrString(folder.ParentID), "sort": folder.SortOrder,
			"collapsed": folder.Collapsed, "version": folder.Version,
		})
	}
	columnItems, err := metadataBoardColumns(tx, workspace.ID)
	if err != nil {
		return nil, err
	}
	var filters []store.SavedFilter
	if err := tx.Where("workspace_id = ? AND deleted_at IS NULL", workspace.ID).
		Order("name").Order("id").Find(&filters).Error; err != nil {
		return nil, err
	}
	filterItems := make([]map[string]any, 0, len(filters))
	for _, filter := range filters {
		var criteria any
		_ = json.Unmarshal(filter.CriteriaJSON, &criteria)
		filterItems = append(filterItems, map[string]any{
			"id": filter.ID, "name": filter.Name, "criteria": criteria,
			"updatedAt": millis(filter.UpdatedAt), "version": filter.Version, "deleted": false,
		})
	}
	return map[string]any{
		"revision": workspace.Revision, "projects": projectItems, "categories": categoryItems, "categoryTombstones": removedCategories, "categoryWrites": true,
		"capabilities": []string{folderCapability, "habits-v1", "habit-journal-v1", "habit-preferences-v1"}, "folders": folderItems, "kanbanStatuses": columnItems, "filters": filterItems,
	}, nil
}

func sameJSONBytes(left, right []byte) bool {
	var leftBuffer, rightBuffer bytes.Buffer
	if json.Compact(&leftBuffer, left) != nil || json.Compact(&rightBuffer, right) != nil {
		return false
	}
	return leftBuffer.String() == rightBuffer.String()
}

func (s *Server) syncFilters(w http.ResponseWriter, r *http.Request) {
	var payload filterSyncRequest
	if !decodeJSON(w, r, &payload) {
		return
	}
	workspace, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	var rows []store.SavedFilter
	err = s.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Where("workspace_id = ?", workspace.ID).Find(&rows).Error; err != nil {
			return err
		}
		byID := map[string]int{}
		for i := range rows {
			byID[rows[i].ID] = i
		}
		changed := false
		for _, item := range payload.Filters {
			item.ID = strings.TrimSpace(item.ID)
			item.Name = strings.TrimSpace(item.Name)
			if item.ID == "" || item.Name == "" {
				continue
			}
			criteria := item.Criteria
			if len(criteria) == 0 || string(criteria) == "null" {
				criteria = json.RawMessage(`{}`)
			}
			if !json.Valid(criteria) {
				return gorm.ErrInvalidValue
			}
			incoming := time.Now().UTC()
			if item.UpdatedAt > 0 {
				incoming = time.UnixMilli(item.UpdatedAt).UTC()
			}
			version := item.Version
			if version < 1 {
				version = 1
			}
			var deletedAt *time.Time
			if item.Deleted {
				deletedAt = &incoming
			}
			mutationKey := ""
			if strings.TrimSpace(item.MutationID) != "" {
				mutationKey = digestKey([]byte(workspace.ID + "\x00" + item.MutationID))
				var receipt store.FilterSyncReceipt
				receiptErr := tx.Take(&receipt, "workspace_id = ? AND mutation_key = ?", workspace.ID, mutationKey).Error
				if receiptErr == nil {
					if receipt.FilterID != item.ID || receipt.Name != item.Name ||
						receipt.Deleted != item.Deleted || !sameJSONBytes(receipt.CriteriaJSON, criteria) {
						return errProjectMutationReused
					}
					continue
				}
				if !errors.Is(receiptErr, gorm.ErrRecordNotFound) {
					return receiptErr
				}
			}
			rowIndex, exists := byID[item.ID]
			if !exists {
				// Saved-filter IDs are client-generated; an ID owned by another
				// workspace must not be adopted or overwritten.
				var foreign int64
				if err := tx.Model(&store.SavedFilter{}).
					Where("id = ? AND workspace_id <> ?", item.ID, workspace.ID).
					Count(&foreign).Error; err != nil {
					return err
				}
				if foreign > 0 {
					return errFilterIDConflict
				}
				created := store.SavedFilter{
					ID: item.ID, WorkspaceID: workspace.ID, Name: item.Name,
					CriteriaJSON: datatypes.JSON(criteria), Version: version,
					CreatedAt: incoming, UpdatedAt: incoming, DeletedAt: deletedAt,
				}
				if err := tx.Create(&created).Error; err != nil {
					return err
				}
				rows = append(rows, created)
				byID[created.ID] = len(rows) - 1
				changed = true
				if mutationKey != "" {
					if err := tx.Create(&store.FilterSyncReceipt{
						WorkspaceID: workspace.ID, MutationKey: mutationKey, FilterID: created.ID,
						Name: created.Name, CriteriaJSON: created.CriteriaJSON, Deleted: created.DeletedAt != nil,
						CreatedAt: time.Now().UTC(),
					}).Error; err != nil {
						return err
					}
				}
				continue
			}
			row := &rows[rowIndex]
			// Filters use last-write-wins by the client's updatedAt; an identical
			// timestamp with identical content is a no-op so retries do not bump
			// the revision.
			if incoming.Before(row.UpdatedAt) {
				continue
			}
			if incoming.Equal(row.UpdatedAt) &&
				row.Name == item.Name && string(row.CriteriaJSON) == string(criteria) &&
				(row.DeletedAt != nil) == item.Deleted {
				continue
			}
			row.Name = item.Name
			row.CriteriaJSON = datatypes.JSON(criteria)
			// Keep the local version monotonic even when the client sent a smaller
			// value, so it remains usable as a change token.
			if version > row.Version {
				row.Version = version
			} else {
				row.Version++
			}
			row.UpdatedAt = incoming
			row.DeletedAt = deletedAt
			if err := tx.Model(&store.SavedFilter{}).
				Where("id = ? AND workspace_id = ?", row.ID, workspace.ID).
				UpdateColumns(map[string]any{
					"name": row.Name, "criteria_json": row.CriteriaJSON,
					"version": row.Version, "updated_at": row.UpdatedAt,
					"deleted_at": row.DeletedAt,
				}).Error; err != nil {
				return err
			}
			changed = true
			if mutationKey != "" {
				if err := tx.Create(&store.FilterSyncReceipt{
					WorkspaceID: workspace.ID, MutationKey: mutationKey, FilterID: row.ID,
					Name: row.Name, CriteriaJSON: row.CriteriaJSON, Deleted: row.DeletedAt != nil,
					CreatedAt: time.Now().UTC(),
				}).Error; err != nil {
					return err
				}
			}
		}
		if changed {
			return advanceWorkspaceRevision(tx, &workspace)
		}
		return nil
	})
	if err != nil {
		if errors.Is(err, errFilterIDConflict) {
			writeError(w, http.StatusConflict, "FILTER_ID_CONFLICT", "Filter id belongs to another workspace")
			return
		}
		if errors.Is(err, errProjectMutationReused) {
			writeError(w, http.StatusConflict, "MUTATION_REUSED", "Use a new mutationId for a different edit")
			return
		}
		internalError(w, err)
		return
	}
	sort.Slice(rows, func(i, j int) bool {
		if rows[i].Name != rows[j].Name {
			return rows[i].Name < rows[j].Name
		}
		return rows[i].ID < rows[j].ID
	})
	items := make([]map[string]any, 0, len(rows))
	for _, row := range rows {
		var criteria any
		_ = json.Unmarshal(row.CriteriaJSON, &criteria)
		items = append(items, map[string]any{
			"id": row.ID, "name": row.Name, "criteria": criteria,
			"updatedAt": millis(row.UpdatedAt), "version": row.Version,
			"deleted": row.DeletedAt != nil,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{"revision": workspace.Revision, "filters": items})
}
