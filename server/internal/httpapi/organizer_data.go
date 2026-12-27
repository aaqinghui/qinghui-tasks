// Validation and normalization for organizer documents (day plans, list
// templates, categories, tags and board columns). Input is strict JSON with
// bounded sizes so clients cannot store unbounded payloads. Tag resolution keeps
// client-supplied public IDs stable per workspace even when two workspaces
// choose the same ID.

package httpapi

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

type dayPlanItem struct {
	TaskID         string `json:"taskId"`
	OccurrenceDate string `json:"occurrenceDate,omitempty"`
}
type dayPlanData struct {
	Items []dayPlanItem `json:"items"`
}

type templateItem struct {
	Key                string   `json:"key"`
	ParentKey          string   `json:"parentKey,omitempty"`
	Title              string   `json:"title"`
	Note               string   `json:"note,omitempty"`
	Priority           string   `json:"priority,omitempty"`
	StartOffsetDays    *int     `json:"startOffsetDays,omitempty"`
	EndOffsetDays      *int     `json:"endOffsetDays,omitempty"`
	DeadlineOffsetDays *int     `json:"deadlineOffsetDays,omitempty"`
	Time               string   `json:"time,omitempty"`
	EndTime            string   `json:"endTime,omitempty"`
	Checklist          []string `json:"checklist,omitempty"`
	ReminderTimes      []string `json:"reminderTimes,omitempty"`
}
type templateData struct {
	Name  string         `json:"name"`
	Items []templateItem `json:"items"`
}
type organizerCategory struct {
	Name    string `json:"name"`
	Color   string `json:"color"`
	Icon    string `json:"icon"`
	Deleted bool   `json:"deleted"`
}

type organizerTag struct {
	ProjectID string `json:"projectId"`
	Name      string `json:"name"`
	Color     string `json:"color,omitempty"`
	Deleted   bool   `json:"deleted,omitempty"`
}

type organizerProjectFolder struct {
	Name      string  `json:"name"`
	Icon      string  `json:"icon"`
	ParentID  *string `json:"parentId"`
	Sort      int     `json:"sort"`
	Collapsed bool    `json:"collapsed"`
	Deleted   bool    `json:"deleted"`
}

var organizerColorPattern = regexp.MustCompile("^(#[a-fA-F0-9]{6}|#[a-fA-F0-9]{8})$")

func validOrganizerID(id string) bool {
	return validProjectText(id, 64) && id == strings.TrimSpace(id) && id != "." && id != ".." && !strings.Contains(id, "/")
}

func strictJSON(raw []byte, target any) error {
	// Reject unknown fields so a newer client cannot silently persist fields
	// this server does not understand and later drop them on read.
	if !json.Valid(raw) || bytes.Equal(bytes.TrimSpace(raw), []byte("null")) {
		return fmt.Errorf("Expected a JSON object")
	}
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.DisallowUnknownFields()
	return dec.Decode(target)
}

func validDay(value string) bool {
	d, err := time.Parse(time.DateOnly, value)
	return err == nil && d.Year() > 0
}

