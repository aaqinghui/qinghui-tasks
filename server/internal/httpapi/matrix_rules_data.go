// Strict matrix codec paired with lib/domain/models/matrix_rules.dart.
// No task identities are looked up by the server: missing references may
// arrive later, and must not expose a different workspace through validation.
package httpapi

import (
	"bytes"
	"encoding/json"
	"regexp"
	"strings"
	"unicode"
	"unicode/utf8"
)

type ruleObject = map[string]any

var ruleID = regexp.MustCompile("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")

func ruleString(v any) string { s, _ := v.(string); return s }
func ruleText(v any, limit int) bool {
	s := ruleString(v)
	return s != "" && s == strings.TrimSpace(s) && utf8.RuneCountInString(s) <= limit && strings.IndexFunc(s, unicode.IsControl) < 0
}
func ruleFields(m ruleObject, keys string) bool {
	fields := strings.Fields(keys)
	if len(m) != len(fields) {
		return false
	}
	for _, k := range fields {
		if _, ok := m[k]; !ok {
			return false
		}
	}
	return true
}
func ruleNumber(v any) int64 {
	n, ok := v.(json.Number)
	if !ok {
		return -1
	}
	i, err := n.Int64()
	if err != nil {
		return -1
	}
	return i
}
func ruleDays(v any) bool { n := ruleNumber(v); return n >= 0 && n <= 365 }
func ruleZone(v any) bool {
	switch ruleString(v) {
	case "importantUrgent", "importantNotUrgent", "notImportantUrgent", "notImportantNotUrgent":
		return true
	}
	return false
}
func ruleSource(v any) bool {
	switch ruleString(v) {
	case "schedule", "earliest", "deadlineFirst", "deadlineOnly":
		return true
	}
	return false
}
func validRuleAtom(c ruleObject, limited bool, budget *int) bool {
	t := ruleString(c["type"])
	switch t {
	case "tag", "priority", "project", "category":
		k := "ids"
		if t == "priority" {
			k = "values"
		}
		if t == "tag" {
			k = "refs"
			if !ruleFields(c, "type refs match") || (c["match"] != "any" && c["match"] != "all") {
				return false
			}
		} else if !ruleFields(c, "type "+k) {
			return false
		}
		values, ok := c[k].([]any)
		if !ok || len(values) == 0 || len(values) > 64 {
			return false
		}
		owner := ""
		for _, v := range values {
			if t == "tag" {
				r, _ := v.(ruleObject)
				if !ruleFields(r, "projectId tagId") || !ruleText(r["projectId"], 128) || !ruleText(r["tagId"], 128) {
					return false
				}
				if owner != "" && c["match"] == "all" && owner != r["projectId"] {
					return false
				}
				owner = ruleString(r["projectId"])
			} else if t == "priority" {
				switch ruleString(v) {
				case "high", "medium", "low", "none":
				default:
					return false
				}
			} else if !ruleText(v, 128) {
				return false
			}
		}
		return true
	case "pinned":
		_, ok := c["value"].(bool)
		return ok && ruleFields(c, "type value")
	case "span":
		return ruleFields(c, "type op days") && (c["op"] == "gte" || c["op"] == "lte") && ruleNumber(c["days"]) >= 1 && ruleNumber(c["days"]) <= 3650
	case "date":
		if limited || !ruleSource(c["source"]) {
			return false
		}
		if c["op"] == "range" {
			return ruleFields(c, "type source op fromDays toDays") && ruleDays(c["fromDays"]) && ruleDays(c["toDays"]) && ruleNumber(c["fromDays"]) <= ruleNumber(c["toDays"])
		}
		return ruleFields(c, "type source op") && (c["op"] == "overdue" || c["op"] == "today" || c["op"] == "missing")
	case "window":
		if limited || !ruleDays(c["days"]) || !ruleSource(c["source"]) {
			return false
		}
		if _, ok := c["overdue"].(bool); !ok {
			return false
		}
		if x, present := c["long"]; present {
			l, _ := x.(ruleObject)
			return ruleFields(c, "type source days overdue long") && ruleFields(l, "when days") && ruleDays(l["days"]) && validRuleGroup(l["when"], false, true, budget)
		}
		return ruleFields(c, "type source days overdue")
	}
	return false
}
func validRuleGroup(v any, window, limited bool, budget *int) bool {
	g, _ := v.(ruleObject)
	if !ruleFields(g, "match include exclude") {
		return false
	}
	a, ok := g["include"].([]any)
	b, ok2 := g["exclude"].([]any)
	if !ok || !ok2 {
		return false
	}
	if g["match"] == "never" {
		return len(a)+len(b) == 0
	}
	if (g["match"] != "all" && g["match"] != "any") || len(a) == 0 || len(a)+len(b) > 24 {
		return false
	}
	for i, items := range [][]any{a, b} {
		for _, v := range items {
			c, _ := v.(ruleObject)
			if c["type"] == "window" {
				if !window || i != 0 {
					return false
				}
				window = false
			}
			*budget--
			if *budget < 0 || !validRuleAtom(c, limited, budget) {
				return false
			}
		}
	}
	return true
}
func normalizeMatrix(raw json.RawMessage) ([]byte, bool) {
	var doc ruleObject
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.UseNumber()
	if dec.Decode(&doc) != nil || !ruleFields(doc, "schema activeId profiles") || ruleNumber(doc["schema"]) != 1 {
		return nil, false
	}
	ps, ok := doc["profiles"].([]any)
	if !ok || len(ps) > 20 {
		return nil, false
	}
	ids := map[string]bool{"builtin:classic@1": true, "builtin:deadline@1": true, "builtin:priority@1": true}
	names := map[string]bool{"清辉默认": true, "截止优先": true, "优先级模式": true, "标签与分类": true, "长短期": true}
	for _, v := range ps {
		p, _ := v.(ruleObject)
		id, n := ruleString(p["id"]), ruleString(p["name"])
		if !ruleID.MatchString(id) || ids[id] || !ruleText(n, 40) || names[n] {
			return nil, false
		}
		ids[id] = true
		names[n] = true
		budget := 128
		switch ruleString(p["mode"]) {
		case "priorityMap":
			m, _ := p["mapping"].(ruleObject)
			if !ruleFields(p, "id name mode mapping exceptions") || !ruleFields(m, "high medium low none") {
				return nil, false
			}
			for _, zone := range m {
				if !ruleZone(zone) {
					return nil, false
				}
			}
		case "axes":
			if !ruleFields(p, "id name mode importance urgency exceptions") || !validRuleGroup(p["importance"], false, false, &budget) || !validRuleGroup(p["urgency"], true, false, &budget) {
				return nil, false
			}
		default:
			return nil, false
		}
		exceptions, ok := p["exceptions"].([]any)
		if !ok || len(exceptions) > 32 {
			return nil, false
		}
		seen := map[string]bool{}
		for _, item := range exceptions {
			e, _ := item.(ruleObject)
			key := ruleString(e["id"])
			_, enabled := e["enabled"].(bool)
			if !ruleFields(e, "id enabled when quadrant") || !enabled || !ruleID.MatchString(key) || seen[key] || !ruleZone(e["quadrant"]) || !validRuleGroup(e["when"], false, false, &budget) {
				return nil, false
			}
			seen[key] = true
		}
	}
	if !ids[ruleString(doc["activeId"])] {
		return nil, false
	}
	var buf bytes.Buffer
	enc := json.NewEncoder(&buf)
	enc.SetEscapeHTML(false)
	if enc.Encode(doc) != nil {
		return nil, false
	}
	b := bytes.TrimSpace(buf.Bytes())
	return b, len(b) <= 256*1024
}
