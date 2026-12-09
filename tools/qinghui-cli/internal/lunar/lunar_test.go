package lunar

import (
	"testing"
	"time"
)

func parseDate(t *testing.T, value string) time.Time {
	t.Helper()
	parsed, err := time.Parse("2006-01-02", value)
	if err != nil {
		t.Fatalf("parse %s: %v", value, err)
	}
	return parsed
}

func TestConversionSamples(t *testing.T) {
	for _, sample := range conversionSamples {
		solar := parseDate(t, sample.Solar)
		got, ok := SolarToLunar(solar)
		if !ok {
			t.Fatalf("SolarToLunar(%s) failed", sample.Solar)
		}
		if got.Year != sample.LunarYear || got.Month != sample.LunarMonth ||
			got.Day != sample.LunarDay || got.IsLeapMonth != sample.IsLeap {
			t.Fatalf("SolarToLunar(%s) = %+v, want %+v", sample.Solar, got, sample)
		}
		back, ok := LunarToSolar(sample.LunarYear, sample.LunarMonth, sample.LunarDay, sample.IsLeap)
		if !ok {
			t.Fatalf("LunarToSolar(%+v) failed", sample)
		}
		if !back.Equal(solar) {
			t.Fatalf("LunarToSolar(%+v) = %s, want %s", sample, back.Format("2006-01-02"), sample.Solar)
		}
	}
}

func TestRecurrenceSamples(t *testing.T) {
	for _, sample := range recurrenceSamples {
		base := parseDate(t, sample.Base)
		anchor, ok := SolarToLunar(base)
		if !ok {
			t.Fatalf("SolarToLunar(%s) failed", sample.Base)
		}
		if anchor.Month != sample.LunarMonth || anchor.Day != sample.LunarDay || anchor.IsLeapMonth {
			t.Fatalf("anchor %s = %+v, want %d/%d", sample.Base, anchor, sample.LunarMonth, sample.LunarDay)
		}
		cursor := base
		got := make([]string, 0, len(sample.Next))
		for range sample.Next {
			next, exists := NextLunarDate(sample.LunarMonth, sample.LunarDay, false, cursor.AddDate(0, 0, 1))
			if !exists {
				t.Fatalf("NextLunarDate(%d/%d) after %s failed", sample.LunarMonth, sample.LunarDay, cursor.Format("2006-01-02"))
			}
			got = append(got, next.Format("2006-01-02"))
			cursor = next
		}
		if len(got) != len(sample.Next) {
			t.Fatalf("occurrences = %v, want %v", got, sample.Next)
		}
		for index := range sample.Next {
			if got[index] != sample.Next[index] {
				t.Fatalf("occurrences = %v, want %v", got, sample.Next)
			}
		}
	}
}

func TestNextLunarDateLeapAnchor(t *testing.T) {
	leap2023, ok := NextLunarDate(2, 1, true, parseDate(t, "2023-01-01"))
	if !ok || leap2023.Format("2006-01-02") != "2023-03-22" {
		t.Fatalf("leap 2023 = %s, ok=%v", leap2023.Format("2006-01-02"), ok)
	}
	regular2023, ok := NextLunarDate(2, 1, false, parseDate(t, "2023-01-01"))
	if !ok || regular2023.Format("2006-01-02") != "2023-02-20" {
		t.Fatalf("regular 2023 = %s, ok=%v", regular2023.Format("2006-01-02"), ok)
	}
	fallback2024, ok := NextLunarDate(2, 1, true, parseDate(t, "2024-01-01"))
	if !ok || fallback2024.Format("2006-01-02") != "2024-03-10" {
		t.Fatalf("fallback 2024 = %s, ok=%v", fallback2024.Format("2006-01-02"), ok)
	}
}

func TestInvalidLunarInputs(t *testing.T) {
	if _, ok := LunarToSolar(2026, 13, 1, false); ok {
		t.Fatal("month 13 should be invalid")
	}
	if _, ok := LunarToSolar(2026, 11, 31, false); ok {
		t.Fatal("day 31 should be invalid")
	}
	if _, ok := LunarToSolar(2026, 11, 5, true); ok {
		t.Fatal("2026 has no leap 11th month")
	}
	if _, ok := SolarToLunar(parseDate(t, "1899-12-31")); ok {
		t.Fatal("date before 1900 should be out of range")
	}
}
