# AI 开发、应用、CLI 与服务端发布 Runbook

本文给继续维护清辉清单的 AI 或开发者使用。它回答四类问题：

1. 应用怎样从 release 分支和 tag 正式发版？
2. 后端功能改完后，CLI 和 Skill 是否必须一起改？
3. 服务端怎样从当前 `main` 安全升级？
4. CLI 和 Skill 怎样打包成 GitHub Release，供另一个 AI 直接安装？

安装说明属于 README 和 Release；Skill 只负责安装后的任务操作。不要重新把安装或编译
步骤写回 `.agents/skills/qinghui-tasks/SKILL.md`。

> 发布冻结：没有用户当轮明确的“推送/打 tag/发布”指令，不 push、不打 tag、不创建 Release；
> 只准备候选包并把发布记录写成“未发布/候选”。用户验收后再执行本文的 tag 流程。

## 1. 先判断改动范围

| 改动 | 服务端 | CLI | Skill | 发布顺序 |
| --- | --- | --- | --- | --- |
| 只改服务端内部逻辑，API 和错误码不变 | 更新并部署 | 通常不改 | 通常不改 | 服务端 |
| 新增向后兼容字段或接口 | 更新、补测试、更新 API 文档 | 需要展示或使用该字段时才改 | 命令或行为可见时才改 | 服务端先上线，CLI 后发布 |
| 新增 CLI 命令或参数 | 先提供对应接口 | 必改并补测试 | 补命令说明 | 服务端先上线，CLI 后发布 |
| 重命名、删除接口或改变错误语义 | 视为破坏性变更 | 必须同步改 | 必须同步改 | 升主版本并协调发布 |
| 只改 Skill 文案、安全规则或示例 | 不改 | 通常不改 | 更新并重新打包 | CLI/Skill Release |
| 数据迁移 | 补迁移与升级测试 | 只有协议变化才改 | 通常不改 | 先验证迁移，再部署 |

判断原则：

- 后端接口变了不等于 CLI 必须跟着发版。只有 CLI 需要读写新字段、改变命令行为、
  改变错误解释或新增能力时，才改 CLI。
- 新 CLI 依赖新接口时，**先部署服务端，再发布 CLI**。旧 CLI 必须能在新服务端上继续工作。
- 不为了“版本看起来一致”而修改 CLI；CLI 版本按自身行为兼容性递增。
- 任何影响现有 Android、HarmonyOS 或 iOS 同步协议的改动，都要按仓库根目录
  `AGENTS.md` 的回归门禁处理。

### 1.1 应用发版流程

应用正式发版使用 `vX.Y.Z` tag，完整步骤、更新日志格式和检查清单见
[发版规范](RELEASING.md)。

- 功能先合入 `main`；发版冻结时从最新 `main` 切短生命周期 `release/x.y.z`。
- release 分支只放版本号、`docs/releases/<tag>.md`、交付记录和发版阻塞修复。
- 更新日志必须按“新增/改进/修复（模块）”写清用户可感知结果；文件缺失时 Actions 不发布。
- 应用 Release 同时附带最新 `qinghui-cli-vX.Y.Z` 的 CLI/Skill；CLI/Skill 有变化时先发
  CLI tag。
- `main` 的 push 只做验证，不产出发布包；tag 才构建和发布。

## 2. 后端接口变更

至少同步检查这些位置：

- `docs/API.md`、`docs/DATA_MODEL.md`、`docs/USER_SYSTEM.md`
- `server/internal/httpapi/`：路由、鉴权、错误码、工作区隔离
- `server/internal/store/`：模型、迁移、事务边界
- `server/internal/httpapi/*_test.go`：成功、失败、冲突和幂等
- `tools/qinghui-cli/internal/api/`：仅在 CLI 实际使用该接口时修改
- `.agents/skills/qinghui-tasks/SKILL.md`：仅在用户可见命令或行为变化时修改

