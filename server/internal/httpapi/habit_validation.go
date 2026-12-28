// Strict per-domain allowlists protect the boundary between ordinary habit
// facts, optional journal content and display preferences. Unknown or malformed
// dates must be rejected before they can corrupt an incremental cursor.
package httpapi

import (
	"math"
	"regexp"
	"strings"
	"time"
)

var habitID = regexp.MustCompile("^[a-zA-Z0-9_-]{1,80}$")

func hday(v any) bool {
	s, ok := v.(string)
	if !ok {
		return false
	}
	_, err := time.Parse("2006-01-02", s)
	return err == nil && len(s) == 10
}
func hnum(v any, low, high float64) bool {
	n, ok := v.(float64)
	return ok && n >= low && n <= high && n == math.Trunc(n)
}
func hstr(v any, max int) bool {
	s, ok := v.(string)
	return ok && s != "" && strings.TrimSpace(s) == s && len(s) <= max
}
func htime(v any) bool { return hnum(v, 0, 9007199254740991) }
func hfields(v map[string]any, s string) bool {
	names := strings.Fields(s)
	if len(v) != len(names) {
		return false
	}
	for _, n := range names {
		if _, ok := v[n]; !ok {
			return false
		}
	}
	return true
}
func hrecord(v map[string]any) bool {
	_, ok := v["backfilled"].(bool)
	return ok && htime(v["recordedAt"]) && hstr(v["zone"], 80) && hnum(v["offsetMinutes"], -840, 840)
}
func validHabitFact(f habitFact, scope string) bool {
	if !habitID.MatchString(f.Owner) || !habitID.MatchString(f.Stamp) {
		return false
	}
	v := f.Value
	if f.Type == "habit" || f.Type == "setting" {
		if f.Day != "" || f.ID != f.Owner {
			return false
		}
	} else if !hday(f.Day) {
		return false
	} else if f.Type == "entry" || f.Type == "break" {
		if !habitID.MatchString(f.ID) {
			return false
		}
	} else if f.ID != f.Owner+"@"+f.Day {
		return false
	}
	if scope == "preferences" {
		if f.Type != "setting" || !hfields(v, "value") {
			return false
		}
		if f.ID == "tabPosition" {
			return hnum(v["value"], -1, 5)
		}
		_, ok := v["value"].(bool)
		return ok && (f.ID == "todayVisible" || f.ID == "todayCollapsed" || f.ID == "calendarVisible")
	}
	if scope == "journal" {
		text, ok := v["text"].(string)
		return f.Type == "note" && ok && hfields(v, "text updatedAt cleared") && len(text) <= 8192 && v["cleared"] == (text == "") && htime(v["updatedAt"])
	}
	if scope != "core" || v["voidedAt"] != nil && !htime(v["voidedAt"]) {
		return false
	}
	switch f.Type {
	case "habit":
		if !hfields(v, "name period kind unit step startDay endDay reminderMinutes journalShortcut iconKey colorKey sortKey archivedOn deletedOn createdAt updatedAt") {
			return false
		}
		if !hday(v["startDay"]) || !hstr(v["name"], 1024) || !hstr(v["unit"], 128) || !hnum(v["step"], 1, 999999) || !hnum(v["iconKey"], 0, 9) || !hnum(v["colorKey"], 0, 4) || !hnum(v["sortKey"], -9007199254740991, 9007199254740991) || !htime(v["createdAt"]) || !htime(v["updatedAt"]) {
			return false
		}
		for _, k := range []string{"archivedOn", "deletedOn", "endDay"} {
			if v[k] != nil && !hday(v[k]) {
				return false
			}
		}
		if v["endDay"] != nil && v["endDay"].(string) < v["startDay"].(string) {
			return false
		}
		switch v["kind"] {
		case "check":
			if v["step"] != float64(1) || v["unit"] != "次" {
				return false
			}
		case "count":
			if v["unit"] != "次" {
				return false
			}
		case "quantity":
		case "minutes":
			if v["unit"] != "分钟" {
				return false
			}
		default:
			return false
		}
		switch v["period"] {
		case "any", "morning", "afternoon", "evening":
		default:
			return false
		}
		if _, ok := v["journalShortcut"].(bool); !ok {
			return false
		}
		minutes, ok := v["reminderMinutes"].([]any)
		if !ok || len(minutes) > 32 {
			return false
		}
		prev := -1.0
		for _, n := range minutes {
			if !hnum(n, 0, 1439) || n.(float64) <= prev {
				return false
			}
			prev = n.(float64)
		}
		return true
	case "rule":
		if !hfields(v, "target mode weekdayMask quotaDays voidedAt") || !hnum(v["target"], 1, 999999) {
			return false
		}
		switch v["mode"] {
		case "daily":
			return hnum(v["weekdayMask"], 0, 0) && hnum(v["quotaDays"], 0, 0)
		case "weekdays":
			return hnum(v["weekdayMask"], 1, 127) && hnum(v["quotaDays"], 0, 0)
		case "weekQuota":
			return hnum(v["weekdayMask"], 0, 0) && hnum(v["quotaDays"], 1, 7)
		}
	case "break":
		if !hfields(v, "reason untilDay voidedAt") {
			return false
		}
		switch v["reason"] {
		case "pause", "archive", "delete", "ended":
		default:
			return false
		}
		if v["voidedAt"] != nil {
			return v["untilDay"] == f.Day
		}
		return v["untilDay"] == nil || hday(v["untilDay"]) && v["untilDay"].(string) > f.Day
	case "entry":
		return hfields(v, "amount recordedAt zone offsetMinutes backfilled voidedAt") && hrecord(v) && hnum(v["amount"], 1, 999999)
	case "day":
		if !hfields(v, "checks removedCheckIds skipState") || v["skipState"] != "open" && v["skipState"] != "skipped" {
			return false
		}
		checks, ok := v["checks"].(map[string]any)
		if !ok {
			return false
		}
		for k, raw := range checks {
			c, ok := raw.(map[string]any)
			if !ok || !habitID.MatchString(k) || len(c) != 4 || !hrecord(c) {
				return false
			}
		}
		removed, ok := v["removedCheckIds"].([]any)
		if !ok {
			return false
		}
		seen := map[string]bool{}
		for _, raw := range removed {
			k, ok := raw.(string)
			if !ok || !habitID.MatchString(k) || seen[k] {
				return false
			}
			seen[k] = true
		}
		if v["skipState"] == "skipped" {
			for k := range checks {
				if !seen[k] {
					return false
				}
			}
		}
		return true
	}
	return false
}
