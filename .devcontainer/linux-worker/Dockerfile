FROM golang:1.24-alpine AS build
WORKDIR /src
COPY --from=worker go.mod go.sum ./
RUN go mod download
COPY --from=worker cmd ./cmd
COPY --from=worker internal ./internal
RUN CGO_ENABLED=0 go build -trimpath -o /out/aeris ./cmd/aeris

FROM docker:29-dind
RUN apk add --no-cache ca-certificates git socat su-exec
COPY --from=cloudflare/cloudflared:2026.12.0 /usr/local/bin/cloudflared /usr/local/bin/cloudflared
COPY --from=build /out/aeris /usr/local/bin/aeris
COPY --from=worker deploy/wordpress /opt/aeris/wordpress
COPY linux-worker-entrypoint.sh /usr/local/bin/linux-worker-entrypoint
ENTRYPOINT ["sh", "/usr/local/bin/linux-worker-entrypoint"]
