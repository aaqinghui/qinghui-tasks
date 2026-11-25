package httpapi

import "encoding/json"

// Clients predating deadlineDate sometimes rebuild the repeat object on an edit.
// Keep just the previously stored deadline from those otherwise valid instance writes.
func keepLegacyInstanceDeadlines(previous []byte, incoming json.RawMessage) json.RawMessage {
	var oldRule, newRule map[string]json.RawMessage
	if json.Unmarshal(previous, &oldRule) != nil || json.Unmarshal(incoming, &newRule) != nil || newRule == nil {
		return incoming
	}
	var oldInstances, newInstances map[string]json.RawMessage
	if json.Unmarshal(oldRule["instances"], &oldInstances) != nil {
		return incoming
	}
	if raw, ok := newRule["instances"]; ok && json.Unmarshal(raw, &newInstances) != nil {
		return incoming
	}
	if newInstances == nil {
		newInstances = map[string]json.RawMessage{}
	}
	changed := false
	for date, old := range oldInstances {
		var oldInstance, newInstance map[string]json.RawMessage
		if json.Unmarshal(old, &oldInstance) != nil {
			continue
		}
		deadline, ok := oldInstance["deadlineDate"]
		if !ok {
			continue
		}
		if raw, ok := newInstances[date]; ok && json.Unmarshal(raw, &newInstance) != nil {
			continue
		}
		if _, ok = newInstance["deadlineDate"]; ok {
			continue
		}
		if newInstance == nil {
			newInstance = map[string]json.RawMessage{}
		}
		newInstance["deadlineDate"] = deadline
		newInstances[date], _ = json.Marshal(newInstance)
		changed = true
	}
	if !changed {
		return incoming
	}
	newRule["instances"], _ = json.Marshal(newInstances)
	result, _ := json.Marshal(newRule)
	return result
}
