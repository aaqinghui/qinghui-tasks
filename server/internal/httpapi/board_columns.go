package httpapi

import (
	"encoding/json"
	"fmt"
	"sort"
	"strings"
	"unicode/utf8"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

// ProjectID is included in the flat metadata response. In a board document all columns
// belong to the project identified by its URL.
type boardColumn struct {
	ID        string `json:"id"`
	ProjectID string `json:"projectId,omitempty"`
	Name      string `json:"name"`
	Color     string `json:"color"`
	Icon      string `json:"icon"`
	Sort      int    `json:"sort"`
	IsFixed   bool   `json:"isFixed"`
}

type boardData struct {
	Columns []boardColumn `json:"columns"`
}

func normalizeBoardColumns(projectID string, raw json.RawMessage) (json.RawMessage, error) {
	var board boardData
	if err := strictJSON(raw, &board); err != nil || board.Columns == nil || len(board.Columns) > 500 {
		return nil, fmt.Errorf("Invalid board columns")
	}
	seen := make(map[string]bool, len(board.Columns))
	for i := range board.Columns {
		column := &board.Columns[i]
		column.Name = strings.TrimSpace(column.Name)
		if !validOrganizerID(column.ID) || seen[column.ID] || !validProjectText(column.Name, 120) ||
			(column.ProjectID != "" && column.ProjectID != projectID) || utf8.RuneCountInString(column.Icon) > 16 {
			return nil, fmt.Errorf("Invalid or duplicate board column")
		}
		seen[column.ID] = true
		if column.Color == "" {
			column.Color = "#4772FA"
		} else if !organizerColorPattern.MatchString(column.Color) {
			return nil, fmt.Errorf("Invalid board column color")
		}
		column.ProjectID = ""
	}
	sort.SliceStable(board.Columns, func(i, j int) bool { return board.Columns[i].Sort < board.Columns[j].Sort })
	return json.Marshal(board)
}

// A saved board is authoritative for its project, including when the user clears it.
// Projects which have never saved a layout retain all their pre-v6 metadata.
func metadataBoardColumns(tx *gorm.DB, workspace string) ([]boardColumn, error) {
	var saved []store.OrganizerDocument
	if err := tx.Where("workspace_id = ? AND kind = ?", workspace, "boardColumns").Order("id").Find(&saved).Error; err != nil {
		return nil, err
	}
	overridden := make(map[string]bool, len(saved))
	all := make([]boardColumn, 0)
	for _, row := range saved {
		var board boardData
		if err := json.Unmarshal(row.Data, &board); err != nil {
			return nil, err
		}
		overridden[row.ID] = true
		for _, column := range board.Columns {
			column.ProjectID = row.ID
			all = append(all, column)
		}
	}
	var legacy []store.KanbanColumn
	if err := tx.Where("workspace_id = ? AND deleted_at IS NULL", workspace).Order("sort_order, name, id").Find(&legacy).Error; err != nil {
		return nil, err
	}
	for _, row := range legacy {
		if overridden[row.ProjectID] {
			continue
		}
		id := strings.TrimPrefix(row.ID, row.ProjectID+"__")
		all = append(all, boardColumn{ID: id, ProjectID: row.ProjectID, Name: row.Name,
			Color: row.Color, Icon: row.Icon, IsFixed: row.IsFixed, Sort: row.SortOrder})
	}
	return all, nil
}