新增接口默认保持向后兼容。禁止在没有主版本升级的情况下重命名或删除已有字段，
也不要改变 `401`、`403`、`409`、`429` 的业务含义。

## 3. 测试门禁

服务端：

```bash
cd server
go test ./...
go vet ./...
```

CLI：

```bash
cd tools/qinghui-cli
go test ./...
go vet ./...
```

Skill 结构：

```bash
python3 -m venv /tmp/qinghui-skill-validate-venv
/tmp/qinghui-skill-validate-venv/bin/pip install pyyaml
/tmp/qinghui-skill-validate-venv/bin/python \
  ~/.codex/skills/.system/skill-creator/scripts/quick_validate.py \
  .agents/skills/qinghui-tasks
```

服务端和 CLI 的构建、安装验证方法见下文。没有实际启动和实际下载验证，不要把发布
标记为完成。

## 4. 示例服务器部署

本节只保留通用部署流程，真实主机、账号、路径和容器数据不写入公开仓库。部署实例通过
你自己的 SSH 别名 `<server-alias>` 管理。部署前先重新读取实际状态，不要假设路径和容器永远不变：

> 以下命令中的 `<...>` 是文档占位符，不是可直接执行的 shell 语法；复制前请替换成你自己的值。

```bash
ssh <server-alias> 'sudo -n docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"'
```

示例拓扑：

| 对象 | 示例值 |
| --- | --- |
| 公网 API 前缀 | `https://<public-host>/qinghui` |
| 管理后台 | `https://<public-host>/admin/` |
| 设备登录页 | `https://<public-host>/device` |
| 部署目录 | `<deploy-root>/qinghui` |
| API 容器 | `qinghui-api`，宿主端口 `127.0.0.1:18080` |
| 数据库 | 独立 `mysql` 容器，网络 `<db-network>`，库名 `qinghui` |
| 入口代理 | `<edge-proxy>`（Caddy），路径 `/qinghui/*` 去掉前缀后转发 |
| API 配置 | `<deploy-root>/qinghui/.private/api.env`，不要把内容写到聊天或 Git |

不要在你的部署主机上运行仓库自带的 `server/docker-compose.yml`。它会创建新的 MySQL
卷和不同端口，不一定符合既有部署方式。升级使用
`<deploy-root>/qinghui/compose.yaml`。

若使用实际用户数据，升级前必须按仓库规范备份并验证恢复；示例库不能替代真实备份演练。

### 4.1 构建服务端发布包

在仓库根目录执行：

```bash
SHORT="$(git rev-parse --short=7 HEAD)"
REV="$(git rev-parse HEAD)"
REL="/tmp/qinghui-server-${SHORT}"
mkdir -p "$REL"

(cd web/admin && pnpm install --frozen-lockfile && pnpm typecheck && pnpm test && pnpm build:embed)
(cd server && go test ./... && go vet ./...)
(cd server && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build \
  -tags timetzdata -trimpath -ldflags='-s -w' \
  -o "$REL/qinghui" ./cmd/qinghui)

ssh <server-alias> 'cat /etc/ssl/certs/ca-certificates.crt' > "$REL/ca-certificates.crt"
```

必须保留 `-tags timetzdata`。当前运行镜像是 `scratch`，没有系统时区数据库；
不加这个 tag 会启动失败并报 `unknown time zone Asia/Shanghai`。

生成运行镜像文件：

```bash
cat > "$REL/Dockerfile" <<EOF
FROM scratch
LABEL org.opencontainers.image.revision="${REV}"
COPY ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY qinghui /usr/local/bin/qinghui
WORKDIR /app
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/qinghui"]
EOF

(cd "$REL"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum qinghui ca-certificates.crt Dockerfile > SHA256SUMS
  else
    shasum -a 256 qinghui ca-certificates.crt Dockerfile > SHA256SUMS
  fi
)
COPYFILE_DISABLE=1 tar -C "$REL" -czf "/tmp/qinghui-server-${SHORT}.tar.gz" .
```

