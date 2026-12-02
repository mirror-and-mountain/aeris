FROM mcr.microsoft.com/devcontainers/php:1-8.4-bookworm

COPY --from=docker.io/library/golang:1.24-bookworm /usr/local/go /usr/local/go
ENV PATH=/usr/local/go/bin:${PATH}

USER vscode
ENTRYPOINT ["/bin/sh", "/workspaces/aeris/.devcontainer/serve.sh"]
CMD []
