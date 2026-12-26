package external

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	ics "github.com/arran4/golang-ical"
)

const maxCalendarBytes = 32 << 20

// ParseCalendar parses iCalendar data into one read-only source and its events.
// Events without a UID or DTSTART are skipped rather than failing the whole
// feed. The name falls back when the feed does not declare one; the color is
// subscription metadata and always comes from fallbackColor.
func ParseCalendar(data []byte, fallbackName, fallbackColor, defaultTimezone, etag string) (CalendarSource, []EventRecord, error) {
	calendar, err := ics.ParseCalendar(bytes.NewReader(data))
	if err != nil {
		return CalendarSource{}, nil, fmt.Errorf("parse iCalendar: %w", err)
	}
	loc, err := time.LoadLocation(defaultTimezone)
	// An unknown instance timezone must not fail parsing; fall back to UTC so the
	// feed still loads with absolute times.
	if err != nil {
		loc = time.UTC
		defaultTimezone = "UTC"
	}
	name := strings.TrimSpace(fallbackName)
	for _, prop := range calendar.CalendarProperties {
		key := strings.ToUpper(prop.BaseProperty.IANAToken)
		if (key == "X-WR-CALNAME" || key == "NAME") && strings.TrimSpace(prop.Value) != "" {
			name = strings.TrimSpace(prop.Value)
			break
		}
	}
	color := fallbackColor
	if color == "" {
		color = "#5479D4"
	}
	source := CalendarSource{Name: name, Color: color, ReadOnly: true}
	events := make([]EventRecord, 0)
	for _, event := range calendar.Events() {
		record, ok := parseEvent(event, defaultTimezone, loc, etag, name)
		if ok {
			events = append(events, record)
		}
	}
	return source, events, nil
}

func parseEvent(event *ics.VEvent, timezone string, defaultLoc *time.Location, etag, sourceName string) (EventRecord, bool) {
	uid := strings.TrimSpace(event.Id())
	if uid == "" {
		return EventRecord{}, false
	}
	startProp := event.GetProperty(ics.ComponentPropertyDtStart)
	if startProp == nil {
		return EventRecord{}, false
	}
	timezone = propertyTimezone(startProp, timezone)
	loc, err := time.LoadLocation(timezone)
	if err != nil {
		loc = defaultLoc
		timezone = defaultLoc.String()
	}
	start, allDay, err := parseDateProperty(startProp.Value, startProp, loc)
	if err != nil {
		// Skip malformed events; one bad VEVENT should not drop the calendar.
		return EventRecord{}, false
	}
	end := start
	if endProp := event.GetProperty(ics.ComponentPropertyDtEnd); endProp != nil {
		if parsed, _, parseErr := parseDateProperty(endProp.Value, endProp, loc); parseErr == nil {
			end = parsed
		}
	} else if durationProp := event.GetProperty(ics.ComponentPropertyDuration); durationProp != nil {
		if duration, parseErr := parseICalDuration(durationProp.Value); parseErr == nil {
			end = start.Add(duration)
		}
	}
	if !end.After(start) {
		// Missing or zero-length DTEND: all-day events last one day, timed events
		// collapse to their start.
		if allDay {
			end = start.AddDate(0, 0, 1)
		} else {
			end = start
		}
	}
	recurrenceID := ""
	if recurrenceProp := event.GetProperty(ics.ComponentPropertyRecurrenceId); recurrenceProp != nil {
		if parsed, _, parseErr := parseDateProperty(recurrenceProp.Value, recurrenceProp, loc); parseErr == nil {
			recurrenceID = parsed.UTC().Format(time.RFC3339)
		}
	}
	return EventRecord{
		UID:          uid,
		RecurrenceID: recurrenceID,
		ETag:         etag,
		Summary:      propertyValue(event, ics.ComponentPropertySummary),
		Description:  propertyValue(event, ics.ComponentPropertyDescription),
		Location:     propertyValue(event, ics.ComponentPropertyLocation),
		StartAt:      start,
		EndAt:        end,
		AllDay:       allDay,
		Timezone:     timezone,
		RRules:       propertyValues(event, ics.ComponentPropertyRrule),
		RDates:       parseDateList(event, ics.ComponentPropertyRDate, loc),
		ExDates:      parseDateList(event, ics.ComponentPropertyExdate, loc),
		Status:       strings.ToLower(strings.TrimSpace(propertyValue(event, ics.ComponentPropertyStatus))),
		URL:          strings.TrimSpace(propertyValue(event, ics.ComponentPropertyUrl)),
		SourceName:   sourceName,
	}, true
}

func propertyValue(event *ics.VEvent, key ics.ComponentProperty) string {
	if prop := event.GetProperty(key); prop != nil {
		return strings.TrimSpace(prop.Value)
	}
	return ""
}

func propertyValues(event *ics.VEvent, key ics.ComponentProperty) []string {
	props := event.GetProperties(key)
	values := make([]string, 0, len(props))
	for _, prop := range props {
		value := strings.TrimSpace(prop.Value)
		if value != "" {
			values = append(values, value)
		}
	}
	return values
}

