# Aeris

A thin Laravel portal starter using [Aeris Foundations](https://github.com/mirror-and-mountain/aeris-foundations).
It provides application extension points, a deployment image and development
fixtures. Use [aeris-docker](https://github.com/mirror-and-mountain/aeris-docker)
for an image-only installation.

## Documentation

Start at [Aeris documentation](https://github.com/mirror-and-mountain/aeris-docs):
[Install Aeris](https://github.com/mirror-and-mountain/aeris-docs/blob/main/deployment/install.md),
[Deploy a worker](https://github.com/mirror-and-mountain/aeris-docs/blob/main/deployment/workers.md) and
[Update Aeris](https://github.com/mirror-and-mountain/aeris-docs/blob/main/deployment/update.md).
The documentation repository has not yet been published. Until then, use a
local sibling `aeris-docs` checkout.
Packages and images must also be published before download-based installation.

## Customising the portal

The UI, views and domain services come from Aeris Foundations; keep application
extensions here in `app/`. The portal follows the device theme by default, with
light/dark controls beside the account menu. Settings retain the uploaded header
logo and favicon.

Publish copy with `php artisan vendor:publish --tag=aeris-copy`. Override only
the wording you need in `config/aeris-page-copy.php`, `aeris-guides-copy.php`,
`aeris-forms-copy.php` or `aeris-messages-copy.php`; the runtime keys stay under
`aeris-copy.*`. Do not retain an old `config/aeris-copy.php` override.
Custom views belong under `resources/views/vendor/aeris/`.

For a host-built Tailwind theme, import the package's
`resources/css/app.css`, add your source paths and token overrides, and set
`AERIS_STYLESHEET` to the compiled asset URL. The package's CSS README maps
components to their stylesheet files.

## Development

Open this checkout in VS Code Dev Containers after configuring
`.devcontainer/.env` from `.devcontainer/.env.example`.

Setup uses the local Foundations checkout with the exact package version pinned
in this starter's `composer.json`; no separate devcontainer version update is needed.

In the container:

```sh
php artisan aeris:user
```

The portal, scheduler and both queue consumers (site tasks and worker bundle
builds) start automatically and are restarted when they exit, including after
**Restart queue workers** in the portal. Queue output is written to
`storage/logs/queue.log` and `storage/logs/queue-bundles.log`. See the devcontainer guide
for source and Linux installation fixtures, resource budgets and security.

For local worker changes, the devcontainer can build an installation bundle
from the mounted worker checkout without publishing a release: use version
`v0.0.0-dev` on the worker bundle form. This version is restricted to the
devcontainer. The Linux development worker is built from the same checkout by
`.devcontainer/linux-worker.sh up`; the Linux installation-test host can
install the locally built bundle using `.devcontainer/linux-install-worker.sh copy`.
Restart or reset these fixtures only when needed: reset removes their worker
and nested Docker data.

For a full local reset, run `./.devcontainer/reset.sh --yes` on the host. It
permanently removes portal storage and local worker sites and requires portal
Cloudflare resources and managed ingress to be cleaned up first. If only stale
native connector state remains, `./.devcontainer/reset.sh --force` also removes
that local state. First verify its remote tunnel and any orphaned connector have
been removed: force does not inspect or delete them. The portal, worker lock,
site ownership and managed-ingress checks still apply.

The native development worker defaults to a 5000-millicore, 5632-MiB site
budget. The source-built Linux and installation-test workers default to
3000 millicores and 5120 MiB each. These are separate admission budgets, not
dedicated physical resources: Docker Desktop and the host must have enough
memory for the workers and running sites together. Lower the development
budgets if necessary, or run fewer workers at once. Existing overrides in
`.devcontainer/.env` continue to take precedence for the native worker.

Native SSH works locally without extra configuration. `.devcontainer/worker.sh`
binds SSH listeners to `127.0.0.1` and enables `AERIS_SSH_LOCAL_ONLY`, so the
DNS-only `ssh.<site>` record points at `127.0.0.1` and connects from this Mac
only, regardless of LAN address changes. To test from other devices, set
`AERIS_SSH_BIND_ADDRESS` and `AERIS_SSH_PUBLIC_HOST` in `.devcontainer/.env` to
the Mac's current LAN address, then restart `.devcontainer/worker.sh`.

The local Mac worker uses `AERIS_SSH_FIREWALL_MODE=manual`; managed mode requires
a Linux Docker host with nftables. Use `AERIS_SSH_PORT_START` and
`AERIS_SSH_PORT_END` to restrict native listeners to an exclusively reserved
TCP range (49152–65535 by default). Shell overrides take precedence over the
development environment file.
