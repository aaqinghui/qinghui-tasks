package external

import (
	"fmt"
	"sort"
	"strings"
	"time"

	"github.com/teambition/rrule-go"
)

// StoredEvent is the cached form of one VEVENT. Recurrence fields keep the raw
// RFC 5545 strings so expansion can be redone when the query window changes.
type StoredEvent struct {
	ID             string
	SubscriptionID string
	CalendarID     string
	CalendarName   string
	CalendarColor  string
	UID            string
	RecurrenceID   string
	Summary        string
	Description    string
	Location       string
	StartAt        time.Time
	EndAt          time.Time
	AllDay         bool
	Timezone       string
	RRules         []string
	RDates         []string
	ExDates        []string
	Status         string
	URL            string
	SourceName     string
}

// Expand turns stored events into occurrences overlapping [from, to]. Events are
// grouped by calendar and UID so a recurrence exception overrides its master.
// Output is capped (1000 per series, 5000 total) to keep one query bounded.
func Expand(events []StoredEvent, from, to time.Time) []Occurrence {
	groups := make(map[string][]StoredEvent)
	for _, event := range events {
		groups[event.CalendarID+"\x00"+event.UID] = append(groups[event.CalendarID+"\x00"+event.UID], event)
	}
	var result []Occurrence
	for _, group := range groups {
		result = append(result, expandGroup(group, from, to)...)
		if len(result) >= 5000 {
			break
		}
	}
	sort.Slice(result, func(i, j int) bool {
		if result[i].StartDate != result[j].StartDate {
			return result[i].StartDate < result[j].StartDate
		}
		if result[i].StartTime != result[j].StartTime {
			return result[i].StartTime < result[j].StartTime
		}
		return result[i].Title < result[j].Title
	})
	if len(result) > 5000 {
		result = result[:5000]
	}
	return result
}

func expandGroup(events []StoredEvent, from, to time.Time) []Occurrence {
	var master *StoredEvent
	exceptions := make(map[string]StoredEvent)
	for i := range events {
		event := events[i]
		if event.RecurrenceID == "" {
			// Among duplicate masters, use the earliest start as the base event.
			if master == nil || event.StartAt.Before(master.StartAt) {
				copy := event
				master = &copy
			}
		} else {
			exceptions[event.RecurrenceID] = event
		}
	}
	if master == nil {
		return nil
	}
	if strings.EqualFold(master.Status, "cancelled") {
		// A cancelled master suppresses the whole series, including its
		// exceptions.
		return nil
	}
	if len(master.RRules) == 0 && len(master.RDates) == 0 {
		var result []Occurrence
		if occurrence, ok := toOccurrence(*master, master.StartAt, master.EndAt); ok && overlap(occurrenceStart(master, master.StartAt), occurrenceEnd(master, master.EndAt, master.StartAt), from, to) {
			result = append(result, occurrence)
		}
		return result
	}
	loc := mustLocation(master.Timezone)
	startLocal := master.StartAt.In(loc)
	set := &rrule.Set{}
	set.DTStart(startLocal)
	validRule := false
	for _, raw := range master.RRules {
		rule := strings.TrimSpace(raw)
		if strings.HasPrefix(strings.ToUpper(rule), "RRULE:") {
			rule = strings.TrimSpace(rule[len("RRULE:"):])
		}
		option, err := rrule.StrToROptionInLocation(rule, loc)
		if err != nil {
			continue
		}
		option.Dtstart = startLocal
		parsed, err := rrule.NewRRule(*option)
		if err != nil {
			continue
		}
		set.RRule(parsed)
		validRule = true
	}
	for _, raw := range master.RDates {
		if parsed, err := time.Parse(time.RFC3339, raw); err == nil {
			set.RDate(parsed.In(loc))
		}
	}
	for _, raw := range master.ExDates {
		if parsed, err := time.Parse(time.RFC3339, raw); err == nil {
			set.ExDate(parsed.In(loc))
		}
	}
	candidates := []time.Time{}
	if validRule {
		// Shift the window back by the series duration so a long event that starts
		// before `from` but still overlaps it is included.
		candidates = append(candidates, set.Between(from.In(loc).Add(-seriesDuration(master)), to.In(loc), true)...)
	}
	if len(master.RDates) > 0 {
		candidates = append(candidates, startLocal)
		for _, raw := range master.RDates {
			if parsed, err := time.Parse(time.RFC3339, raw); err == nil {
				candidates = append(candidates, parsed.In(loc))
			}
		}
	}
	if len(candidates) == 0 {
		candidates = append(candidates, startLocal)
	}
	excluded := make(map[string]bool)
	for _, raw := range master.ExDates {
		if parsed, err := time.Parse(time.RFC3339, raw); err == nil {
			excluded[parsed.UTC().Format(time.RFC3339)] = true
		}
	}
	seen := make(map[string]bool)
	consumed := make(map[string]bool)
	var result []Occurrence
	for _, candidate := range candidates {
		key := candidate.UTC().Format(time.RFC3339)
		if seen[key] {
			continue
		}
		seen[key] = true
		if excluded[key] {
			continue
		}
		if exception, ok := exceptions[key]; ok {
			consumed[key] = true
			// A RECURRENCE-ID exception replaces the generated instance: it may
			// move the time or cancel just that occurrence.
			if strings.EqualFold(exception.Status, "cancelled") {
				continue
			}
			if occurrence, ok := toOccurrence(exception, exception.StartAt, exception.EndAt); ok &&
				overlap(occurrenceStart(&exception, exception.StartAt), occurrenceEnd(&exception, exception.EndAt, exception.StartAt), from, to) {
				result = append(result, occurrence)
			}
			continue
		}
		start := candidate
		end := addSeriesDuration(master, start)
		if !overlap(start.UTC(), end.UTC(), from, to) {
			continue
		}
		if occurrence, ok := toOccurrence(*master, start, end); ok {
			// One record can yield many occurrences; append the instant so IDs stay
			// unique within the expanded result.
			occurrence.ID = occurrence.ID + "@" + start.UTC().Format("20060102T150405Z")
			result = append(result, occurrence)
		}
		if len(result) >= 1000 {
			break
		}
	}
	for key, exception := range exceptions {
		if consumed[key] || strings.EqualFold(exception.Status, "cancelled") {
			continue
		}
		// Detached exceptions (RECURRENCE-ID outside the generated set) are still
		// real occurrences and are emitted here.
		if occurrence, ok := toOccurrence(exception, exception.StartAt, exception.EndAt); ok &&
			overlap(occurrenceStart(&exception, exception.StartAt), occurrenceEnd(&exception, exception.EndAt, exception.StartAt), from, to) {
			result = append(result, occurrence)
		}
	}
	return result
}

