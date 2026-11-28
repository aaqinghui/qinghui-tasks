package config

import (
	"os"
	"path/filepath"
	"testing"
)

func TestNormalizeBaseURLAndOrigin(t *testing.T) {
	got, err := NormalizeBaseURL("tasks.example.com/")
	if err != nil || got != "https://tasks.example.com" {
		t.Fatalf("normalize = %q, %v", got, err)
	}
	if _, err := NormalizeBaseURL("ftp://example.com"); err == nil {
		t.Fatal("expected unsupported scheme error")
	}
	if !SameOrigin("https://tasks.example.com/a", "https://tasks.example.com/b") {
		t.Fatal("expected same origin")
	}
	if SameOrigin("https://tasks.example.com", "https://other.example.com") {
		t.Fatal("expected different origins")
	}
}

func TestParseEnvFileAndSavePermissions(t *testing.T) {
	dir := t.TempDir()
	envPath := filepath.Join(dir, ".env")
	if err := os.WriteFile(envPath, []byte("export QINGHUI_API_URL='https://tasks.example.com'\n# comment\nQINGHUI_TOKEN=secret\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	values, err := ParseEnvFile(envPath)
	if err != nil {
		t.Fatal(err)
	}
	if values["QINGHUI_API_URL"] != "https://tasks.example.com" || values["QINGHUI_TOKEN"] != "secret" {
		t.Fatalf("env values = %#v", values)
	}

	configPath := filepath.Join(dir, "nested", "config.json")
	if err := Save(configPath, File{BaseURL: "https://tasks.example.com", Token: "token"}); err != nil {
		t.Fatal(err)
	}
	info, err := os.Stat(configPath)
	if err != nil {
		t.Fatal(err)
	}
	if info.Mode().Perm() != 0o600 {
		t.Fatalf("config mode = %o", info.Mode().Perm())
	}
	loaded, err := Load(configPath)
	if err != nil || loaded.BaseURL != "https://tasks.example.com" || loaded.Token != "token" {
		t.Fatalf("loaded = %#v, %v", loaded, err)
	}
}
