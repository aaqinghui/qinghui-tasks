// Cross-row invariants are evaluated on the completed workspace transaction.
// Rule changes and day/entry writes take the same path, so a client can
// resolve a disputed date by changing its rule and facts in one group.
package httpapi

import (
	"encoding/json"
	"github.com/qinghui/tasks-server/internal/store"
	"gorm.io/gorm"
	"sort"
	"time"
)

func validateHabitDays(tx *gorm.DB, workspace string, changes []habitChange) error {
	owners := map[string]bool{}
	for _, c := range changes {
		owners[c.After.Owner] = true
	}
	for id := range owners {
		var rows []store.HabitState
		err := tx.Select("payload").Where("workspace_id=? AND scope=? AND owner=?", workspace, "core", id).Find(&rows).Error
		if err != nil {
			return err
		}
		var rules []habitFact
		var header habitFact
		skipped, recorded := map[string]bool{}, map[string]bool{}
		for _, row := range rows {
			var f habitFact
			if err = json.Unmarshal(row.Payload, &f); err != nil {
				return err
			}
			switch f.Type {
			case "habit":
				header = f
			case "rule":
				if f.Value["voidedAt"] == nil {
					rules = append(rules, f)
				}
			case "entry":
				if f.Value["voidedAt"] == nil {
					recorded[f.Day] = true
				}
			case "day":
				skipped[f.Day] = f.Value["skipState"] == "skipped"
				removed := map[string]bool{}
				for _, v := range f.Value["removedCheckIds"].([]any) {
					removed[v.(string)] = true
				}
				for key := range f.Value["checks"].(map[string]any) {
					if !removed[key] {
						recorded[f.Day] = true
					}
				}
			}
		}
		sort.Slice(rules, func(i, j int) bool { return rules[i].Day < rules[j].Day })
		if header.ID == "" || len(rules) == 0 || rules[0].Day != header.Value["startDay"] {
			return errHabitInvalid
		}
		for day := range recorded {
			i := sort.Search(len(rules), func(i int) bool { return rules[i].Day > day }) - 1
			end, _ := header.Value["endDay"].(string)
			if i < 0 || skipped[day] || end != "" && day > end {
				return errHabitConflict
			}
			rule := rules[i].Value
			if rule["mode"] == "weekdays" {
				d, err := time.Parse("2006-01-02", day)
				if err != nil {
					return errHabitInvalid
				}
				bit := (int(d.Weekday()) + 6) % 7
				if int(rule["weekdayMask"].(float64))&(1<<bit) == 0 {
					return errHabitConflict
				}
			}
		}
	}
	return nil
}
