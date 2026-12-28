// Direct API and legacy writes have no client event envelope. Compare their
// persisted task maps in the existing write transaction and record only what
// can be proved, without copying previous text into a permanent event body.
package httpapi

import (
	"encoding/json"
	"reflect"
	"time"

	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
)

func captureDirectHistory(tx *gorm.DB, ws string, t store.Task) error {
	if t.PurgedAt != nil {
		return clearTaskHistory(tx, ws, t.ID)
	}
	if tx.Statement.Context.Value(historyAttached{}) == true {
		return nil
	}
	var last store.SyncChange
	result := tx.Where("workspace_id=? AND entity_type=? AND entity_id=?", ws, "task", t.ID).Order("revision DESC").Limit(1).Find(&last)
	if result.Error != nil {
		return result.Error
	}
	var previous map[string]any
	if result.RowsAffected != 0 {
		if err := json.Unmarshal(last.PayloadJSON, &previous); err != nil {
			return err
		}
	}
	raw, err := json.Marshal(taskMap(t))
	if err != nil {
		return err
	}
	var current map[string]any
	if err := json.Unmarshal(raw, &current); err != nil {
		return err
	}
	now := time.Now().UTC()
	op := newID("history")
	day := ""
	ordinal := 0
	heads := map[string]string{}
	// The direct command observes committed facts in this workspace, even if
	// the previous writer was Flutter. Match the original occurrence as well.
	var prior []store.TaskHistoryRow
	if err := tx.Select("target", "body").Where("workspace_id=? AND task_id=? AND kind='fact'", ws, t.ID).Order("sequence DESC").Find(&prior).Error; err != nil {
		return err
	}
	rejected := map[string]bool{}
	for _, r := range prior {
		var e map[string]any
		if err := json.Unmarshal([]byte(r.Body), &e); err != nil {
			return err
		}
		if e["kind"] == "seriesBaseline" {
			continue
		}
		if e["kind"] == "resolve" {
			ids, _ := e["from"].([]any)
			for _, v := range ids {
				rejected[historyID(v)] = true
			}
		}
		d, _ := e["originalDate"].(string)
		if heads[d] == "" && !rejected[r.Target] {
			heads[d] = r.Target
		}
	}
	emit := func(kind, item string, before, after any) error {
		id := newID("event")
		event := map[string]any{"schema": 1, "eventId": id, "operationId": op, "ordinal": ordinal,
			"mutationId": op, "kind": kind, "actorRef": "self", "source": "unknown", "taskId": t.ID, "projectAfter": t.ProjectID,
			"resultVersion": t.Version, "occurredAtUtc": now.UnixMilli(), "committedAtUtc": now.UnixMilli(),
			"localDay": now.Format("2006-01-02"), "offsetMinutes": 0, "coverage": "server"}
		if prior, ok := previous["projectId"].(string); ok && prior != "" {
			event["projectBefore"] = prior
		}
		if day != "" {
			event["originalDate"] = day
		}
		if item != "" {
			event["itemId"] = item
		}
		if before != nil || after != nil {
			event["from"] = before
			event["to"] = after
		}
		if parent := heads[day]; parent != "" {
			event["parents"] = []string{parent}
		}
		heads[day] = id
		ordinal++
		if err := insertHistory(tx, ws, "fact", id, t.ID, event, nil); err != nil {
			return err
		}
		return bindHistoryVersion(tx, ws, id, t.ID, t.Version)
	}
	if previous == nil {
		if t.Version != 1 {
			return nil
		}
		return emit("create", "", nil, nil)
	}
	if !reflect.DeepEqual(previous["deletedAt"], current["deletedAt"]) {
		if current["deletedAt"] != nil {
			return emit("trash", "", nil, nil)
		}
		if err := emit("restore", "", nil, nil); err != nil {
			return err
		}
	}
	for _, field := range []string{"title", "note", "url", "status", "projectId", "priority", "pinned", "categoryId", "parentId", "kanbanColumnId", "deadlineDate", "reminderTimes", "tagIds", "repeat"} {
		a, b := previous[field], current[field]
		if reflect.DeepEqual(a, b) {
			continue
		}
		kind := field
		switch field {
		case "title", "note", "url":
			a = nil
			b = nil
		case "status":
			kind = "reopen"
			if b == "completed" {
				kind = "complete"
			} else if b == "cancelled" {
				kind = "cancel"
			}
		case "projectId":
			kind = "project"
		case "categoryId":
			kind = "category"
		case "parentId":
			kind = "parent"
		case "kanbanColumnId":
			kind = "column"
		case "deadlineDate":
			kind = "deadline"
		case "reminderTimes":
			kind = "reminders"
		case "tagIds":
			kind = "labels"
			a = nil
			b = nil
		case "repeat":
			rule := func(value any) (map[string]any, map[string]any) {
				fields := map[string]any{}
				var instances map[string]any
				values, _ := value.(map[string]any)
				for k, v := range values {
					if k == "instances" {
						instances, _ = v.(map[string]any)
					} else {
						fields[k] = v
					}
				}
				return fields, instances
			}
			oldRule, oldRows := rule(a)
			newRule, newRows := rule(b)
			dates := map[string]bool{}
			for k := range oldRows {
				dates[k] = true
			}
			for k := range newRows {
				dates[k] = true
			}
			for k := range dates {
				if _, err := time.Parse("2006-01-02", k); err != nil {
					continue
				}
				day = k
				prev, _ := oldRows[k].(map[string]any)
				next, _ := newRows[k].(map[string]any)
				if reflect.DeepEqual(prev, next) {
					continue
				}
				for _, key := range []string{"completed", "deleted", "title", "note", "date", "time", "endDate", "endTime", "priority", "kanbanStatus", "checklistItems"} {
					if reflect.DeepEqual(prev[key], next[key]) {
						continue
					}
					name := key
					var from, to any
					switch key {
					case "completed":
						completed := func(state, root map[string]any) bool {
							if value, ok := state["completed"].(bool); ok {
								return value
							}
							return root["completed"] == true || root["status"] == "completed"
						}
						was, done := completed(prev, previous), completed(next, current)
						if was == done {
							continue
						}
						name = "reopen"
						if done {
							name = "complete"
						}
						from = was
						to = done
					case "deleted":
						name = "unskip"
						if next[key] == true {
							name = "skip"
						}
					case "date", "time", "endDate", "endTime":
						name = "schedule"
						from = prev[key]
						to = next[key]
					case "priority":
						from = prev[key]
						to = next[key]
					case "kanbanStatus":
						name = "column"
						from = prev[key]
						to = next[key]
					case "checklistItems":
						left, right := prev[key], next[key]
						if left == nil {
							left = previous[key]
						}
						if right == nil {
							right = current[key]
						}
						if err := compareHistoryItems(left, right, emit); err != nil {
							return err
						}
						continue
					}
					if err := emit(name, "", from, to); err != nil {
						return err
					}
				}
			}
			day = ""
			if reflect.DeepEqual(oldRule, newRule) {
				continue
			}
			a = map[string]any{"kind": oldRule["type"], "interval": oldRule["interval"], "until": oldRule["until"]}
			b = map[string]any{"kind": newRule["type"], "interval": newRule["interval"], "until": newRule["until"]}
		}
		if err := emit(kind, "", a, b); err != nil {
			return err
		}
	}
	schedule := func(m map[string]any) []any { return []any{m["dueDate"], m["dueTime"], m["endDate"], m["endTime"]} }
	if !reflect.DeepEqual(schedule(previous), schedule(current)) {
		if err := emit("schedule", "", schedule(previous), schedule(current)); err != nil {
			return err
		}
	}
	return compareHistoryItems(previous["checklistItems"], current["checklistItems"], emit)
}

