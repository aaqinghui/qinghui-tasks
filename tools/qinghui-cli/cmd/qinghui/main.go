// Command qinghui is the CLI entrypoint for people and agents. It maps command
// errors to stable exit codes and prints them on stderr; successful commands
// write their result (text or --json) on stdout.
package main

import (
	"context"
	"log"
	"os"
	"os/signal"
	"syscall"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/cli"
)

var version = "0.3.3-dev"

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
			// A failed command must never exit 0 even if mapping produced no code.
			exitCode = 1
		}
		os.Exit(exitCode)
	}
	if app.Options.Verbose {
		log.Printf("qinghui %s completed", version)
	}
}