### 4.2 在服务器建立新镜像

```bash
scp "/tmp/qinghui-server-${SHORT}.tar.gz" <server-alias>:/tmp/
ssh <server-alias> "
  sudo install -d -m 750 -o root -g root <deploy-root>/qinghui/releases/${SHORT}
  sudo tar -xzf /tmp/qinghui-server-${SHORT}.tar.gz \
    -C <deploy-root>/qinghui/releases/${SHORT}
  sudo chmod 755 <deploy-root>/qinghui/releases/${SHORT}/qinghui
  sudo docker build -t qinghui-api:${SHORT} <deploy-root>/qinghui/releases/${SHORT}
"
```

### 4.3 同库启动 Check

正式替换前先启动一个临时容器，验证迁移、数据库连接和页面：

```bash
ssh <server-alias> "
  sudo docker rm -f qinghui-api-canary >/dev/null 2>&1 || true
  sudo docker run -d --name qinghui-api-canary \
    --network <db-network> \
    -p 127.0.0.1:18081:8080 \
    --env-file <deploy-root>/qinghui/.private/api.env \
    -e QINGHUI_ALLOW_REGISTRATION=false \
    -e GOMEMLIMIT=192MiB \
    --read-only \
    --tmpfs /tmp:size=16m,mode=1777 \
    --cap-drop ALL \
    --security-opt no-new-privileges:true \
    --memory 256m \
    qinghui-api:${SHORT}
  for i in \$(seq 1 60); do
    curl -fsS http://127.0.0.1:18081/health && break
    sleep 0.5
  done
  curl -fsS -o /dev/null -w 'admin=%{http_code}\n' http://127.0.0.1:18081/admin/
  curl -fsS -o /dev/null -w 'device=%{http_code}\n' 'http://127.0.0.1:18081/device?code=TEST'
  sudo docker logs --tail 80 qinghui-api-canary
"
```

如果临时容器没有健康返回，先看日志，不要替换正式容器。验证完成后删除 canary：

```bash
ssh <server-alias> 'sudo docker rm -f qinghui-api-canary'
```

### 4.4 切换正式容器

先备份 Compose 和 Caddy 配置，不备份数据库：

```bash
ssh <server-alias> "
  STAMP=\$(date +%Y%m%d-%H%M%S)
  BACKUP=<deploy-root>/qinghui/backups/before-${SHORT}-\${STAMP}
  sudo install -d -m 700 -o root -g root \"\$BACKUP\"
  sudo cp -a <deploy-root>/qinghui/compose.yaml \"\$BACKUP/compose.yaml\"
  sudo cp -a <deploy-root>/qinghui/.private/api.env \"\$BACKUP/api.env\"
  sudo cp -a <ops-root>/hermes/caddy/Caddyfile \"\$BACKUP/Caddyfile\"
  sudo sed -i -E 's#^([[:space:]]*image:[[:space:]]*)qinghui-api:.*#\1qinghui-api:${SHORT}#' \
    <deploy-root>/qinghui/compose.yaml
  sudo bash -c 'cd <deploy-root>/qinghui && docker compose -f compose.yaml up -d --force-recreate'
"
```

等待并检查：

```bash
ssh <server-alias> '
  for i in $(seq 1 60); do
    curl -fsS http://127.0.0.1:18080/health && break
    sleep 0.5
  done
  sudo docker ps --filter name=qinghui-api \
    --format "{{.Names}} {{.Image}} {{.Status}} {{.Ports}}"
'
```

### 4.5 Caddy 路由

只有新增页面、管理后台或设备登录路由时才改边缘代理。边缘代理必须同时转发：

