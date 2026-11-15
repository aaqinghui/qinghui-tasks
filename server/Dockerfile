FROM golang:1.24-alpine AS build

WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download

COPY cmd ./cmd
COPY internal ./internal
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /out/qinghui ./cmd/qinghui

FROM alpine:3.22

RUN apk add --no-cache ca-certificates tzdata \
    && adduser -D -u 10001 qinghui

WORKDIR /app
COPY --from=build /out/qinghui /usr/local/bin/qinghui
RUN mkdir -p /app/data && chown -R qinghui:qinghui /app

USER qinghui
EXPOSE 8080

ENTRYPOINT ["qinghui"]
