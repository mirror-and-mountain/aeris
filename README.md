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
commands are usable. The worker is independently installed from
`mirror-and-mountain/aeris-worker`.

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

See the installation-kit README for worker pairing, backups, upgrades and
tunnel examples. Database and storage use separate persistent named volumes;
the application uses only **one** database. Queue and scheduler services are
included. Never mount the host Docker socket into the portal.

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

The tag-triggered GitHub Actions workflow builds amd64/arm64 images from this
application and publishes to `ghcr.io/mirror-and-mountain/aeris`. Publish
Foundations first so Composer can resolve it. Set the GHCR package's visibility
to public for unauthenticated operator installation. Private Composer dependencies
can use the repository's `COMPOSER_AUTH` Actions secret via a BuildKit secret.
No registry publication occurs merely by scaffolding these files.

The Docker installation kit contains no Dockerfile/application code. Refresh
its shared templates after changing infrastructure:

```sh
sh deploy/export-install-kit.sh ../aeris-docker
```

Review and release both repositories together when installation behavior changes.
