FROM golang:1.24-alpine AS build
WORKDIR /src
COPY --from=worker go.mod go.sum ./
RUN go mod download
COPY --from=worker cmd ./cmd
COPY --from=worker internal ./internal
RUN CGO_ENABLED=0 go build -trimpath -o /out/aeris ./cmd/aeris

FROM docker:29-dind
RUN apk add --no-cache ca-certificates git socat su-exec
COPY --from=cloudflare/cloudflared:2026.12.0@sha256:cfe98613e211b393c5dd7dfd7adc4d302a16d87d7601b5f193edf343cc1e0254 /usr/local/bin/cloudflared /usr/local/bin/cloudflared
RUN su-exec 33:33 cloudflared --version
COPY --from=build /out/aeris /usr/local/bin/aeris
COPY --from=worker deploy/shared /opt/aeris/templates/shared
COPY --from=worker deploy/apps /opt/aeris/templates/apps
COPY linux-worker-entrypoint.sh /usr/local/bin/linux-worker-entrypoint
ENTRYPOINT ["sh", "/usr/local/bin/linux-worker-entrypoint"]