func toOccurrence(event StoredEvent, start, end time.Time) (Occurrence, bool) {
	loc := mustLocation(event.Timezone)
	localStart := start.In(loc)
	localEnd := end.In(loc)
	startDate := localStart.Format("2006-01-02")
	endDate := localEnd.Format("2006-01-02")
	// iCalendar DTEND is exclusive and the clients show inclusive end dates, so
	// a midnight end means the previous day.
	if !event.AllDay && localEnd.After(localStart) && localEnd.Hour() == 0 && localEnd.Minute() == 0 {
		endDate = localEnd.AddDate(0, 0, -1).Format("2006-01-02")
	}
	if event.AllDay && (endDate == startDate || endDate < startDate) {
		endDate = localStart.Format("2006-01-02")
	}
	startTime, endTime := "", ""
	if !event.AllDay {
		startTime = localStart.Format("15:04")
		endTime = localEnd.Format("15:04")
	}
	status := strings.ToLower(strings.TrimSpace(event.Status))
	if status == "" {
		status = "confirmed"
	}
	startUTC, endUTC, endDay := "", "", ""
	if event.AllDay {
		if end.After(start) {
			endDay = localEnd.Format("2006-01-02")
		} else {
			endDay = localStart.AddDate(0, 0, 1).Format("2006-01-02")
		}
	} else {
		startUTC = start.UTC().Format(time.RFC3339)
		endUTC = end.UTC().Format(time.RFC3339)
	}
	return Occurrence{
		StartUTC: startUTC, EndUTC: endUTC, EndDayExclusive: endDay,
		ID:             event.ID,
		SubscriptionID: event.SubscriptionID,
		CalendarID:     event.CalendarID,
		CalendarName:   event.CalendarName,
		CalendarColor:  event.CalendarColor,
		UID:            event.UID,
		RecurrenceID:   event.RecurrenceID,
		Title:          event.Summary,
		Description:    event.Description,
		Location:       event.Location,
		StartDate:      startDate,
		EndDate:        endDate,
		StartTime:      startTime,
		EndTime:        endTime,
		AllDay:         event.AllDay,
		Timezone:       event.Timezone,
		Status:         status,
		URL:            event.URL,
		SourceName:     event.SourceName,
		Recurring:      len(event.RRules) > 0 || len(event.RDates) > 0,
	}, true
}

func seriesDuration(event *StoredEvent) time.Duration {
	duration := event.EndAt.Sub(event.StartAt)
	if duration < 0 {
		return 0
	}
	return duration
}

func addSeriesDuration(event *StoredEvent, start time.Time) time.Time {
	if event.AllDay {
		// All-day events are stored as instants; use local calendar days rather
		// than a duration so DST transitions do not shift the end date.
		loc := mustLocation(event.Timezone)
		localStart := start.In(loc)
		originalStart := event.StartAt.In(loc)
		originalEnd := event.EndAt.In(loc)
		days := int(originalEnd.Sub(originalStart).Hours()/24 + 0.5)
		if days < 1 {
			days = 1
		}
		return localStart.AddDate(0, 0, days).UTC()
	}
	return start.Add(seriesDuration(event))
}

func occurrenceStart(event *StoredEvent, start time.Time) time.Time {
	return start.UTC()
}

func occurrenceEnd(event *StoredEvent, end time.Time, start time.Time) time.Time {
	if event.AllDay {
		return end.UTC()
	}
	return end.UTC()
}

func overlap(start, end, from, to time.Time) bool {
	if end.Before(start) {
		end = start
	}
	return !start.After(to) && !end.Before(from)
}

// DebugSeries renders a stored event's recurrence fields for diagnostics. The
// format is not part of any wire contract.
func DebugSeries(event StoredEvent) string {
	return fmt.Sprintf("%s rules=%v rdates=%v exdates=%v", event.UID, event.RRules, event.RDates, event.ExDates)
}
