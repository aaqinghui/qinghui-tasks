package external

import (
	"bytes"
	"context"
	"fmt"
	"net/http"
	"strings"
	"time"

	ical "github.com/emersion/go-ical"
	"github.com/emersion/go-webdav"
	"github.com/emersion/go-webdav/caldav"
)

func FetchCalDAV(ctx context.Context, endpoint, username, password, fallbackColor, timezone string) ([]FetchedCalendar, error) {
	endpoint = strings.TrimSpace(endpoint)
	if !strings.HasPrefix(endpoint, "http://") && !strings.HasPrefix(endpoint, "https://") {
		return nil, fmt.Errorf("CalDAV address must use http or https")
	}
	httpClient := &http.Client{Timeout: 30 * time.Second}
	authClient := webdav.HTTPClientWithBasicAuth(httpClient, username, password)
	client, err := caldav.NewClient(authClient, endpoint)
	if err != nil {
		return nil, err
	}
	principal, err := client.FindCurrentUserPrincipal(ctx)
	if err != nil {
		return nil, fmt.Errorf("find CalDAV principal: %w", err)
	}
	home, err := client.FindCalendarHomeSet(ctx, principal)
	if err != nil {
		return nil, fmt.Errorf("find calendar home: %w", err)
	}
	calendars, err := client.FindCalendars(ctx, home)
	if err != nil {
		return nil, fmt.Errorf("list calendars: %w", err)
	}
	result := make([]FetchedCalendar, 0, len(calendars))
	for _, calendar := range calendars {
		objects, queryErr := client.QueryCalendar(ctx, calendar.Path, &caldav.CalendarQuery{
			CompRequest: caldav.CalendarCompRequest{
				Name:     "VCALENDAR",
				AllComps: true,
			},
			CompFilter: caldav.CompFilter{
				Name:  "VCALENDAR",
				Comps: []caldav.CompFilter{{Name: "VEVENT"}},
			},
		})
		if queryErr != nil {
			return nil, fmt.Errorf("query calendar %s: %w", calendar.Name, queryErr)
		}
		name := strings.TrimSpace(calendar.Name)
		if name == "" {
			name = calendar.Path
		}
		source := CalendarSource{
			RemoteID: calendar.Path, Name: name, Description: calendar.Description,
			Color: fallbackColor, ReadOnly: true,
		}
		var events []EventRecord
		for _, object := range objects {
			if object.Data == nil {
				continue
			}
			var encoded bytes.Buffer
			if err := ical.NewEncoder(&encoded).Encode(object.Data); err != nil {
				continue
			}
			_, parsedEvents, err := ParseCalendar(encoded.Bytes(), name, fallbackColor, timezone, object.ETag)
			if err != nil {
				continue
			}
			for i := range parsedEvents {
				parsedEvents[i].SourceName = name
			}
			events = append(events, parsedEvents...)
		}
		result = append(result, FetchedCalendar{Source: source, Events: events})
	}
	return result, nil
}

func mustLocation(name string) *time.Location {
	loc, err := time.LoadLocation(name)
	if err != nil {
		return time.UTC
	}
	return loc
}
