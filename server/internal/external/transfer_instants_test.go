// The calendar grid uses inclusive final days, but transfer needs exclusive
// instants in UTC. Verify the JSON consumed by another device, not just the
// event timezone fields returned by the legacy endpoint.
package external

import (
	"encoding/json"
	"testing"
	"time"
)

func TestTransferMidnight(t *testing.T) {
	from := time.Date(2027, 1, 13, 4, 30, 0, 0, time.UTC)
	row, ok := toOccurrence(StoredEvent{ID: "abc", Timezone: "America/New_York"}, from, from.Add(30*time.Minute))
	data, _ := json.Marshal(row)
	var wire map[string]any
	if err := json.Unmarshal(data, &wire); err != nil {
		t.Fatal(err)
	}
	if !ok || row.StartDate != "2027-01-12" || row.EndDate != row.StartDate || wire["startUtc"] != "2027-01-13T04:30:00Z" || wire["endUtc"] != "2027-01-13T05:00:00Z" {
		t.Fatalf("lost midnight boundary: %s", data)
	}
}
