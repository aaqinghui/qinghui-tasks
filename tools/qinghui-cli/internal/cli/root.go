// Package cli implements the qinghui command tree used by people and agents.
// Commands print human-readable text by default and a --json envelope for
// agents; errors map to stable codes and exit codes (see errors.go).
// Configuration resolves from flags, environment, env-file and saved config in
// that order.
package cli

import (
	"fmt"

	"github.com/spf13/cobra"
)

// NewRootCommand wires every subcommand and the persistent flags. Usage and
// errors are silenced so main can print one mapped error and choose an exit code.
func NewRootCommand(app *App) *cobra.Command {
	root := &cobra.Command{
		Use:           "qinghui",
		Short:         "清辉清单命令行",
		Long:          "清辉清单命令行，面向人和 Agent 的任务与日程客户端。",
		Version:       app.Version,
		SilenceUsage:  true,
		SilenceErrors: true,
		Example: `  qinghui auth login begin
  qinghui auth login finish
  qinghui task add "明天下午三点交周报 #工作 !高"
  qinghui task list --from 2026-11-29 --to 2026-12-06
  qinghui calendar events --from 2026-11-29 --to 2026-12-06`,
		PersistentPreRunE: func(cmd *cobra.Command, _ []string) error {
			// Help, version and shell completion must work even when the config
			// file is unreadable or missing.
			switch cmd.Name() {
			case "version", "completion", "help":
				return nil
			default:
				return app.Load()
			}
		},
	}
	root.SetVersionTemplate("qinghui {{.Version}}\n")
	root.PersistentFlags().StringVar(&app.Options.Server, "server", "", "服务器根地址，例如 https://tasks.example.com")
	root.PersistentFlags().StringVar(&app.Options.BaseURL, "base-url", "", "服务器根地址（--server 的兼容别名）")
	root.PersistentFlags().StringVar(&app.Options.Token, "token", "", "会话 token；推荐使用 login 或环境变量")
	root.PersistentFlags().StringVar(&app.Options.DeviceID, "device-id", "", "设备 ID，默认 qinghui-cli")
	root.PersistentFlags().StringVar(&app.Options.Timezone, "timezone", "", "IANA 时区，默认 Asia/Shanghai")
	root.PersistentFlags().StringVar(&app.Options.Config, "config", "", "配置文件路径")
	root.PersistentFlags().StringVar(&app.Options.EnvFile, "env-file", "", "读取环境变量文件")
	root.PersistentFlags().BoolVar(&app.Options.JSON, "json", false, "输出 JSON")
	root.PersistentFlags().StringVar(&app.Options.Output, "output", "", "输出格式：text 或 json")
	root.PersistentFlags().StringVar(&app.Options.Timeout, "timeout", "", "HTTP 超时，例如 20s")
	root.PersistentFlags().BoolVar(&app.Options.Verbose, "verbose", false, "输出诊断信息")

	root.AddCommand(
		newAuthCommand(app),
		newTaskCommand(app),
		newCalendarCommand(app),
		newMetadataCommand(app),
		newProjectCommand(app),
		newCategoryCommand(app),
		newTagCommand(app),
		newFilterCommand(app),
		newConfigCommand(app),
		newDoctorCommand(app),
		newVersionCommand(app),
	)
	return root
}

func newVersionCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "version",
		Short: "显示 CLI 版本",
		Args:  cobra.NoArgs,
		RunE: func(_ *cobra.Command, _ []string) error {
			if app.JSONOutput() {
				app.PrintJSON(map[string]any{
					"version": app.Version,
					"client":  "qinghui-cli",
				})
				return nil
			}
			fmt.Fprintf(app.Out, "qinghui %s\n", app.Version)
			return nil
		},
	}
}