- `/qinghui/*` 到 `qinghui-api:8080`，用于 API
- `/admin` 与 `/admin/*` 到 `qinghui-api:8080`，用于管理后台
- `/device` 与 `/device/*` 到 `qinghui-api:8080`，用于 CLI 设备登录
- `/v1/auth/device/*` 到 `qinghui-api:8080`，用于设备登录页提交授权

设备页由 `/device` 提供，但页面内的授权请求是站点根路径
`POST /v1/auth/device/approve`。如果只转发 `/qinghui/*` 和 `/device`，页面能打开，
提交时却会得到 Caddy 的 `404`。只转发设备授权前缀，不要把整个 `/v1/*` 转给清辉，
因为 `/v1/models` 和 `/v1/chat/completions` 属于同机其他服务。

管理后台的静态资源使用 `/admin/assets/*` 绝对路径，所以不能只把它放在
`/qinghui/admin` 子路径下。修改后先验证，再重启：

```bash
ssh <server-alias> "
  sudo docker exec <edge-proxy> caddy validate \
    --config /etc/caddy/Caddyfile --adapter caddyfile
  sudo docker restart <edge-proxy>
"
```

边缘代理配置关闭了管理 API，`caddy reload` 不可用，因此这里使用容器重启。

### 4.6 公网验收

```bash
curl -fsS https://<public-host>/qinghui/health
curl -fsS -o /dev/null -w 'admin=%{http_code}\n' https://<public-host>/admin/
curl -fsS -o /dev/null -w 'device=%{http_code}\n' 'https://<public-host>/device?code=TEST'
curl -sS -o /dev/null -w 'device-approve=%{http_code}\n' \
  -X POST -H 'Content-Type: application/json' -d '{}' \
  https://<public-host>/v1/auth/device/approve
curl -sS -o /dev/null -w 'chat=%{http_code}\n' https://<public-host>/v1/models
```

预期：健康检查 `200`，管理页 `200`，设备页 `200`，设备授权接口为 `400`（空请求的
参数校验，不是 `404`），原有聊天接口仍为 `401`。
另外核对新容器日志无 `error`、`fatal`、`panic`，并确认迁移后的数据量没有异常下降。

### 4.7 回滚

旧镜像和配置备份仍在原处。回滚时只改 Compose 镜像 tag，再执行
`docker compose up -d --force-recreate`。新增表或字段是向后兼容的，不要为了回滚
删除它们。若 Caddy 也改过，从同一备份目录恢复 `Caddyfile` 并重启代理。

## 5. CLI 与 Skill 的 GitHub Release

### 5.1 版本规则

- 修复 CLI bug、文档或安装流程：修订版本，例如 `0.3.0 -> 0.3.1`
- 新增用户可见命令、参数或能力：次版本，例如 `0.3.1 -> 0.4.0`
- 不兼容地删除命令、改变参数或协议：主版本
- Git tag 使用 `qinghui-cli-vX.Y.Z`
- Skill 包版本与同一次 CLI 发布一致，例如 `qinghui-tasks-skill-X.Y.Z.tar.gz`

先把代码、README 和 Skill 全部提交到 `main`，再打 tag；不要把 tag 打在文档或 Skill
还没更新的提交上。

`tools/qinghui-cli/cmd/qinghui/main.go` 的 `version` 默认值是开发构建的标识；发布构建
必须通过 `-ldflags="-X main.version=${VERSION}"` 注入正式版本。进入下一轮开发时可以
把默认值推进到下一版 `-dev`，但不要依赖它生成 Release。

### 5.2 构建和打包

