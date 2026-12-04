# Aeris

A thin Laravel application requiring `mirror-and-mountain/aeris-foundations`.
The package supplies the portal; this repository supplies application extension
points and its ServerSideUp FPM-Apache deployment image.

## Choose your installation

- **Operators:** use `mirror-and-mountain/aeris-docker` for image-only deployment.
  Docker Compose and `.env` are all the portal host needs.
- **Developers:** use the Composer starter to add migrations, model subclasses,
  configuration and custom form fields:

  ```sh
  composer create-project mirror-and-mountain/aeris my-portal
  cd my-portal
  ```

The initial repositories/packages/image must be published before these download
commands are usable. The portal builds worker bundles from a published version
tag of `mirror-and-mountain/aeris-worker`.

## Configure and run

Copy `.env.example` to `.env` if Composer has not done so. Preserve the generated
`APP_KEY`; set unique `DB_PASSWORD` and `MARIADB_ROOT_PASSWORD`, `APP_URL` and
optionally `AERIS_NAME` (default **Aeris**).

Build your customized image, using the local feature profile:

```sh
export AERIS_IMAGE=aeris:custom
docker compose -f compose.yaml -f compose.local.yaml -f compose.build.yaml build
docker compose -f compose.yaml -f compose.local.yaml up -d database
docker compose -f compose.yaml -f compose.local.yaml run --rm portal php artisan migrate --force
docker compose -f compose.yaml -f compose.local.yaml up -d
docker compose -f compose.yaml -f compose.local.yaml exec portal php artisan aeris:portal-user
```

Use `compose.hosting.yaml` instead for hosting defaults. Both variants use the
same image/services/database; only feature flags differ. Local defaults hide
organizations/users and allow local site creation. Hosting does the reverse.
Explicit `.env` flags override profile defaults; saved portal settings override
feature defaults. Both profiles enforce the configured HTTPS origin and MFA.

Open `https://localhost:8443/management`. For local use, accept the generated
self-signed certificate. Hosting needs a trusted TLS proxy/certificate or host
cloudflared tunnel; configure the canonical HTTPS `APP_URL` and explicitly
trusted proxy IPs. Ports bind only to loopback by default.

For a Docker-only source build (no host Composer), generate the initial
application key/passwords with a disposable PHP/Composer container, and build
the image using the commands above. Dependency installation happens in the
image build, including the package's already bundled browser assets. A custom
application should commit its resolved Composer lock file for reproducible
builds. Private Composer repositories may use the Dockerfile's BuildKit
`composer_auth` secret; never copy Composer credentials into the build context.

From **Workers**, create a bundle for the target host and install it there.
Bundle creation runs in a dedicated queue service and downloads and builds the
selected worker version, so that container needs outbound access to GitHub and
Go module dependencies. The worker
API address must be reachable from the portal, including when both run on the
same host. Bundles contain private worker credentials: transfer them securely
and remove downloaded copies after installation.

See the installation-kit README for worker installation, backups, upgrades and
tunnel examples. Database and storage use separate persistent named volumes;
the application uses only **one** database. Queue and scheduler services are
included. Never mount the host Docker socket into the portal.

The full `docker compose ... up -d` command starts the queue, bundle builder and
scheduler automatically. Starting only the portal container does not: those
services must also stay running for backups, site tasks and background checks.
Keep `DB_QUEUE_RETRY_AFTER=1200`; it must exceed the backup job's 1050-second
timeout. Check the services with `docker compose ... ps`.

## Devcontainer preview

Clone all three repositories on a macOS or Linux host with Go and Docker
installed. Copy `.devcontainer/.env.example` to `.devcontainer/.env` and set
the absolute paths to the Foundations and worker checkouts there. Use literal,
unquoted paths without shell variables or inline comments. This gitignored file
also holds the devcontainer's Laravel settings and application key. Open the
Aeris checkout in VS Code and choose **Dev Containers: Reopen in Container**;
that workspace supplies the Aeris path.

If upgrading from the old root `.env.devcontainer`, copy its settings,
especially `APP_KEY`, into `.devcontainer/.env` without duplicating keys.
After verifying them, remove the old file. Setup refuses to proceed while it
exists, preventing an accidental key change that would make encrypted data
unreadable.

Docker Compose gives already-exported environment variables precedence over
the `.env` values. If you previously exported `AERIS_FOUNDATIONS_PATH`,
`AERIS_WORKER_PATH` or `AERIS_DEV_WORKER_PORT`, unset them before launching
VS Code to use the file's values.

The Compose-based devcontainer uses new named volumes compared with the
previous single-container configuration. Existing volumes are not deleted,
but their database and other contents are not automatically migrated.

The first setup installs dependencies using a symlinked Foundations Composer
path repository, creates an isolated SQLite database and application key, runs
migrations, publishes the package's assets, and registers a **Local Development
Worker**. Later starts launch the portal automatically on forwarded port 8000.
The portal's startup script also supervises the Laravel scheduler so worker and
environment checks are dispatched without a separate scheduler terminal.
Open `http://localhost:8000/management` and create an account in the container
terminal with:

```sh
php artisan aeris:portal-user
```

Start the development worker separately in a **host terminal**, with Docker
Desktop or Docker Engine running:

```sh
cd /path/to/aeris
sh .devcontainer/worker.sh
```

