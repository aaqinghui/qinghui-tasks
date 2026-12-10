// Login, registration, device-code login and session commands. The config file
// is the CLI's only credential store: the raw token is saved after a successful
// login and cleared on logout or password change. Device login is two-step so
// agents never need a password on the command line or in argv.

package cli

import (
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/api"
	"github.com/aaqinghui/qinghui-tasks/tools/qinghui-cli/internal/config"
	"github.com/spf13/cobra"
)

func newAuthCommand(app *App) *cobra.Command {
	command := &cobra.Command{
		Use:   "auth",
		Short: "登录、注册和查看当前会话",
	}
	login := &cobra.Command{
		Use:   "login",
		Short: "使用邮箱密码登录",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			return runPasswordLogin(app, cmd)
		},
	}
	login.Flags().String("email", "", "邮箱")
	login.Flags().Bool("password-stdin", false, "从 stdin 读取密码")
	login.AddCommand(newDeviceBeginCommand(app), newDeviceFinishCommand(app))

	register := &cobra.Command{
		Use:   "register",
		Short: "注册账号并登录",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			return runRegister(app, cmd)
		},
	}
	register.Flags().String("email", "", "邮箱")
	register.Flags().Bool("password-stdin", false, "从 stdin 读取密码")
	register.Flags().String("display-name", "", "显示名称")

	command.AddCommand(
		login,
		register,
		newAuthStatusCommand(app),
		newAuthWhoamiCommand(app),
		newAuthLogoutCommand(app),
		newChangePasswordCommand(app),
	)
	return command
}

func runPasswordLogin(app *App, cmd *cobra.Command) error {
	base, err := app.BaseURL(true)
	if err != nil {
		return err
	}
	email := strings.TrimSpace(cmd.Flags().Lookup("email").Value.String())
	if email == "" {
		email, err = app.ReadLine("邮箱：")
		if err != nil {
			return err
		}
	}
	if email == "" {
		return NewUsageError("请提供 --email")
	}
	fromStdin, _ := cmd.Flags().GetBool("password-stdin")
	password, err := app.ReadSecret("密码：", fromStdin)
	if err != nil {
		return err
	}
	if password == "" {
		return NewUsageError("密码不能为空")
	}
	client, err := app.ClientForToken(base, "", "auth.login")
	if err != nil {
		return err
	}
	var response api.AuthResponse
	if err := client.Post(cmd.Context(), "/v1/auth/login", map[string]any{
		"email": email, "password": password, "deviceName": "qinghui-cli",
	}, "", &response); err != nil {
		return err
	}
	if response.Token == "" {
		return NewError("INVALID_RESPONSE", 1, errors.New("登录响应缺少 token"))
	}
	if err := app.Save(func(file *config.File) {
		file.BaseURL = base
		file.Token = response.Token
		file.LastEmail = response.User.Email
		file.Timezone = app.Timezone()
		file.DeviceID = app.DeviceID()
		file.PendingDeviceLogin = nil
	}); err != nil {
		return err
	}
	return printAuthSuccess(app, response)
}

func runRegister(app *App, cmd *cobra.Command) error {
	base, err := app.BaseURL(true)
	if err != nil {
		return err
	}
	email := strings.TrimSpace(cmd.Flags().Lookup("email").Value.String())
	if email == "" {
		email, err = app.ReadLine("邮箱：")
		if err != nil {
			return err
		}
	}
	if email == "" {
		return NewUsageError("请提供 --email")
	}
	fromStdin, _ := cmd.Flags().GetBool("password-stdin")
	password, err := app.ReadSecret("密码：", fromStdin)
	if err != nil {
		return err
	}
	if password == "" {
		return NewUsageError("密码不能为空")
	}
	displayName := strings.TrimSpace(cmd.Flags().Lookup("display-name").Value.String())
	client, err := app.ClientForToken(base, "", "auth.register")
	if err != nil {
		return err
	}
	var response api.AuthResponse
	if err := client.Post(cmd.Context(), "/v1/auth/register", map[string]any{
		"email": email, "password": password, "displayName": displayName,
		"deviceName": "qinghui-cli",
	}, "", &response); err != nil {
		return err
	}
	if err := app.Save(func(file *config.File) {
		file.BaseURL = base
		file.Token = response.Token
		file.LastEmail = response.User.Email
		file.Timezone = app.Timezone()
		file.DeviceID = app.DeviceID()
		file.PendingDeviceLogin = nil
	}); err != nil {
		return err
	}
	return printAuthSuccess(app, response)
}