```bash
VERSION=0.3.1
OUT="/tmp/qinghui-cli-release-${VERSION}"
mkdir -p "$OUT"

(cd tools/qinghui-cli && go test ./... && go vet ./...)

for target in linux-amd64 linux-arm64 darwin-arm64 darwin-amd64; do
  os="${target%%-*}"
  arch="${target##*-}"
  stage="$OUT/$target"
  mkdir -p "$stage"
  (cd tools/qinghui-cli && CGO_ENABLED=0 GOOS="$os" GOARCH="$arch" \
    go build -tags timetzdata -trimpath \
    -ldflags="-s -w -X main.version=${VERSION}" \
    -o "$stage/qinghui" ./cmd/qinghui)
  cp tools/qinghui-cli/README.md "$stage/README.md"
  cp LICENSE "$stage/LICENSE"
  cp THIRD_PARTY_NOTICES.md "$stage/THIRD_PARTY_NOTICES.md"
  (cd "$stage" && COPYFILE_DISABLE=1 tar -czf \
    "$OUT/qinghui-${VERSION}-${target}.tar.gz" \
    qinghui README.md LICENSE THIRD_PARTY_NOTICES.md)
done

SKILL_STAGE="$OUT/skill-stage"
mkdir -p "$SKILL_STAGE/qinghui-tasks/agents"
cp LICENSE "$SKILL_STAGE/qinghui-tasks/LICENSE"
cp THIRD_PARTY_NOTICES.md "$SKILL_STAGE/qinghui-tasks/THIRD_PARTY_NOTICES.md"
cp .agents/skills/qinghui-tasks/SKILL.md \
  "$SKILL_STAGE/qinghui-tasks/SKILL.md"
cp .agents/skills/qinghui-tasks/agents/openai.yaml \
  "$SKILL_STAGE/qinghui-tasks/agents/openai.yaml"
(cd "$SKILL_STAGE" && COPYFILE_DISABLE=1 tar -czf \
  "$OUT/qinghui-tasks-skill-${VERSION}.tar.gz" qinghui-tasks)

cd "$OUT"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum qinghui-${VERSION}-*.tar.gz \
    qinghui-tasks-skill-${VERSION}.tar.gz > qinghui-${VERSION}-SHA256SUMS.txt
else
  shasum -a 256 qinghui-${VERSION}-*.tar.gz \
    qinghui-tasks-skill-${VERSION}.tar.gz > qinghui-${VERSION}-SHA256SUMS.txt
fi
```

README 里的 Release tag、资产名和 `grep` 校验规则必须一起更新。发布前执行：

```bash
rg -n 'qinghui-cli-v|qinghui-[0-9]|qinghui-tasks-skill' \
  tools/qinghui-cli/README.md README.md .agents/skills/qinghui-tasks
```

### 5.3 创建 GitHub Release

```bash
VERSION=0.3.1
TAG="qinghui-cli-v${VERSION}"
OUT="/tmp/qinghui-cli-release-${VERSION}"
NOTES="docs/releases/${TAG}.md"

git status --short
test -f "$NOTES"
git tag "$TAG"
git push origin "$TAG"

GH_TOKEN="$GH_TOKEN" gh release create "$TAG" \
  --repo aaqinghui/qinghui-tasks \
  --title "清辉清单 CLI ${VERSION}" \
  --notes-file "$NOTES" \
  "$OUT"/qinghui-${VERSION}-*.tar.gz \
  "$OUT"/qinghui-tasks-skill-${VERSION}.tar.gz \
  "$OUT"/qinghui-${VERSION}-SHA256SUMS.txt
```

`docs/releases/qinghui-cli-vX.Y.Z.md` 必须随 tag 提交；GitHub Actions 也会检查这个文件。

创建 Release 的执行者需要有 `gh auth login` 或 `GH_TOKEN`；下载安装公开仓库不需要额外权限。
Release 说明必须同时说明 CLI 和 Skill 是两个独立资产、安装位置和公开下载方式。

已发布版本不要替换同名资产。需要修正已发布内容时，重新打一个 patch 版本并发布新的
tag；只有刚发布、尚未对外分发且需求方明确同意时，才替换原资产。

`qinghui-cli-v0.3.0` 已由包含 `LICENSE`/`THIRD_PARTY_NOTICES.md` 的 0.3.1 取代并从远端
删除。后续 Release 必须同时打包许可证、第三方声明和对应 Skill 文件，不能只更新 tag
而保留旧资产。