func normalizeOrganizerData(kind, id string, raw json.RawMessage) (json.RawMessage, error) {
	if !validOrganizerID(id) {
		return nil, fmt.Errorf("Invalid organizer ID")
	}
	switch kind {
	case "category":
		var data organizerCategory
		if strictJSON(raw, &data) != nil || !validProjectText(data.Name, 120) || !organizerColorPattern.MatchString(data.Color) || utf8.RuneCountInString(data.Icon) > 16 {
			return nil, fmt.Errorf("Invalid category")
		}
		data.Name = strings.TrimSpace(data.Name)
		return json.Marshal(data)
	case "boardColumns":
		return normalizeBoardColumns(id, raw)
	case "dayPlan":
		var data dayPlanData
		// 500 items per day bounds the document size; larger plans are rejected
		// rather than silently truncated.
		if !validDay(id) || strictJSON(raw, &data) != nil || data.Items == nil || len(data.Items) > 500 {
			return nil, fmt.Errorf("Invalid day plan")
		}
		seen := make(map[dayPlanItem]bool, len(data.Items))
		for _, item := range data.Items {
			if !validOrganizerID(item.TaskID) || (item.OccurrenceDate != "" && !validDay(item.OccurrenceDate)) || seen[item] {
				return nil, fmt.Errorf("Invalid or duplicate task reference")
			}
			seen[item] = true
		}
		return json.Marshal(data)
	case "listTemplate":
		var data templateData
		if err := strictJSON(raw, &data); err != nil {
			return nil, fmt.Errorf("Invalid template")
		}
		data.Name = strings.TrimSpace(data.Name)
		if !validProjectText(data.Name, 120) || data.Items == nil || len(data.Items) > 500 {
			return nil, fmt.Errorf("Invalid template name or items")
		}
		keys := make(map[string]bool, len(data.Items))
		for i := range data.Items {
			item := &data.Items[i]
			item.Title = strings.TrimSpace(item.Title)
			// Keys must be unique and parents must appear before children, which
			// lets clients rebuild the tree in a single forward pass.
			if !validOrganizerID(item.Key) || keys[item.Key] || (item.ParentKey != "" && !keys[item.ParentKey]) {
				return nil, fmt.Errorf("Template parents must precede their children and keys must be unique")
			}
			if !validProjectText(item.Title, 500) {
				return nil, fmt.Errorf("Invalid template task title")
			}
			if _, ok := normalizedPriority(item.Priority); !ok {
				return nil, fmt.Errorf("Invalid template priority")
			}
			if item.StartOffsetDays != nil && item.EndOffsetDays != nil && *item.StartOffsetDays > *item.EndOffsetDays {
				return nil, fmt.Errorf("End day precedes start day")
			}
			for _, offset := range []*int{item.StartOffsetDays, item.EndOffsetDays, item.DeadlineOffsetDays} {
				if offset != nil && (*offset < -3652058 || *offset > 3652058) {
					return nil, fmt.Errorf("Date offset is out of range")
				}
			}
			for _, clock := range append([]string{item.Time, item.EndTime}, item.ReminderTimes...) {
				if clock != "" {
					if _, err := time.Parse("15:04", clock); err != nil || len(clock) != 5 {
						return nil, fmt.Errorf("Invalid template time")
					}
				}
			}
			for _, title := range item.Checklist {
				if !validProjectText(strings.TrimSpace(title), 500) {
					return nil, fmt.Errorf("Invalid template checklist item")
				}
			}
			keys[item.Key] = true
		}
		return json.Marshal(data)
	case "projectFolder":
		var data organizerProjectFolder
		if strictJSON(raw, &data) != nil {
			return nil, fmt.Errorf("Invalid project folder")
		}
		data.Name = strings.TrimSpace(data.Name)
		if !validProjectText(data.Name, 120) || utf8.RuneCountInString(data.Icon) > 16 || data.Sort < 0 {
			return nil, fmt.Errorf("Invalid project folder")
		}
		if data.ParentID != nil {
			parentID := strings.TrimSpace(*data.ParentID)
			if parentID == "" {
				data.ParentID = nil
			} else if !validOrganizerID(parentID) {
				return nil, fmt.Errorf("Invalid project folder parent")
			} else {
				data.ParentID = &parentID
			}
		}
		return json.Marshal(data)
	case "tag":
		var data organizerTag
		if strictJSON(raw, &data) != nil {
			return nil, fmt.Errorf("Invalid tag")
		}
		data.Name = strings.TrimSpace(data.Name)
		if !validOrganizerID(data.ProjectID) || !validProjectText(data.Name, 120) || (data.Color != "" && !organizerColorPattern.MatchString(data.Color)) {
			return nil, fmt.Errorf("Invalid tag data")
		}
		return json.Marshal(data)
	default:
		return nil, fmt.Errorf("Unsupported organizer kind")
	}
}

func validateProjectFolderHierarchy(tx *gorm.DB, workspace, id string, raw json.RawMessage) error {
	var data organizerProjectFolder
	if err := json.Unmarshal(raw, &data); err != nil {
		return err
	}
	if data.ParentID == nil || data.Deleted {
		return nil
	}
	visited := map[string]bool{id: true}
	current := strings.TrimSpace(*data.ParentID)
	for current != "" {
		if visited[current] {
			return fmt.Errorf("%w: project folder hierarchy contains a cycle", errFolderValidation)
		}
		visited[current] = true
		var parent store.ProjectFolder
		err := tx.Take(&parent, "workspace_id = ? AND id = ?", workspace, current).Error
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return fmt.Errorf("%w: project folder parent not found", errFolderValidation)
		}
		if err != nil {
			return err
		}
		if parent.DeletedAt != nil {
			return fmt.Errorf("%w: project folder parent is deleted", errFolderValidation)
		}
		if parent.ParentID == nil {
			break
		}
		current = strings.TrimSpace(*parent.ParentID)
	}
	return nil
}

func activeOrganizerProject(tx *gorm.DB, workspace, id string) error {
	var project store.Project
	if err := tx.Select("id, archived").Take(&project, "workspace_id = ? AND id = ? AND deleted_at IS NULL", workspace, id).Error; err != nil {
		return err
	}
	if project.Archived {
		return fmt.Errorf("%w: Project is archived", errInvariant)
	}
	return nil
}

func validateDayPlanTasks(tx *gorm.DB, workspace string, data json.RawMessage) error {
	var plan dayPlanData
	if err := json.Unmarshal(data, &plan); err != nil {
		return err
	}
	if len(plan.Items) == 0 {
		return nil
	}
	unique := make(map[string]bool)
	var ids []string
	for _, item := range plan.Items {
		if !unique[item.TaskID] {
			unique[item.TaskID] = true
			ids = append(ids, item.TaskID)
		}
	}
	var count int64
	if err := tx.Model(&store.Task{}).Where("workspace_id = ? AND id IN ?", workspace, ids).Count(&count).Error; err != nil {
		return err
	}
	if count != int64(len(ids)) {
		return gorm.ErrRecordNotFound
	}
	return nil
}