func compareHistoryItems(previous, current any, emit func(string, string, any, any) error) error {
	order := func(v any) []string {
		rows, _ := v.([]any)
		var keys []string
		for _, raw := range rows {
			m, _ := raw.(map[string]any)
			keys = append(keys, historyID(m["id"]))
		}
		return keys
	}
	items := func(v any) map[string]map[string]any {
		out := map[string]map[string]any{}
		rows, _ := v.([]any)
		for _, v := range rows {
			row, _ := v.(map[string]any)
			if id := historyID(row["id"]); id != "" {
				out[id] = row
			}
		}
		return out
	}
	old, next := items(previous), items(current)
	for id, row := range next {
		before := old[id]
		if before == nil {
			if err := emit("itemAdd", id, nil, row["completed"]); err != nil {
				return err
			}
			continue
		}
		if row["title"] != before["title"] {
			if err := emit("itemTitle", id, nil, nil); err != nil {
				return err
			}
		}
		if (row["completed"] == true) != (before["completed"] == true) {
			kind := "itemReopen"
			if row["completed"] == true {
				kind = "itemComplete"
			}
			if err := emit(kind, id, before["completed"] == true, row["completed"] == true); err != nil {
				return err
			}
		}
	}
	for id := range old {
		if next[id] == nil {
			if err := emit("itemRemove", id, nil, nil); err != nil {
				return err
			}
		}
	}
	if len(old) == len(next) && !reflect.DeepEqual(order(previous), order(current)) {
		for id := range old {
			if next[id] == nil {
				return nil
			}
		}
		return emit("itemOrder", "", nil, nil)
	}
	return nil
}
