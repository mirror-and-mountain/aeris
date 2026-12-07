# Linux bundle installation host

This opt-in privileged, development-only systemd fixture starts without Aeris
installed. From the Aeris checkout, run `sh .devcontainer/linux-install-worker.sh up`.
By default the host has a 4-CPU, 6-GiB container limit and a 3000-millicore,
5120-MiB site budget. Override the `AERIS_INSTALL_WORKER_*` variables in the
shell before starting it if the Docker host cannot spare that capacity.
Recreating this container removes its installed worker; it is not an update path.
Docker and containerd use separate named volumes so image extraction can create
overlay whiteouts. Existing containers must be recreated to receive the new
containerd volume; do not recreate one containing data you need.
Site forwarding requires `socat` from the profile image; an older container
must have it installed before using the forwarder.
See the [full installation-test guide](https://github.com/mirror-and-mountain/aeris-docs/blob/main/development/linux-install-worker.md)
before using or resetting it. The prospective
`mirror-and-mountain/aeris-docs` repository is not yet published.
