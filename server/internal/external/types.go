// Package external fetches read-only ICS/WebCal and CalDAV feeds, caches parsed
// events per calendar and expands recurrences into occurrences for a requested
// window. External events never enter the task domain: they have their own
// tables and are only exposed through read-only query APIs.
package external

import (
	"context"
	"time"
)

// CalendarSource describes one calendar inside a subscription.
type CalendarSource struct {
	RemoteID    string
	Name        string
	Description string
	Color       string
	ReadOnly    bool
}

// EventRecord is one VEVENT before recurrence expansion. Times are absolute
// instants; Timezone and AllDay preserve how the source expressed them.
type EventRecord struct {
	UID          string
	RecurrenceID string
	ETag         string
	Summary      string
	Description  string
	Location     string
	StartAt      time.Time
	EndAt        time.Time
	AllDay       bool
	Timezone     string
	RRules       []string
	RDates       []string
	ExDates      []string
	Status       string
	URL          string
	SourceName   string
}

// FetchedCalendar is one calendar and its events as returned by a provider; the
// sync replaces the cached calendar contents with this snapshot.
type FetchedCalendar struct {
	Source CalendarSource
	Events []EventRecord
}

// Provider is the fetch contract shared by ICS and CalDAV sources.
type Provider interface {
	Fetch(ctx context.Context) ([]FetchedCalendar, error)
}

// Occurrence is one expanded instance of a possibly recurring event. IDs are
// stable across syncs: generated instances append their start instant to the
// record ID, while exception overrides keep the stored record ID.
type Occurrence struct {
	StartUTC        string `json:"startUtc,omitempty"`
	EndUTC          string `json:"endUtc,omitempty"`
	EndDayExclusive string `json:"endDayExclusive,omitempty"`
	ID              string `json:"id"`
	SubscriptionID  string `json:"subscriptionId"`
	CalendarID      string `json:"calendarId"`
	CalendarName    string `json:"calendarName"`
	CalendarColor   string `json:"calendarColor"`
	UID             string `json:"uid"`
	RecurrenceID    string `json:"recurrenceId,omitempty"`
	Title           string `json:"title"`
	Description     string `json:"description"`
	Location        string `json:"location"`
	StartDate       string `json:"startDate"`
	EndDate         string `json:"endDate"`
	StartTime       string `json:"startTime,omitempty"`
	EndTime         string `json:"endTime,omitempty"`
	AllDay          bool   `json:"allDay"`
	Timezone        string `json:"timezone"`
	Status          string `json:"status"`
	URL             string `json:"url,omitempty"`
	SourceName      string `json:"sourceName"`
	Recurring       bool   `json:"recurring"`
}
