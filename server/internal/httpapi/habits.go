// Habit changes are whole operations, never an unversioned overwrite.
// Hold the workspace lock for validation, current rows and the single receipt.
// Pull uses a fixed upper bound; independent scopes have independent cursors.
package httpapi

import (
	"encoding/json"
	"errors"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
	"net/http"
	"reflect"
	"sort"
	"strings"
)

type habitFact struct {
	Type  string         `json:"type"`
	ID    string         `json:"id"`
	Owner string         `json:"owner"`
	Day   string         `json:"day"`
	Value map[string]any `json:"value"`
	Stamp string         `json:"stamp"`
}

func (f habitFact) key() string { return f.Type + "/" + f.ID }

type habitChange struct {
	Parents []string   `json:"parents,omitempty"`
	Before  *habitFact `json:"before"`
	After   habitFact  `json:"after"`
}
type habitGroup struct {
	GroupID  string        `json:"groupId"`
	Changes  []habitChange `json:"changes"`
	Revision int64         `json:"revision,omitempty"`
}

var errHabitConflict = errors.New("concurrent habit change")
var errHabitInvalid = errors.New("invalid habit group")

func habitScope(w http.ResponseWriter, r *http.Request) (string, bool) {
	scope := r.PathValue("group")
	required := map[string]string{"core": "habits-v1", "journal": "habit-journal-v1", "preferences": "habit-preferences-v1"}[scope]
	for _, v := range strings.Split(r.Header.Get("X-Qinghui-Capabilities"), ",") {
		if required != "" && strings.TrimSpace(v) == required {
			return scope, true
		}
	}
	writeError(w, 403, "HABIT_CAPABILITY", "Habit group not negotiated")
	return "", false
}

