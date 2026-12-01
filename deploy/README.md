# Image deployment

`Dockerfile` builds the single Aeris application image. The root Compose files
define shared infrastructure plus local/hosting flag overrides. Include
`compose.build.yaml` when building a customized application.

`entrypoint.sh` checks the application key and prepares persistent storage.
Migrations are an explicit deployment step, not run concurrently by every
service. Queue and scheduler share the same image, configuration and storage.

`export-install-kit.sh` exports the runtime-only Compose definitions and example
environment to the sibling `aeris-docker` repository. The image-only installation
kit deliberately contains no build recipe.

See the root README and installation-kit README for full instructions.