func newDeviceBeginCommand(app *App) *cobra.Command {
	var deviceName string
	command := &cobra.Command{
		Use:   "begin",
		Short: "生成一次性设备登录链接",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			base, err := app.BaseURL(true)
			if err != nil {
				return err
			}
			client, err := app.PublicClient("auth.login.begin")
			if err != nil {
				return err
			}
			var response api.DeviceStartResponse
			if err := client.Post(cmd.Context(), "/v1/auth/device/start", map[string]any{
				"clientKind": "cli", "deviceId": app.DeviceID(),
				"deviceName": firstNonEmpty(deviceName, "qinghui-cli/"+app.Version),
			}, "", &response); err != nil {
				return err
			}
			if response.DeviceCode == "" || response.VerificationURI == "" {
				return NewError("INVALID_RESPONSE", 1, errors.New("设备登录响应缺少必要字段"))
			}
			if err := app.Save(func(file *config.File) {
				file.BaseURL = base
				file.Token = ""
				file.Timezone = app.Timezone()
				file.DeviceID = app.DeviceID()
				file.PendingDeviceLogin = &config.PendingDeviceLogin{
					BaseURL: base, DeviceCode: response.DeviceCode,
					DeviceID: app.DeviceID(), ExpiresAt: response.ExpiresAt,
					Interval: response.Interval,
				}
			}); err != nil {
				return err
			}
			result := map[string]any{
				"status": "pending", "verificationUri": response.VerificationURI,
				"userCode": response.UserCode, "expiresAt": response.ExpiresAt,
				"interval": response.Interval,
			}
			if app.JSONOutput() {
				app.PrintJSON(result)
			} else {
				fmt.Fprintf(app.Out, "请在浏览器打开：%s\n", response.VerificationURI)
				fmt.Fprintf(app.Out, "确认码：%s\n", response.UserCode)
				fmt.Fprintf(app.Out, "登录完成后运行：qinghui auth login finish\n")
			}
			return nil
		},
	}
	command.Flags().StringVar(&deviceName, "device-name", "", "设备名称")
	return command
}

func newDeviceFinishCommand(app *App) *cobra.Command {
	var wait bool
	command := &cobra.Command{
		Use:   "finish",
		Short: "检查设备登录结果并保存 token",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			pending := app.PendingLogin()
			if pending == nil {
				return NewUsageError("没有待完成的设备登录，请先运行 qinghui auth login begin")
			}
			client, err := app.ClientForToken(pending.BaseURL, "", "auth.login.finish")
			if err != nil {
				return err
			}
			deadline := time.Now().Add(10 * time.Minute)
			// Poll no faster than the server-advertised interval (minimum 2s) to
			// respect rate limiting during device login.
			interval := time.Duration(max(pending.Interval, 2)) * time.Second
			for {
				var response api.DeviceTokenResponse
				err := client.Post(cmd.Context(), "/v1/auth/device/token", map[string]any{
					"deviceCode": pending.DeviceCode,
				}, "", &response)
				if err != nil {
					return err
				}
				if response.Token != "" {
					if err := app.Save(func(file *config.File) {
						file.BaseURL = pending.BaseURL
						file.Token = response.Token
						file.LastEmail = response.User.Email
						file.Timezone = app.Timezone()
						file.DeviceID = app.DeviceID()
						file.PendingDeviceLogin = nil
					}); err != nil {
						return err
					}
					return printAuthResult(app, response)
				}
				if !wait || time.Now().After(deadline) {
					result := map[string]any{
						"status": "pending", "expiresAt": pending.ExpiresAt,
						"message": "设备尚未完成登录，请先在浏览器中登录。",
					}
					if app.JSONOutput() {
						app.PrintJSON(result)
					} else {
						fmt.Fprintln(app.Out, result["message"])
					}
					return nil
				}
				select {
				case <-cmd.Context().Done():
					return cmd.Context().Err()
				case <-time.After(interval):
				}
			}
		},
	}
	command.Flags().BoolVar(&wait, "wait", false, "等待用户完成登录")
	return command
}

func newAuthStatusCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "status",
		Short: "检查当前登录状态",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			base, err := app.BaseURL(false)
			if err != nil {
				return err
			}
			if app.Token() == "" {
				result := map[string]any{
					"authenticated": false, "server": base, "reason": "missing_token",
				}
				if pending := app.PendingLogin(); pending != nil {
					result["pendingDeviceLogin"] = true
					result["pendingExpiresAt"] = pending.ExpiresAt
				}
				if app.JSONOutput() {
					app.PrintJSON(result)
				} else if base == "" {
					fmt.Fprintln(app.Out, "未配置服务器地址，也未登录。")
				} else {
					fmt.Fprintln(app.Out, "未登录。")
				}
				return nil
			}
			client, err := app.Client("auth.status")
			if err != nil {
				return err
			}
			var me api.Me
			if err := client.Get(cmd.Context(), "/v1/me", nil, &me); err != nil {
				var apiErr *api.APIError
				if errors.As(err, &apiErr) && apiErr.Status == 401 {
					result := map[string]any{"authenticated": false, "server": base, "reason": "expired"}
					if app.JSONOutput() {
						app.PrintJSON(result)
					} else {
						fmt.Fprintln(app.Out, "会话已过期，请重新登录。")
					}
					return nil
				}
				return err
			}
			result := map[string]any{
				"authenticated": true, "server": base,
				"user": userEmail(me), "workspace": me.WorkspaceName,
				"expiresAt": me.Session.ExpiresAt, "instanceRole": me.InstanceRole,
			}
			if app.JSONOutput() {
				app.PrintJSON(result)
			} else {
				fmt.Fprintf(app.Out, "已登录：%s（%s）\n", userEmail(me), me.WorkspaceName)
			}
			return nil
		},
	}
}

func newAuthWhoamiCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:     "whoami",
		Aliases: []string{"me"},
		Short:   "查看当前用户和工作区",
		Args:    cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			if app.Token() == "" {
				return NewError("UNAUTHORIZED", 3, errors.New("尚未登录，请运行 qinghui auth login begin"))
			}
			client, err := app.Client("auth.whoami")
			if err != nil {
				return err
			}
			var me api.Me
			if err := client.Get(cmd.Context(), "/v1/me", nil, &me); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(me)
			} else {
				fmt.Fprintf(app.Out, "账号：%s\n工作区：%s\n用户：%s\n", me.Email, me.WorkspaceName, me.DisplayName)
			}
			return nil
		},
	}
}

func newAuthLogoutCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "logout",
		Short: "退出当前服务器会话",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			if app.Token() != "" {
				client, err := app.Client("auth.logout")
				if err != nil {
					return err
				}
				// An already-expired session still means logout succeeded locally;
				// only unexpected failures abort before clearing the token.
				if err := client.Post(cmd.Context(), "/v1/auth/logout", nil, "", nil); err != nil {
					var apiErr *api.APIError
					if !errors.As(err, &apiErr) || apiErr.Status != 401 {
						return err
					}
				}
			}
			if err := app.Save(func(file *config.File) {
				file.Token = ""
				file.PendingDeviceLogin = nil
			}); err != nil {
				return err
			}
			if app.JSONOutput() {
				app.PrintJSON(map[string]any{"authenticated": false})
			} else {
				fmt.Fprintln(app.Out, "已退出当前服务器账号")
			}
			return nil
		},
	}
}

func newChangePasswordCommand(app *App) *cobra.Command {
	return &cobra.Command{
		Use:   "change-password",
		Short: "修改当前账号密码",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			current, err := app.ReadSecret("当前密码：", false)
			if err != nil {
				return err
			}
			next, err := app.ReadSecret("新密码（8–72 字节）：", false)
			if err != nil {
				return err
			}
			client, err := app.Client("auth.change-password")
			if err != nil {
				return err
			}
			if err := client.Post(cmd.Context(), "/v1/auth/change-password", map[string]any{
				"currentPassword": current, "newPassword": next,
			}, "", nil); err != nil {
				return err
			}
			_ = app.Save(func(file *config.File) { file.Token = "" })
			// The server revokes every session on password change, so the local
			// token is dead even if clearing the saved token failed.
			if app.JSONOutput() {
				app.PrintJSON(map[string]any{"changed": true, "reloginRequired": true})
			} else {
				fmt.Fprintln(app.Out, "密码已修改，所有旧会话已失效，请重新登录。")
			}
			return nil
		},
	}
}

func printAuthSuccess(app *App, response api.AuthResponse) error {
	result := map[string]any{
		"authenticated": true, "expiresAt": response.ExpiresAt,
		"user": response.User, "workspace": response.Workspace,
	}
	if app.JSONOutput() {
		app.PrintJSON(result)
	} else {
		fmt.Fprintf(app.Out, "已登录：%s（%s）\n", response.User.Email, response.Workspace.Name)
	}
	return nil
}

func printAuthResult(app *App, response api.DeviceTokenResponse) error {
	result := map[string]any{
		"authenticated": true, "expiresAt": response.ExpiresAt,
		"user": response.User, "workspace": response.Workspace,
	}
	if app.JSONOutput() {
		app.PrintJSON(result)
	} else {
		fmt.Fprintf(app.Out, "已登录：%s（%s）\n", response.User.Email, response.Workspace.Name)
	}
	return nil
}

func userEmail(me api.Me) string {
	if me.Email != "" {
		return me.Email
	}
	return me.DisplayName
}
