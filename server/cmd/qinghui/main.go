// Command qinghui starts the Qinghui Tasks HTTP server: load .env and config,
// open and migrate the database, seed the default workspace, then serve the API
// with background external-calendar sync and audit cleanup until SIGTERM.
package main

import (
	"context"
	"errors"
	"log"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"
	_ "time/tzdata"

	"github.com/qinghui/tasks-server/internal/config"
	"github.com/qinghui/tasks-server/internal/external"
	"github.com/qinghui/tasks-server/internal/httpapi"
	"github.com/qinghui/tasks-server/internal/secure"
	"github.com/qinghui/tasks-server/internal/store"
)

func main() {
	loadDotEnv(".env")
	cfg, err := config.Load()
	if err != nil {
		log.Fatal(err)
	}
	db, err := store.Open(cfg.DatabaseURL)
	if err != nil {
		log.Fatal(err)
	}
	if err := store.Migrate(db); err != nil {
		log.Fatal(err)
	}
	manager := &external.Manager{
		DB: db, Box: secure.New(cfg.SecretMaterial), Timezone: cfg.TimezoneName,
	}
	if err := httpapi.EnsureWorkspace(db, cfg, manager); err != nil {
		log.Fatal(err)
	}
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()
	go httpapi.RunBackgroundSync(ctx, cfg, manager)
	go httpapi.StartAuditCleanup(ctx, db, cfg)

	server := &http.Server{
		Addr:              ":8080",
		Handler:           httpapi.New(db, cfg, manager),
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      60 * time.Second,
		IdleTimeout:       90 * time.Second,
	}
	go func() {
		<-ctx.Done()
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		_ = server.Shutdown(shutdownCtx)
	}()
	log.Printf("Qinghui Tasks Go server listening on :8080")
	if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Fatal(err)
	}
}

func loadDotEnv(path string) {
	// Missing .env is not an error: production deploys configure the process
	// directly. Existing environment variables always win over the file.
	data, err := os.ReadFile(path)
	if err != nil {
		return
	}
	for _, line := range strings.Split(string(data), "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		key, value, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		key = strings.TrimSpace(key)
		value = strings.Trim(strings.TrimSpace(value), `"'`)
		if key != "" && os.Getenv(key) == "" {
			_ = os.Setenv(key, value)
		}
	}
}
