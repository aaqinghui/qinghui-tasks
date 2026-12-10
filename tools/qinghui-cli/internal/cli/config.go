// The config subcommands only read the resolved configuration; it is written by
// the auth commands. Tokens are masked in output and never printed, and the path
// comes from --config, QINGHUI_CONFIG or the default per-user location.

package cli

import (
	"fmt"
	"strings"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/config"
	"github.com/spf13/cobra"
)

func newConfigCommand(app *App) *cobra.Command {
	command := &cobra.Command{
		Use:   "config",
		Short: "查看 CLI 配置",
	}
	command.AddCommand(
		&cobra.Command{
			Use:   "path",
			Short: "显示配置文件路径",
			Args:  cobra.NoArgs,
			RunE: func(_ *cobra.Command, _ []string) error {
				if app.JSONOutput() {
					app.PrintJSON(map[string]any{"path": app.ConfigFilePath()})
				} else {
					fmt.Fprintln(app.Out, app.ConfigFilePath())
				}
				return nil
			},
		},
		&cobra.Command{
			Use:   "show",
			Short: "显示配置（隐藏 token）",
			Args:  cobra.NoArgs,
			RunE: func(_ *cobra.Command, _ []string) error {
				// BaseURL(false) resolves the precedence chain without requiring a
				// configured server, and reports the server that requests would use.
				base, _ := app.BaseURL(false)
				result := map[string]any{
					"path":               app.ConfigFilePath(),
					"server":             base,
					"token":              config.MaskToken(app.Token()),
					"tokenSet":           app.Token() != "",
					"timezone":           app.Timezone(),
					"deviceId":           app.DeviceID(),
					"output":             outputName(app),
					"pendingDeviceLogin": app.PendingLogin() != nil,
				}
				if app.PendingLogin() != nil {
					result["pendingExpiresAt"] = app.PendingLogin().ExpiresAt
				}
				if app.JSONOutput() {
					app.PrintJSON(result)
				} else {
					fmt.Fprintf(app.Out, "配置文件：%s\n服务器：%s\nToken：%s\n时区：%s\n设备 ID：%s\n输出：%s\n",
						result["path"], result["server"], result["token"], result["timezone"],
						result["deviceId"], result["output"])
					if result["pendingDeviceLogin"].(bool) {
						fmt.Fprintf(app.Out, "待完成设备登录：是（%s 过期）\n", result["pendingExpiresAt"])
					}
				}
				return nil
			},
		},
	)
	return command
}

func outputName(app *App) string {
	if app.JSONOutput() {
		return "json"
	}
	if value := strings.TrimSpace(app.Options.Output); value != "" {
		return value
	}
	return "text"
}
