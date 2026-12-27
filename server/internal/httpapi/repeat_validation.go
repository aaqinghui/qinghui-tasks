// Validate persisted recurrence inputs against the Flutter reader before
// recording a mutation. Existing malformed historical rows are represented
// as read-only unknown rules on negotiated pulls, never rewritten in place.
package httpapi

import (
	"math"
	"regexp"
	"strings"
)

const repeatQuarantineCapability = "task-repeat-quarantine-v1"
const unreadableRepeat = "unsupported_legacy_rule"

var repeatClock = regexp.MustCompile(`^([01]?[0-9]|2[0-3]):[0-5][0-9]$`)

func ruleInt(v any, min, max float64) bool {
	n, ok := v.(float64)
	return ok && math.Trunc(n) == n && n >= min && n <= max
}
func ruleDay(v any) bool {
	d, ok := v.(string)
	return ok && validDay(d)
}
func ruleStrings(value any) bool {
	values, ok := value.([]any)
	if !ok {
		return false
	}
	for _, v := range values {
		if _, ok := v.(string); !ok {
			return false
		}
	}
	return true
}
func monthlyWeek(order, weekday any) bool {
	return (order == float64(-1) || ruleInt(order, 1, 5)) && ruleInt(weekday, 0, 6)
}

func validRepeatRule(rule map[string]any) bool {
	if len(rule) == 0 {
		return true
	}
	enabled, exists := rule["enabled"]
	if exists && enabled != nil {
		if _, ok := enabled.(bool); !ok {
			return false
		}
	}
	kind := rule["type"]
	if kind == nil {
		kind = rule["frequency"]
	}
	if kind == nil && enabled != false {
		return false
	}
	if kind != nil {
		name, ok := kind.(string)
		if !ok || strings.TrimSpace(name) == "" || name == unreadableRepeat || (enabled == true && name == "none") {
			return false
		}
	}
	if value, ok := rule["interval"]; ok && !ruleInt(value, 1, math.MaxInt64) {
		return false
	}
	switch rule["endType"] {
	case nil, "never", "none":
	case "count":
		if !ruleInt(rule["endCount"], 1, math.MaxInt64) {
			return false
		}
	case "date":
		until := rule["endDate"]
		if until == nil {
			until = rule["until"]
		}
		if until == nil {
			until = rule["untilDate"]
		}
		if !ruleDay(until) {
			return false
		}
	default:
		return false
	}
	for _, key := range []string{"until", "untilDate", "endDate"} {
		if d := rule[key]; d != nil && d != "" && !ruleDay(d) {
			return false
		}
	}
	if raw := rule["excludeDates"]; raw != nil {
		dates, ok := raw.([]any)
		if !ok {
			return false
		}
		for _, value := range dates {
			if !ruleDay(value) {
				return false
			}
		}
	}
	for _, bounds := range []struct {
		name     string
		min, max float64
	}{{"weekDays", 0, 6}, {"monthDays", 1, 31}, {"months", 1, 12}} {
		if raw := rule[bounds.name]; raw != nil {
			items, ok := raw.([]any)
			if !ok {
				return false
			}
			for _, item := range items {
				if !ruleInt(item, bounds.min, bounds.max) {
					return false
				}
			}
		}
	}
	_, hasMonth := rule["lunarMonth"]
	_, hasDay := rule["lunarDay"]
	// Legacy rows may have neither coordinate. Reject partial or invalid pairs.
	if hasMonth || hasDay {
		if !ruleInt(rule["lunarMonth"], 1, 12) || !ruleInt(rule["lunarDay"], 1, 30) {
			return false
		}
	}
	if v := rule["lunarLeap"]; v != nil {
		if _, ok := v.(bool); !ok {
			return false
		}
	}
	if rule["monthlyRepeatMode"] == "weekday" {
		items, ok := rule["monthlyWeekRules"].([]any)
		if !ok && rule["monthlyWeekRules"] != nil {
			return false
		}
		if len(items) == 0 && !monthlyWeek(rule["monthlyWeekOrder"], rule["monthlyWeekday"]) {
			return false
		}
		for _, v := range items {
			item, ok := v.(map[string]any)
			if !ok || !monthlyWeek(item["order"], item["weekday"]) {
				return false
			}
		}
	}
	if rule["instances"] == nil {
		return true
	}
	entries, ok := rule["instances"].(map[string]any)
	if !ok {
		return false
	}
	for key, raw := range entries {
		item, ok := raw.(map[string]any)
		if !validDay(key) || !ok || !validRepeatInstance(item) {
			return false
		}
	}
	return true
}

func validRepeatInstance(item map[string]any) bool {
	for _, key := range []string{"date", "endDate", "deadlineDate"} {
		value := item[key]
		if value != nil && !(key == "endDate" && value == "") && !ruleDay(value) {
			return false
		}
	}
	for _, key := range []string{"completed", "deleted"} {
		if v, present := item[key]; present {
			if _, ok := v.(bool); !ok {
				return false
			}
		}
	}
	for _, key := range []string{"time", "dueTime", "endTime"} {
		if v := item[key]; v != nil && v != "" {
			s, ok := v.(string)
			if !ok || !repeatClock.MatchString(s) {
				return false
			}
		}
	}
	for _, key := range []string{"projectId", "categoryId", "title", "kanbanStatus", "priority", "note", "url"} {
		if v := item[key]; v != nil {
			if _, ok := v.(string); !ok {
				return false
			}
		}
	}
	// Omission inherits the series, while an empty list explicitly clears it.
	if raw := item["reminderTimes"]; raw != nil {
		values, ok := raw.([]any)
		if !ok {
			return false
		}
		for _, v := range values {
			clock, ok := v.(string)
			if !ok || !repeatClock.MatchString(clock) {
				return false
			}
		}
	}
	for _, key := range []string{"tagIds", "tagNames"} {
		if v := item[key]; v != nil && !ruleStrings(v) {
			return false
		}
	}
	if raw := item["checklistItems"]; raw != nil {
		checks, ok := raw.([]any)
		if !ok {
			return false
		}
		for _, value := range checks {
			check, ok := value.(map[string]any)
			if !ok {
				return false
			}
			for _, key := range []string{"id", "title"} {
				if v := check[key]; v != nil {
					if _, ok := v.(string); !ok {
						return false
					}
				}
			}
			if v := check["completed"]; v != nil {
				if _, ok := v.(bool); !ok {
					return false
				}
			}
			if v := check["sortOrder"]; v != nil && !ruleInt(v, math.MinInt64, math.MaxInt64) {
				return false
			}
		}
	}
	return true
}

// Preserve log identity, order and payload evidence. A later valid upsert
// replaces this opaque rule via the ordinary incremental merge path.
func isolateInvalidRepeat(entity any) {
	task, ok := entity.(map[string]any)
	if !ok || task["repeat"] == nil {
		return
	}
	raw := task["repeat"]
	rule, object := raw.(map[string]any)
	if !object || !validRepeatRule(rule) {
		task["repeat"] = map[string]any{"type": unreadableRepeat, "originalRule": raw}
	}
}
