package main

import (
	"context"
	"log"
	"os"
	"os/signal"
	"syscall"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/cli"
)

var version = "0.3.1-dev"

func main() {
	app := cli.New(version)
	root := cli.NewRootCommand(app)
	root.SetOut(app.Out)
	root.SetErr(app.Err)
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if err := root.ExecuteContext(ctx); err != nil {
		exitCode := app.PrintError(err)
		if exitCode == 0 {
			exitCode = 1
		}
		os.Exit(exitCode)
	}
	if app.Options.Verbose {
		log.Printf("qinghui %s completed", version)
	}
}
