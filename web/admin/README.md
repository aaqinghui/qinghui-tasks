# 清辉清单管理后台

React + TypeScript + Vite 管理后台。生产构建产物会复制到
`server/internal/adminui/dist/`，由 Go `go:embed` 提供。

## 开发

```bash
pnpm install --frozen-lockfile
pnpm dev
```

开发服务器默认监听 `5173`，`/admin/api` 和 `/v1` 代理到本机 `8080`。

## 构建与嵌入

```bash
pnpm typecheck
pnpm test
pnpm build:embed
```

`build:embed` 会先构建 Vite，再把 `dist` 同步到 Go 的嵌入目录。

## 浏览器验收

需要先启动带测试账号的 Go 服务：

```bash
ADMIN_E2E_EMAIL=admin@example.com \
ADMIN_E2E_PASSWORD='...' \
ADMIN_BASE_URL=http://127.0.0.1:8080 \
pnpm exec playwright test
```

测试只使用环境变量，不把真实账号写入仓库。