func parseDateList(event *ics.VEvent, key ics.ComponentProperty, loc *time.Location) []string {
	var result []string
	for _, prop := range event.GetProperties(key) {
		for _, raw := range strings.Split(prop.Value, ",") {
			parsed, _, err := parseDateProperty(strings.TrimSpace(raw), prop, loc)
			if err == nil {
				result = append(result, parsed.UTC().Format(time.RFC3339))
			}
		}
	}
	return result
}

func propertyTimezone(prop *ics.IANAProperty, fallback string) string {
	// TZID wins, then the trailing Z (UTC) marker; otherwise keep the calendar
	// default so naive local times are interpreted as configured.
	if prop == nil {
		return fallback
	}
	if values := prop.ICalParameters["TZID"]; len(values) > 0 && strings.TrimSpace(values[0]) != "" {
		return strings.TrimSpace(values[0])
	}
	if strings.HasSuffix(strings.ToUpper(prop.Value), "Z") {
		return "UTC"
	}
	return fallback
}

func parseDateProperty(value string, prop *ics.IANAProperty, loc *time.Location) (time.Time, bool, error) {
	raw := strings.TrimSpace(value)
	if raw == "" {
		return time.Time{}, false, fmt.Errorf("empty date")
	}
	if _, hasDate := prop.ICalParameters["VALUE"]; hasDate {
		for _, marker := range prop.ICalParameters["VALUE"] {
			if strings.EqualFold(marker, "DATE") {
				parsed, err := time.ParseInLocation("20060102", raw, loc)
				return parsed, true, err
			}
		}
	}
	if len(raw) == 8 && !strings.Contains(raw, "T") {
		parsed, err := time.ParseInLocation("20060102", raw, loc)
		return parsed, true, err
	}
	if strings.HasSuffix(strings.ToUpper(raw), "Z") {
		parsed, err := time.Parse("20060102T150405Z", strings.ToUpper(raw))
		return parsed, false, err
	}
	parsed, err := time.ParseInLocation("20060102T150405", raw, loc)
	return parsed, false, err
}

func parseICalDuration(raw string) (time.Duration, error) {
	if raw == "" {
		return 0, fmt.Errorf("empty duration")
	}
	sign := time.Duration(1)
	if strings.HasPrefix(raw, "-") {
		sign = -1
		raw = raw[1:]
	}
	var number int
	var total time.Duration
	inTime := false
	for _, char := range raw {
		switch {
		case char == 'P':
			continue
		case char == 'T':
			inTime = true
		case char >= '0' && char <= '9':
			number = number*10 + int(char-'0')
		case char == 'W':
			total += time.Duration(number) * 7 * 24 * time.Hour
			number = 0
		case char == 'D':
			total += time.Duration(number) * 24 * time.Hour
			number = 0
		case char == 'H' && inTime:
			total += time.Duration(number) * time.Hour
			number = 0
		case char == 'M' && inTime:
			total += time.Duration(number) * time.Minute
			number = 0
		case char == 'S' && inTime:
			total += time.Duration(number) * time.Second
			number = 0
		}
	}
	if total == 0 {
		return 0, fmt.Errorf("unsupported duration %q", raw)
	}
	return sign * total, nil
}

// FetchICS downloads one feed with Basic auth. The size limit bounds memory and
// protects the server from a hostile or misconfigured subscription.
func FetchICS(ctx context.Context, rawURL, username, password, fallbackColor, timezone string) (CalendarSource, []EventRecord, error) {
	endpoint := strings.TrimSpace(rawURL)
	if strings.HasPrefix(strings.ToLower(endpoint), "webcal://") {
		endpoint = "https://" + endpoint[len("webcal://"):]
	}
	parsed, err := url.Parse(endpoint)
	if err != nil || (parsed.Scheme != "http" && parsed.Scheme != "https") {
		return CalendarSource{}, nil, fmt.Errorf("subscription URL must use http, https or webcal")
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return CalendarSource{}, nil, err
	}
	req.Header.Set("Accept", "text/calendar, application/calendar+xml, text/plain")
	req.Header.Set("User-Agent", "QinghuiTasks/0.10")
	if username != "" {
		req.SetBasicAuth(username, password)
	}
	client := &http.Client{Timeout: 30 * time.Second}
	response, err := client.Do(req)
	if err != nil {
		return CalendarSource{}, nil, err
	}
	defer response.Body.Close()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		body, _ := io.ReadAll(io.LimitReader(response.Body, 4096))
		return CalendarSource{}, nil, fmt.Errorf("calendar server returned HTTP %d: %s", response.StatusCode, strings.TrimSpace(string(body)))
	}
	body, err := io.ReadAll(io.LimitReader(response.Body, maxCalendarBytes+1))
	if err != nil {
		return CalendarSource{}, nil, err
	}
	// Read one extra byte so an oversized feed is detected instead of truncated.
	if len(body) > maxCalendarBytes {
		return CalendarSource{}, nil, fmt.Errorf("calendar file exceeds %d bytes", maxCalendarBytes)
	}
	source, events, err := ParseCalendar(
		body,
		parsed.Host,
		fallbackColor,
		timezone,
		response.Header.Get("ETag"),
	)
	if err != nil {
		return CalendarSource{}, nil, err
	}
	source.RemoteID = endpoint
	source.ReadOnly = true
	for i := range events {
		events[i].SourceName = source.Name
	}
	return source, events, nil
}
