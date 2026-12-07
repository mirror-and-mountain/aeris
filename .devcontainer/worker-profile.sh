#!/bin/sh

find_portal() {
    found=
    for candidate in $(docker ps --filter label=com.docker.compose.service=portal --format '{{.ID}}'); do
        dir=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$candidate")
        if [ "$dir" = "$portal/.devcontainer" ]; then
            if [ -n "$found" ]; then
                echo "Multiple portal devcontainers match this checkout; stop the duplicate before continuing." >&2
                return 1
            fi
            found=$(docker inspect -f '{{.Id}}' "$candidate")
        fi
    done
    test -n "$found" || { echo "Start this checkout's portal devcontainer first." >&2; return 1; }
    printf '%s\n' "$found"
}

disconnect_portal() {
    if [ -f "$state/connected-portal" ]; then
        connected_portal=$(cat "$state/connected-portal")
        case "$connected_portal" in *[!0-9a-f]*|'') echo "Invalid saved portal container ID; inspect $state." >&2; exit 1 ;; esac
        if docker network inspect "$network" >/dev/null 2>&1 &&
           docker network inspect -f '{{range $id, $container := .Containers}}{{println $id}}{{end}}' "$network" | grep -Fxq "$connected_portal"; then
            docker network disconnect "$network" "$connected_portal"
        fi
        rm "$state/connected-portal"
    fi
}

connect_portal() {
    connecting_portal=$1
    disconnect_portal
    docker network connect "$network" "$connecting_portal"
    printf '%s\n' "$connecting_portal" > "$state/connected-portal"
}

forward_site() {
    command -v go >/dev/null || { echo "Go is required on the host for site forwarding." >&2; exit 1; }
    container=$(compose ps -q --status running "$1")
    test -n "$container" || { echo "Start this Linux worker profile first." >&2; exit 1; }
    exec go run "$portal/.devcontainer/site-forward.go" --container "$container" --port "$2"
}
