package external

import (
	"context"
	"encoding/xml"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/emersion/go-webdav"
	"github.com/emersion/go-webdav/caldav"
)

// FetchCalDAV enumerates the calendars under a CalDAV principal and downloads
// their VEVENT objects. Every calendar is exposed read-only; one unparsable
// object is skipped instead of failing the calendar.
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
		paths, queryErr := listCalendarObjectPaths(ctx, httpClient, endpoint, username, password, calendar.Path)
		if queryErr != nil {
			return nil, fmt.Errorf("query calendar %s: %w", calendar.Name, queryErr)
		}
		objectData, fetchErr := fetchCalendarObjects(ctx, httpClient, endpoint, username, password, calendar.Path, paths)
		if fetchErr != nil {
			return nil, fmt.Errorf("fetch calendar %s: %w", calendar.Name, fetchErr)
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
		for _, data := range objectData {
			_, parsedEvents, err := ParseCalendar(data, name, fallbackColor, timezone, "")
			if err != nil {
				// A single malformed object must not invalidate the calendar.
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

type caldavMultiStatus struct {
	Responses []struct {
		Href     string `xml:"href"`
		Propstat []struct {
			Prop struct {
				CalendarData string `xml:"calendar-data"`
			} `xml:"prop"`
		} `xml:"propstat"`
	} `xml:"response"`
}

func listCalendarObjectPaths(
	ctx context.Context,
	httpClient *http.Client,
	endpoint, username, password, calendarPath string,
) ([]string, error) {
	body := `<?xml version="1.0" encoding="utf-8"?>
<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
  <D:prop><D:getcontenttype/></D:prop>
  <C:filter>
    <C:comp-filter name="VCALENDAR">
      <C:comp-filter name="VEVENT"/>
    </C:comp-filter>
  </C:filter>
</C:calendar-query>`
	data, err := caldavReport(ctx, httpClient, endpoint, username, password, calendarPath, body)
	if err != nil {
		return nil, err
	}
	var status caldavMultiStatus
	if err := xml.Unmarshal(data, &status); err != nil {
		return nil, err
	}
	seen := map[string]bool{}
	var paths []string
	for _, response := range status.Responses {
		href := strings.TrimSpace(response.Href)
		if href == "" || seen[href] {
			continue
		}
		seen[href] = true
		paths = append(paths, href)
	}
	return paths, nil
}

func fetchCalendarObjects(
	ctx context.Context,
	httpClient *http.Client,
	endpoint, username, password, calendarPath string,
	hrefs []string,
) ([][]byte, error) {
	const batchSize = 50
	var result [][]byte
	// Multiget is batched to keep one REPORT body small; the batch size is a
	// request-size bound, not pagination.
	for start := 0; start < len(hrefs); start += batchSize {
		end := start + batchSize
		if end > len(hrefs) {
			end = len(hrefs)
		}
		var escaped strings.Builder
		for _, href := range hrefs[start:end] {
			escaped.WriteString("<D:href>")
			_ = xml.EscapeText(&escaped, []byte(href))
			escaped.WriteString("</D:href>")
		}
		body := `<?xml version="1.0" encoding="utf-8"?>
<C:calendar-multiget xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
  <D:prop><C:calendar-data/></D:prop>` + escaped.String() + `</C:calendar-multiget>`
		data, err := caldavReport(ctx, httpClient, endpoint, username, password, calendarPath, body)
		if err != nil {
			return nil, err
		}
		var status caldavMultiStatus
		if err := xml.Unmarshal(data, &status); err != nil {
			return nil, err
		}
		for _, response := range status.Responses {
			for _, propstat := range response.Propstat {
				if strings.TrimSpace(propstat.Prop.CalendarData) != "" {
					result = append(result, []byte(propstat.Prop.CalendarData))
					break
				}
			}
		}
	}
	return result, nil
}

func caldavReport(
	ctx context.Context,
	httpClient *http.Client,
	endpoint, username, password, calendarPath, body string,
) ([]byte, error) {
	base, err := url.Parse(endpoint)
	if err != nil {
		return nil, err
	}
	target, err := url.Parse(calendarPath)
	if err != nil {
		return nil, err
	}
	request, err := http.NewRequestWithContext(
		ctx,
		"REPORT",
		base.ResolveReference(target).String(),
		strings.NewReader(body),
	)
	if err != nil {
		return nil, err
	}
	request.SetBasicAuth(username, password)
	request.Header.Set("Depth", "1")
	request.Header.Set("Content-Type", "application/xml; charset=utf-8")
	request.Header.Set("Accept", "application/xml, text/xml")
	response, err := httpClient.Do(request)
	if err != nil {
		return nil, err
	}
	defer response.Body.Close()
	// Cap each REPORT response; CalDAV servers can return a whole calendar in one
	// response when the query is broad.
	data, err := io.ReadAll(io.LimitReader(response.Body, 16<<20))
	if err != nil {
		return nil, err
	}
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return nil, fmt.Errorf("CalDAV REPORT returned HTTP %d", response.StatusCode)
	}
	return data, nil
}

func mustLocation(name string) *time.Location {
	// Cached events keep their timezone name; an unknown zone (renamed in a tz
	// database update) degrades to UTC instead of failing expansion.
	loc, err := time.LoadLocation(name)
	if err != nil {
		return time.UTC
	}
	return loc
}