### 5.4 下载安装验收

不要只检查 GitHub 页面。用实际安装命令重新下载：

```bash
VERSION=0.3.1
TAG="qinghui-cli-v${VERSION}"
TMP_DIR="$(mktemp -d)"
gh release download "$TAG" \
  --repo aaqinghui/qinghui-tasks \
  --dir "$TMP_DIR" \
  --pattern 'qinghui-'"${VERSION}"'-linux-amd64.tar.gz' \
  --pattern 'qinghui-tasks-skill-'"${VERSION}"'.tar.gz' \
  --pattern 'qinghui-'"${VERSION}"'-SHA256SUMS.txt'

(
  cd "$TMP_DIR"
  grep -E \
    "qinghui-${VERSION}-linux-amd64\\.tar\\.gz|qinghui-tasks-skill-${VERSION}\\.tar\\.gz" \
    "qinghui-${VERSION}-SHA256SUMS.txt" > downloaded-SHA256SUMS.txt
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -c downloaded-SHA256SUMS.txt
  else
    shasum -a 256 -c downloaded-SHA256SUMS.txt
  fi
)

tar -xzf "$TMP_DIR/qinghui-${VERSION}-linux-amd64.tar.gz" -C "$TMP_DIR"
mkdir -p "$TMP_DIR/skills"
tar -xzf "$TMP_DIR/qinghui-tasks-skill-${VERSION}.tar.gz" -C "$TMP_DIR/skills"
"$TMP_DIR/qinghui" version &&
test -f "$TMP_DIR/LICENSE" &&
test -f "$TMP_DIR/THIRD_PARTY_NOTICES.md" &&
test -f "$TMP_DIR/skills/qinghui-tasks/SKILL.md" &&
test -f "$TMP_DIR/skills/qinghui-tasks/LICENSE" &&
test -f "$TMP_DIR/skills/qinghui-tasks/THIRD_PARTY_NOTICES.md" &&
test -f "$TMP_DIR/skills/qinghui-tasks/agents/openai.yaml"
```

至少在一个 Linux x86_64 环境和一个 macOS 环境验证解压、版本和 Skill 文件。

## 6. 交付记录

每次服务端或 CLI 发布后，在 `docs/DELIVERY.md` 追加：

- 日期和发布提交
- 服务端镜像 tag 或 CLI tag
- 实际部署的服务器和公网验收结果
- Release 资产名、SHA-256 和下载验证结果
- 未验证事项或仍需人工确认的事项

最终状态必须满足：

- `git status --short` 没有混入发布产物或用户未提交改动
- 服务端容器日志无启动错误
- CLI Release 可以从 GitHub 实际下载并运行
- Skill 包可以解压到技能目录并被 Agent 发现
- 安装说明没有重新塞回 Skill

## 7. 给 AI 的标准提示词

后端功能部署：

```text
先读 AGENTS.md 和 docs/AGENT_RELEASE_RUNBOOK.md。
判断这次后端/API 改动是否影响 CLI 和 qinghui-tasks Skill；
如果只影响服务端，就按 Runbook 构建 Linux 镜像、跑测试和 canary，
再升级 <server-alias> 上的 qinghui-api，并完成公网健康检查。
不要运行 server/docker-compose.yml，不要打印 .private 配置内容。
```

CLI 与 Skill 发布：

```text
先读 AGENTS.md 和 docs/AGENT_RELEASE_RUNBOOK.md。
确认 CLI 版本和 API 兼容性，更新 README、Skill 和测试；
构建 Linux/macOS 四个目标，连同 qinghui-tasks Skill 和 SHA256SUMS
发布为 qinghui-cli-vX.Y.Z GitHub Release。
最后用 gh release download 实际安装验证，并记录到 docs/DELIVERY.md。
不要把安装步骤写回 Skill。
```