func habitRevision(db *gorm.DB, ws, scope string) (int64, error) {
	var result int64
	err := db.Model(&store.HabitGroup{}).Where("workspace_id=? AND scope=?", ws, scope).Select("COALESCE(MAX(revision),0)").Scan(&result).Error
	return result, err
}
func (s *Server) habitPull(w http.ResponseWriter, r *http.Request) {
	scope, ok := habitScope(w, r)
	if !ok {
		return
	}
	var in struct {
		Cursor int64  `json:"cursor"`
		Upper  *int64 `json:"upperRevision"`
		Limit  int    `json:"limit"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	ws, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	top, err := habitRevision(s.DB, ws.ID, scope)
	if err != nil {
		internalError(w, err)
		return
	}
	if in.Upper != nil && *in.Upper <= top {
		top = *in.Upper
	} else if in.Upper != nil {
		writeError(w, 409, "INVALID_CURSOR", "Reload habits")
		return
	}
	if in.Cursor < 0 || in.Cursor > top {
		writeError(w, 409, "INVALID_CURSOR", "Reload habits")
		return
	}
	if in.Limit <= 0 || in.Limit > 200 {
		in.Limit = 200
	}
	rows, err := s.DB.Model(&store.HabitGroup{}).Select("revision,payload").Where("workspace_id=? AND scope=? AND revision>? AND revision<=?", ws.ID, scope, in.Cursor, top).Order("revision").Limit(in.Limit).Rows()
	if err != nil {
		internalError(w, err)
		return
	}
	defer rows.Close()
	groups := []json.RawMessage{}
	cursor := in.Cursor
	size := 0
	for rows.Next() {
		var rev int64
		var data []byte
		if err = rows.Scan(&rev, &data); err != nil {
			internalError(w, err)
			return
		}
		if size+len(data) > 4<<20-1024 && len(groups) > 0 {
			break
		}
		if rev != cursor+1 {
			writeError(w, 409, "INVALID_CURSOR", "Missing habit revision")
			return
		}
		size += len(data) + 1
		cursor = rev
		groups = append(groups, json.RawMessage(data))
	}
	if err = rows.Err(); err != nil {
		internalError(w, err)
		return
	}
	writeJSON(w, 200, map[string]any{"groups": groups, "upperRevision": top, "nextCursor": cursor, "hasMore": cursor < top})
}

func loadHabit(tx *gorm.DB, ws, scope, key string) (*habitFact, error) {
	var row store.HabitState
	err := tx.Where("workspace_id=? AND scope=? AND entity_key=?", ws, scope, key).First(&row).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	var f habitFact
	if err = json.Unmarshal(row.Payload, &f); err != nil {
		return nil, err
	}
	return &f, nil
}

func (s *Server) habitPush(w http.ResponseWriter, r *http.Request) {
	scope, ok := habitScope(w, r)
	if !ok {
		return
	}
	var g habitGroup
	if !decodeJSON(w, r, &g) {
		return
	}
	if !habitID.MatchString(g.GroupID) || g.Revision != 0 || len(g.Changes) == 0 || len(g.Changes) > 4096 {
		writeError(w, 422, "INVALID_HABIT", "Invalid habit operation")
		return
	}
	ws, err := requestWorkspace(r)
	if err != nil {
		internalError(w, err)
		return
	}
	original, _ := json.Marshal(g)
	digest := digestKey(original)
	var reply []byte
	var candidate *habitFact
	err = s.writeInWorkspace(&ws, func(tx *gorm.DB) error {
		var receipt store.HabitGroup
		e := tx.Where("workspace_id=? AND scope=? AND group_id=?", ws.ID, scope, g.GroupID).First(&receipt).Error
		if e == nil {
			if receipt.Digest != digest {
				return errHabitConflict
			}
			reply = receipt.Payload
			return nil
		}
		if !errors.Is(e, gorm.ErrRecordNotFound) {
			return e
		}
		latest, err := habitRevision(tx, ws.ID, scope)
		if err != nil {
			return err
		}
		g.Revision = latest + 1
		staged := map[string]*habitFact{}
		for i := range g.Changes {
			change := &g.Changes[i]
			f := &change.After
			if f.Stamp != g.GroupID || staged[f.key()] != nil || !validHabitFact(*f, scope) {
				return errHabitInvalid
			}
			if scope == "journal" {
				if change.Before != nil || len(g.Changes) != 1 {
					return errHabitInvalid
				}
				for _, ref := range change.Parents {
					if !habitID.MatchString(ref) || ref == g.GroupID {
						return errHabitInvalid
					}
				}
			} else if len(change.Parents) != 0 {
				return errHabitInvalid
			}
			if b := change.Before; b != nil && (b.key() != f.key() || b.Owner != f.Owner || b.Day != f.Day || !validHabitFact(*b, scope)) {
				return errHabitInvalid
			}
			staged[f.key()] = f
		}
		for i := range g.Changes {
			ch := &g.Changes[i]
			f := &ch.After
			existing, err := loadHabit(tx, ws.ID, scope, f.key())
			if err != nil {
				return err
			}
			if existing != nil && (existing.Owner != f.Owner || existing.Day != f.Day) {
				return errHabitInvalid
			}
			matches := existing == nil && ch.Before == nil || existing != nil && ch.Before != nil && reflect.DeepEqual(existing.Value, ch.Before.Value)
			if existing != nil && scope == "journal" {
				for _, ref := range ch.Parents {
					if ref == existing.Stamp {
						matches = true
					}
				}
			}
			if existing != nil && f.Type == "day" {
				merged, ok := mergeHabitDay(existing, ch.Before, f)
				if !ok {
					candidate = existing
					return errHabitConflict
				}
				f.Value = merged
			} else if !matches && (existing == nil || !reflect.DeepEqual(existing.Value, f.Value)) {
				candidate = existing
				return errHabitConflict
			}
			if existing != nil && f.Type == "habit" {
				for _, k := range []string{"unit", "kind", "startDay", "createdAt"} {
					if existing.Value[k] != f.Value[k] {
						return errHabitInvalid
					}
				}
			}
			if f.Type != "setting" {
				h := staged["habit/"+f.Owner]
				if h == nil {
					h, err = loadHabit(tx, ws.ID, "core", "habit/"+f.Owner)
					if err != nil {
						return err
					}
				}
				if h == nil {
					return errHabitInvalid
				}
				if f.Type == "habit" && existing == nil && staged["rule/"+f.ID+"@"+h.Value["startDay"].(string)] == nil {
					return errHabitInvalid
				}
				if f.Type == "entry" && h.Value["kind"] == "check" || f.Type == "rule" && h.Value["kind"] == "check" && f.Value["target"] != float64(1) {
					return errHabitInvalid
				}
				if f.Type == "day" && h.Value["kind"] != "check" && len(f.Value["checks"].(map[string]any)) > 0 {
					return errHabitInvalid
				}
				if f.Day != "" && f.Type != "break" && f.Day < h.Value["startDay"].(string) {
					return errHabitInvalid
				}
			}
			data, _ := json.Marshal(f)
			row := store.HabitState{WorkspaceID: ws.ID, Scope: scope, EntityKey: f.key(), Owner: f.Owner, Stamp: g.GroupID, Payload: data}
			if err = tx.Save(&row).Error; err != nil {
				return err
			}
		}
		if scope == "core" {
			if err = validateHabitDays(tx, ws.ID, g.Changes); err != nil {
				return err
			}
		}
		reply, err = json.Marshal(g)
		if err != nil {
			return err
		}
		if len(reply) > 4<<20-1024 {
			return errHabitInvalid
		}
		return tx.Create(&store.HabitGroup{WorkspaceID: ws.ID, Scope: scope, GroupID: g.GroupID, Revision: g.Revision, Payload: reply, Digest: digest}).Error
	})
	switch {
	case errors.Is(err, errHabitConflict):
		writeJSON(w, 409, map[string]any{"conflict": true, "groupId": g.GroupID, "current": candidate})
	case errors.Is(err, errHabitInvalid):
		writeError(w, 422, "INVALID_HABIT", "Invalid habit data")
	case err != nil:
		internalError(w, err)
	default:
		writeJSON(w, 200, json.RawMessage(reply))
	}
}

// The sender can withdraw only check IDs already present in its observation.
// Concurrent checks and removals converge by union, regardless of delivery order.
func mergeHabitDay(current, before, after *habitFact) (map[string]any, bool) {
	a, b := current.Value, after.Value
	old := "open"
	if before != nil {
		old = before.Value["skipState"].(string)
	}
	if old == b["skipState"] {
		b["skipState"] = a["skipState"]
	}
	checks := b["checks"].(map[string]any)
	for id, v := range a["checks"].(map[string]any) {
		if other, ok := checks[id]; ok && !reflect.DeepEqual(v, other) {
			return nil, false
		}
		checks[id] = v
	}
	removed := map[string]bool{}
	for _, v := range []map[string]any{a, b} {
		for _, key := range v["removedCheckIds"].([]any) {
			removed[key.(string)] = true
		}
	}
	keys := make([]string, 0, len(removed))
	for key := range removed {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	b["removedCheckIds"] = keys
	if b["skipState"] == "skipped" {
		for k := range checks {
			if !removed[k] {
				return nil, false
			}
		}
	}
	return b, true
}
