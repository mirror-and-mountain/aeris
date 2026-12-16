FROM debian:bookworm-slim
ENV container=docker
RUN printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d \
    && chmod 755 /usr/sbin/policy-rc.d \
    && apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        systemd systemd-sysv dbus ca-certificates curl git iptables iproute2 procps netcat-openbsd socat \
    && install -m 755 -d /etc/apt/keyrings \
    && curl --fail --silent --show-error --location https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
    && chmod 644 /etc/apt/keyrings/docker.asc \
    && printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian bookworm stable\n' "$(dpkg --print-architecture)" > /etc/apt/sources.list.d/docker.list \
    && apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin \
    && systemctl enable docker.service \
    && systemctl mask getty.target console-getty.service systemd-logind.service \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists
COPY --from=cloudflare/cloudflared:2026.12.0@sha256:cfe98613e211b393c5dd7dfd7adc4d302a16d87d7601b5f193edf343cc1e0254 /usr/local/bin/cloudflared /usr/local/bin/cloudflared
COPY --from=golang:1.24-bookworm /usr/local/go /usr/local/go
RUN ln -s /usr/local/go/bin/go /usr/local/bin/go
COPY entrypoint.sh /usr/local/sbin/linux-install-worker-entrypoint
STOPSIGNAL SIGRTMIN+3
ENTRYPOINT ["sh", "/usr/local/sbin/linux-install-worker-entrypoint"]
