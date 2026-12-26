package cli

import (
	"fmt"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
	"github.com/spf13/cobra"
)

type doctorCheck struct {
	Name    string `json:"name"`
	OK      bool   `json:"ok"`
	Message string `json:"message"`
}

func newDoctorCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "doctor",
		Short: "检查配置、服务器连接和登录状态",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			checks := []doctorCheck{}
			base, baseErr := app.BaseURL(false)
			if baseErr != nil || base == "" {
				checks = append(checks, doctorCheck{Name: "server", OK: false, Message: "未配置服务器地址"})
			} else {
				checks = append(checks, doctorCheck{Name: "server", OK: true, Message: base})
			}
			token := app.Token()
			checks = append(checks, doctorCheck{Name: "token", OK: token != "", Message: booleanMessage(token != "", "会话 token 已配置", "未登录")})
			if base != "" {
				client, err := app.PublicClient("doctor.health")
				if err != nil {
					checks = append(checks, doctorCheck{Name: "health", OK: false, Message: err.Error()})
				} else if err := client.Get(cmd.Context(), "/health", nil, nil); err != nil {
					checks = append(checks, doctorCheck{Name: "health", OK: false, Message: err.Error()})
				} else {
					checks = append(checks, doctorCheck{Name: "health", OK: true, Message: "服务器可达"})
				}
			}
			var me api.Me
			if token != "" {
				client, err := app.Client("doctor.me")
				if err != nil {
					checks = append(checks, doctorCheck{Name: "session", OK: false, Message: err.Error()})
				} else if err := client.Get(cmd.Context(), "/v1/me", nil, &me); err != nil {
					checks = append(checks, doctorCheck{Name: "session", OK: false, Message: err.Error()})
				} else {
					checks = append(checks, doctorCheck{Name: "session", OK: true, Message: "会话有效，工作区：" + me.WorkspaceName})
				}
			}
			result := map[string]any{
				"version": app.Version, "config": app.ConfigFilePath(),
				"server": base, "timezone": app.Timezone(), "deviceId": app.DeviceID(),
				"checks": checks,
			}
			if app.JSONOutput() {
				app.PrintJSON(result)
				return nil
			}
			fmt.Fprintf(app.Out, "qinghui %s\n配置：%s\n服务器：%s\n时区：%s\n设备：%s\n\n",
				app.Version, app.ConfigFilePath(), base, app.Timezone(), app.DeviceID())
			for _, check := range checks {
				mark := "✓"
				if !check.OK {
					mark = "✗"
				}
				fmt.Fprintf(app.Out, "%s %-8s %s\n", mark, check.Name, check.Message)
			}
			if me.Session.ExpiresAt != "" {
				fmt.Fprintf(app.Out, "\n会话到期：%s\n", me.Session.ExpiresAt)
			}
			return nil
		},
	}
}

func booleanMessage(ok bool, yes, no string) string {
	if ok {
		return yes
	}
	return no
}
