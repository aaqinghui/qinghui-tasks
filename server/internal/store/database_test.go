package store

import (
	"strings"
	"testing"
)

func TestMySQLDSNParsesURLAndForcesUTC(t *testing.T) {
	dsn, err := mysqlDSN("mysql://qinghui:secret@db:3306/qinghui?charset=utf8mb4")
	if err != nil {
		t.Fatal(err)
	}
	for _, expected := range []string{
		"qinghui:secret@tcp(db:3306)/qinghui",
		"parseTime=true",
		"loc=UTC",
		"charset=utf8mb4",
	} {
		if !strings.Contains(dsn, expected) {
			t.Fatalf("DSN %q does not contain %q", dsn, expected)
		}
	}
}

func TestMySQLDSNRejectsInvalidURL(t *testing.T) {
	if _, err := mysqlDSN("mysql://missing-host"); err == nil {
		t.Fatal("expected invalid URL to be rejected")
	}
}
