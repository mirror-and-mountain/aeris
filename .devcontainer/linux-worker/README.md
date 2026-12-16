# Isolated Linux development worker

This opt-in privileged Docker-in-Docker fixture runs a source-built worker for
trusted development only. From the Aeris checkout, `sh .devcontainer/linux-worker.sh up`
starts it and `sh .devcontainer/linux-worker.sh register` registers it.
Its default 3000-millicore, 5120-MiB site budget fits one Lightweight
development environment plus Lightweight staging and production environments.
The host container is limited to 4 CPUs and 6 GiB; shell overrides beginning
`AERIS_LINUX_WORKER_` can adjust those limits and the site budget.
After updating the profile image, run `up` to rebuild it before using site
forwarding; the forwarder requires `socat` inside the worker.
The image includes a pinned `cloudflared` binary for the Linux worker. Run
`up` again to rebuild and recreate an older profile container.
See the [full guide](https://github.com/mirror-and-mountain/aeris-docs/blob/main/development/linux-worker.md)
before using, resetting, or renewing it. The prospective
`mirror-and-mountain/aeris-docs` repository is not yet published.