func publicTagID(tag store.Tag) string {
	if tag.PublicID != nil {
		return *tag.PublicID
	}
	return tag.ID
}

// Existing v5 rows and join keys stay valid. New tags have distinct database keys even
// when two workspaces choose the same client ID.
func clientTag(workspace, project, id, name, color string, now time.Time) store.Tag {
	tag := store.Tag{WorkspaceID: workspace, ProjectID: project, Name: name, Color: color, Version: 1, CreatedAt: now, UpdatedAt: now}
	if id == "" {
		tag.ID = newID("tag")
		return tag
	}
	// The database key embeds the workspace so identical public IDs can coexist;
	// PublicID keeps the client-visible identifier stable.
	digest := sha256.Sum256([]byte(workspace + "\x00" + id))
	tag.ID = "tag_" + hex.EncodeToString(digest[:30])
	tag.PublicID = &id
	return tag
}

func findPublicTag(tx *gorm.DB, workspace, id string) (store.Tag, error) {
	// Rows created before public IDs existed are still addressable by their raw
	// database ID, which is what old clients cached.
	var tag store.Tag
	err := tx.Where("workspace_id = ? AND (public_id = ? OR (public_id IS NULL AND id = ?)) AND deleted_at IS NULL", workspace, id, id).Take(&tag).Error
	return tag, err
}

func findAnyPublicTag(tx *gorm.DB, workspace, id string) (store.Tag, error) {
	var tag store.Tag
	err := tx.Where("workspace_id = ? AND (public_id = ? OR (public_id IS NULL AND id = ?))", workspace, id, id).Take(&tag).Error
	return tag, err
}

// If a client sends an ID together with a cached old label, the ID remains authoritative.
// Name-only clients still create and resolve workspace/project-scoped labels.
func (s *Server) resolveTags(tx *gorm.DB, workspace, project string, ids, names []string, specs []tagInput) ([]store.Tag, error) {
	var tags []store.Tag
	foundID := map[string]bool{}
	matchedName := map[string]bool{}
	attach := func(tag store.Tag) {
		id := publicTagID(tag)
		if !foundID[id] {
			tags = append(tags, tag)
			foundID[id] = true
		}
		matchedName[strings.ToLower(tag.Name)] = true
	}
	normalize := func(name string) string { return strings.TrimSpace(strings.TrimPrefix(strings.TrimSpace(name), "#")) }
	byName := func(name string) (store.Tag, error) {
		var tag store.Tag
		err := tx.Where("workspace_id = ? AND project_id = ? AND LOWER(name) = ? AND deleted_at IS NULL", workspace, project, strings.ToLower(name)).Take(&tag).Error
		return tag, err
	}
	now := time.Now().UTC()
	for i, id := range ids {
		id = strings.TrimSpace(id)
		if id == "" {
			continue
		}
		tag, err := findPublicTag(tx, workspace, id)
		if errors.Is(err, gorm.ErrRecordNotFound) {
			continue
		}
		if err != nil {
			return nil, err
		}
		if tag.ProjectID != project {
			continue
		}
		attach(tag)
		if len(ids) == len(names) {
			// Parallel id/name lists are paired by index; mark the paired name as
			// matched so it is not created a second time by name.
			matchedName[strings.ToLower(normalize(names[i]))] = true
		}
	}
	for _, spec := range specs {
		name := normalize(spec.Name)
		id := strings.TrimSpace(spec.ID)
		if name == "" {
			continue
		}
		var tag store.Tag
		err := gorm.ErrRecordNotFound
		if id != "" {
			tag, err = findPublicTag(tx, workspace, id)
		}
		if err == nil && tag.ProjectID != project {
			continue
		}
		if errors.Is(err, gorm.ErrRecordNotFound) {
			tag, err = byName(name)
		}
		if errors.Is(err, gorm.ErrRecordNotFound) {
			if utf8.RuneCountInString(name) > 120 || (id != "" && !validOrganizerID(id)) {
				return nil, fmt.Errorf("Invalid tag")
			}
			color := strings.TrimSpace(spec.Color)
			if color == "" {
				color = "#4772FA"
			}
			tag = clientTag(workspace, project, id, name, color, now)
			err = tx.Create(&tag).Error
		}
		if err != nil {
			return nil, err
		}
		matchedName[strings.ToLower(name)] = true
		attach(tag)
	}
	for _, raw := range names {
		name := normalize(raw)
		if name == "" || matchedName[strings.ToLower(name)] {
			continue
		}
		tag, err := byName(name)
		if errors.Is(err, gorm.ErrRecordNotFound) {
			if utf8.RuneCountInString(name) > 120 {
				return nil, fmt.Errorf("Invalid tag name")
			}
			tag = clientTag(workspace, project, "", name, "#4772FA", now)
			err = tx.Create(&tag).Error
		}
		if err != nil {
			return nil, err
		}
		attach(tag)
	}
	return tags, nil
}
