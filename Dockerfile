FROM node:26-alpine AS admin-build

WORKDIR /src/web/admin
COPY web/admin/package.json web/admin/pnpm-lock.yaml ./
RUN npm install -g pnpm@11.25.0 && pnpm install --frozen-lockfile
COPY web/admin ./
RUN pnpm typecheck && pnpm build:embed

FROM golang:1.25-alpine AS build

WORKDIR /src/server
COPY server/go.mod server/go.sum ./
RUN go mod download

COPY server/cmd ./cmd
COPY server/internal ./internal
COPY --from=admin-build /src/server/internal/adminui/dist ./internal/adminui/dist
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /out/qinghui-server ./cmd/qinghui

FROM alpine:3.22

RUN apk add --no-cache ca-certificates tzdata \
    && adduser -D -u 10001 qinghui

WORKDIR /app
COPY --from=build /out/qinghui-server /usr/local/bin/qinghui-server
RUN mkdir -p /app/data && chown -R qinghui:qinghui /app

USER qinghui
EXPOSE 8080

ENTRYPOINT ["qinghui-server"]
