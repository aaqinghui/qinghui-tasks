// Opt-in calendar copies live outside tasks, subscriptions and sync changes.
// Discovery returns opaque identities only. Calendar writes are scoped and
// serialized under the workspace lock and replay the original receipt.
package httpapi

import (
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"regexp"
	"strings"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

type calendarMeta struct {
	ID         string           `json:"id"`
	Writer     string           `json:"writer"`
	Clock      map[string]int64 `json:"clock"`
	Name       string           `json:"name"`
	Color      string           `json:"color"`
	Visibility string           `json:"visibility"`
	Deleted    bool             `json:"deleted"`
	Digest     string           `json:"digest"`
}

var calendarID = regexp.MustCompile("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
var calendarColor = regexp.MustCompile("^#[A-Fa-f0-9]{6}$")

func (m calendarMeta) valid(content string) bool {
	if !calendarID.MatchString(m.ID) || !calendarID.MatchString(m.Writer) || m.Clock[m.Writer] <= 0 || len(m.Clock) > 64 ||
		!calendarColor.MatchString(m.Color) || len([]rune(m.Name)) > 120 || (m.Visibility != "hidden" && m.Visibility != "tasks" && m.Visibility != "calendar") {
		return false
	}
	for k, v := range m.Clock {
		if !calendarID.MatchString(k) || v <= 0 {
			return false
		}
	}
	if m.Deleted {
		return content == "" && m.Digest == "" && m.Name == ""
	}
	return strings.TrimSpace(m.Name) != "" && len(content) <= 2<<20 && strings.HasPrefix(content, "BEGIN:VCALENDAR\r\n") &&
		strings.HasSuffix(content, "END:VCALENDAR\r\n") && m.Digest == fmt.Sprintf("%x", sha256.Sum256([]byte(content)))
}

func (s *Server) fileCalendars(w http.ResponseWriter, r *http.Request) {
	ws, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	id := r.PathValue("id")
	if id == "" && r.Method == "GET" {
		var ids []string
		if err := s.DB.Model(&store.FileCalendar{}).Where("workspace_id = ? AND deleted = ?", ws.ID, false).Order("id").Limit(257).Pluck("id", &ids).Error; err != nil {
			internalError(w, err)
			return
		}
		if ids == nil {
			ids = []string{}
		}
		writeJSON(w, 200, map[string]any{"ids": ids})
		return
	}
	if !calendarID.MatchString(id) {
		writeError(w, 400, "VALIDATION", "Invalid calendar ID")
		return
	}
	if r.Method == "GET" {
		var row store.FileCalendar
		err := s.DB.Where("workspace_id=? AND id=?", ws.ID, id).First(&row).Error
		if errors.Is(err, gorm.ErrRecordNotFound) {
			writeJSON(w, 200, map[string]any{"version": 0})
			return
		}
		if err != nil {
			internalError(w, err)
			return
		}
		writeJSON(w, 200, map[string]any{"version": row.Version, "metadata": json.RawMessage(row.Metadata), "content": row.Content})
		return
	}
	var p struct {
		Metadata    calendarMeta `json:"metadata"`
		Content     string       `json:"content"`
		BaseVersion int64        `json:"baseVersion"`
		MutationID  string       `json:"mutationId"`
	}
	if !decodeJSON(w, r, &p) {
		return
	}
	if p.Metadata.ID != id || !p.Metadata.valid(p.Content) || len(p.MutationID) < 8 || len(p.MutationID) > 100 || p.BaseVersion < 0 {
		writeError(w, 400, "VALIDATION", "Invalid file calendar")
		return
	}
	body, _ := json.Marshal(p)
	fingerprint := fmt.Sprintf("%x", sha256.Sum256(body))
	meta, _ := json.Marshal(p.Metadata)
	var version int64
	err = s.writeInWorkspace(&ws, func(tx *gorm.DB) error {
		var receipt store.FileCalendarReceipt
		lookup := tx.Where("workspace_id=? AND mutation_id=?", ws.ID, p.MutationID).First(&receipt).Error
		if lookup == nil {
			if receipt.Fingerprint != fingerprint {
				return errVersionConflict
			}
			version = receipt.Version
			return nil
		}
		if !errors.Is(lookup, gorm.ErrRecordNotFound) {
			return lookup
		}
		var old store.FileCalendar
		lookup = tx.Where("workspace_id=? AND id=?", ws.ID, id).First(&old).Error
		if lookup != nil && !errors.Is(lookup, gorm.ErrRecordNotFound) {
			return lookup
		}
		if old.Version != p.BaseVersion || old.Deleted {
			return errVersionConflict
		}
		if old.Version == 0 {
			var n int64
			if err := tx.Model(&store.FileCalendar{}).Where("workspace_id=?", ws.ID).Count(&n).Error; err != nil {
				return err
			}
			if n >= 256 {
				return errVersionConflict
			}
		} else {
			var previous calendarMeta
			if err := json.Unmarshal([]byte(old.Metadata), &previous); err != nil {
				return err
			}
			for k, v := range previous.Clock {
				if p.Metadata.Clock[k] < v {
					return errVersionConflict
				}
			}
			if p.Metadata.Clock[p.Metadata.Writer] <= previous.Clock[p.Metadata.Writer] {
				return errVersionConflict
			}
		}
		version = old.Version + 1
		row := store.FileCalendar{WorkspaceID: ws.ID, ID: id, Version: version, Metadata: string(meta), Content: p.Content, Deleted: p.Metadata.Deleted}
		if err := tx.Save(&row).Error; err != nil {
			return err
		}
		return tx.Create(&store.FileCalendarReceipt{WorkspaceID: ws.ID, MutationID: p.MutationID, Fingerprint: fingerprint, Version: version}).Error
	})
	if errors.Is(err, errVersionConflict) {
		writeError(w, 409, "CONFLICT", "Calendar changed; reload first")
		return
	}
	if err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, 200, map[string]any{"version": version})
}