It runs directly from `AERIS_WORKER_PATH` and uses the checkout's Compose
templates; stop it with Ctrl-C and restart it after changing Go code. The
`aeris run` and `aeris stop` commands control an installed worker service, not
this foreground development process. Environment lifecycle commands remain
`aeris site start <slug>` and `aeris site stop <slug>`; they require the
development API URL, token file and portal client certificate/key in the calling
terminal, independently of the environment set inside the worker script.
Starting the worker does not start stopped site containers. The development
connection is selected by default when creating a local site. It
does not replace or restart an installed worker. Its API listens on port 18082
on all host interfaces so the container can reach it, and requires a private
client certificate and token. Keep the generated credentials private and use
this only on a trusted development machine. The development certificates
expire after 90 days; replacing them for an existing connection is not yet
automated. To choose another port, set `AERIS_DEV_WORKER_PORT` in
`.devcontainer/.env` **before initial setup**. Registration refuses to
overwrite an existing connection with different credentials or URL.

The launcher also starts a separate, loopback-only browser theme editor gateway
and enables public site URL support so a configured Cloudflare tunnel can serve
vanity and custom domains. This does not publish sites by itself: Cloudflare
must still be connected and its Domains & Tunnels service enabled in the portal.
To explicitly disable this development capability, launch with
`AERIS_EXPERIMENTAL_PUBLIC_SITE_URLS=false sh .devcontainer/worker.sh`.
Standalone/installed workers still require that feature flag to be enabled
explicitly.

The browser theme editor gateway is available
at `http://localhost:18083`. Choose **Edit theme** on a running development
environment to open its browser editor or set up desktop VS Code. The first
launch builds the editor image and may take several minutes. Set
`AERIS_DEV_EDITOR_PORT` in `.devcontainer/.env` to use another local port.
Keep this gateway separate from the authenticated worker API; remote access
requires an explicitly configured HTTPS editor URL and reverse proxy.
Close theme editing in the portal before backups, syncs or other site operations.

The generated credentials and development site files live in the ignored
`aeris/.devcontainer/local/` directory; Docker keeps site databases in its
own volumes. These are separate from an installed worker's `~/.aeris` data and
are not removed when the devcontainer is rebuilt. Do not delete the directory
or Docker volumes unless you intend to lose the development data. If setup is
interrupted during credential generation, inspect the incomplete credentials
before recovering them; the scripts will not silently replace them.

Edits to the portal and Foundations, including Foundations views, are reflected
in the preview. The worker checkout is also mounted at
`/workspaces/aeris-worker` for editing. After changing or rebuilding Foundations' published browser assets,
run `php artisan vendor:publish --tag=aeris-assets --force` in the container.
After changing Composer requirements, run
`COMPOSER=composer.devcontainer.json composer update` in the container.

The devcontainer image includes Go for building worker bundles. Rebuild the
devcontainer after changing its Dockerfile. The devcontainer uses its own
ignored `.devcontainer/.env`, Composer manifest and lock, plus Docker volumes
for dependencies, storage, cache and published
assets. It does not use or change your regular `.env`, vendor directory or
database. The project itself is bind-mounted, but `/workspaces/aeris/storage`
uses a separate Docker volume. Backups under `storage/app/private/site-backups`
are therefore visible inside the container, not in the host checkout.
The preview is local-only, uses HTTP and disables management MFA;
it is not a production deployment. **Required after each devcontainer start:**
run the following in a devcontainer terminal and leave it running:

```sh
php artisan queue:work
```

This handles site tasks and backups. In a separate terminal, run
`php artisan queue:work database --queue=worker-bundles --timeout=900 --tries=1`
for worker builds. SQLite supports the database queue; a separate MariaDB server
is not required for local backups. Existing devcontainers must set
`DB_QUEUE_RETRY_AFTER=1200` in `.devcontainer/.env`; the retry interval must
exceed the 1050-second backup job timeout. Restart any running queue workers
and restart the devcontainer after changing this setting so the preview server
also picks it up. If Laravel's configuration is cached, run
`php artisan config:clear` in the container.

## Extend the portal

```sh
php artisan vendor:publish --tag=aeris-config
```

Add application migrations and configure `aeris.forms.portal_user`,
`aeris.forms.user` and `aeris.forms.organization`; extend the package's model
classes using `aeris.models` if you need casts or domain methods. The package
README documents validation, context restrictions and custom Blade controls.
Application code belongs in `app/`; do not edit `vendor/`.

Local development before publication can temporarily configure a Composer path
repository for `../aeris-foundations`, with its version set to `1.0.0`. Do not
ship that local override/lock in a public release or image.

## Image releases

The image-publishing workflow is included in Composer-created projects. Push
your application, including `.github/workflows/image.yaml` and the resolved
`composer.lock`, to your own GitHub repository with Actions enabled. The workflow
builds amd64/arm64 images and publishes to `ghcr.io/<owner>/<repository>` using
the current GitHub repository, not the upstream starter's image. Image names
are normalized to lowercase by Docker's metadata action.

Push a version tag to publish a release:

```sh
git tag v1.0.0
git push origin v1.0.0
```

For example, `your-org/your-portal` publishes
`ghcr.io/your-org/your-portal:1.0.0`. In the separate Docker installation kit,
select that image during `./setup.sh` or set it in `.env`:

```dotenv
AERIS_IMAGE=ghcr.io/your-org/your-portal:1.0.0
```

Publishing uses the repository's automatic `GITHUB_TOKEN` with `packages: write`;
repository/organization policies must permit it. New GHCR packages are private
by default: make the package public for unauthenticated installation, or run
`docker login ghcr.io` on the deployment host with an account/token authorized
to pull it (`read:packages` for a classic personal access token).

Publish Foundations first so Composer can resolve it. Private Composer
dependencies can use the repository's `COMPOSER_AUTH` Actions secret via a
BuildKit secret. Creating a Composer project does not publish an image;
pushing a `v*` tag triggers publication. Manual workflow runs also publish
commit-SHA image tags.

The Docker installation kit contains no Dockerfile/application code. Refresh
its shared templates after changing infrastructure:

```sh
sh deploy/export-install-kit.sh ../aeris-docker
```

Review and release both repositories together when installation behavior changes.
