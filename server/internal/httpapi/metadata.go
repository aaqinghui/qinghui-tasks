package httpapi

import (
	"encoding/json"
	"net/http"
	"sort"
	"strings"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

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
			"id": tag.ID, "name": tag.Name, "color": tag.Color,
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
	if err := tx.Where("workspace_id = ? AND deleted_at IS NULL", workspace.ID).
		Order("sort_order").Order("name").Find(&categories).Error; err != nil {
		return nil, err
	}
	categoryItems := make([]map[string]any, 0, len(categories))
	for _, category := range categories {
		categoryItems = append(categoryItems, map[string]any{
			"id": category.ID, "name": category.Name, "color": category.Color,
			"icon": category.Icon, "updatedAt": millis(category.UpdatedAt), "version": category.Version,
		})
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
	var columns []store.KanbanColumn
	if err := tx.Where("workspace_id = ? AND deleted_at IS NULL", workspace.ID).
		Order("sort_order").Order("name").Find(&columns).Error; err != nil {
		return nil, err
	}
	columnItems := make([]map[string]any, 0, len(columns))
	for _, column := range columns {
		id := column.ID
		if index := strings.LastIndex(id, "__"); index >= 0 {
			id = id[index+2:]
		}
		columnItems = append(columnItems, map[string]any{
			"id": id, "projectId": column.ProjectID, "name": column.Name,
			"color": column.Color, "icon": column.Icon, "isFixed": column.IsFixed,
			"sort": column.SortOrder,
		})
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
		"revision": workspace.Revision, "projects": projectItems, "categories": categoryItems,
		"folders": folderItems, "kanbanStatuses": columnItems, "filters": filterItems,
	}, nil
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
			rowIndex, exists := byID[item.ID]
			if !exists {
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
				continue
			}
			row := &rows[rowIndex]
			if incoming.Before(row.UpdatedAt) {
				continue
			}
			row.Name = item.Name
			row.CriteriaJSON = datatypes.JSON(criteria)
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
		}
		if changed {
			workspace.Revision++
			workspace.UpdatedAt = time.Now().UTC()
			if err := tx.Model(&workspace).Updates(map[string]any{
				"revision": workspace.Revision, "updated_at": workspace.UpdatedAt,
			}).Error; err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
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
