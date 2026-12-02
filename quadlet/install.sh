#!/bin/sh
# Installs the Quadlet units in this directory for the current user (rootless), or system-wide when run
# as root, and reloads systemd so it generates the services. Run it again after changing a unit here;
# changes to config/ and .env only need a restart of the service concerned.
#
# Quadlet needs absolute paths for build contexts, bind mounts and the .env file, so the units use
# @REPO_DIR@, which is replaced here with this repository's absolute path.
#
#   quadlet/install.sh                install and reload systemd
#   quadlet/install.sh --render DIR   only write the rendered units to DIR (used by check.sh); the
#                                     REPO_DIR variable overrides the path written into them
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd -P)
if [ "${1:-}" = "--render" ]; then
  repo_dir=${REPO_DIR:-$repo}
else
  repo_dir=$repo
fi
case "$repo_dir" in
  *[[:space:]%\$\\\|\&]*)
    echo "error: the repository path '$repo_dir' contains a space or one of % \$ \\ | &, which systemd" >&2
    echo "       units can't take as is. Clone it somewhere else, for example ~/healthdata-eu-catalogue-poc." >&2
    exit 1 ;;
esac

render() { # render DIR: write every unit to DIR with @REPO_DIR@ filled in
  for f in "$repo"/quadlet/*.network "$repo"/quadlet/*.volume "$repo"/quadlet/*.build "$repo"/quadlet/*.container; do
    sed "s|@REPO_DIR@|$repo_dir|g" "$f" > "$1/$(basename "$f")"
  done
}

if [ "${1:-}" = "--render" ]; then
  [ -n "${2:-}" ] || { echo "usage: $0 --render DIR" >&2; exit 2; }
  mkdir -p "$2"
  render "$2"
  exit 0
fi

if [ ! -f "$repo/.env" ]; then
  echo "error: $repo/.env is missing. Create it first: cp .env.example .env" >&2
  exit 1
fi

config=${XDG_CONFIG_HOME:-$HOME/.config}
if [ "$(id -u)" -eq 0 ]; then
  containers=/etc/containers
  unit_dir=/etc/systemd/system
  user=
else
  containers=$config/containers
  unit_dir=$config/systemd/user
  user=--user
fi
quadlet_dir=$containers/systemd/healthdata-eu-catalogue

mkdir -p "$quadlet_dir" "$unit_dir" "$containers/registries.conf.d"
# The directory belongs to this project: drop units that no longer exist here.
rm -f "$quadlet_dir"/*.network "$quadlet_dir"/*.volume "$quadlet_dir"/*.build "$quadlet_dir"/*.container
render "$quadlet_dir"
cp "$repo/quadlet/healthdata-eu-catalogue.target" "$unit_dir/"
cp "$repo/quadlet/registries.conf" "$containers/registries.conf.d/healthdata-eu-catalogue.conf"
systemctl $user daemon-reload
echo "Installed the units in $quadlet_dir and $unit_dir,"
echo "and the base-image aliases in $containers/registries.conf.d/healthdata-eu-catalogue.conf."

if [ -n "$user" ]; then
  port_start=$(sysctl -n net.ipv4.ip_unprivileged_port_start 2>/dev/null || echo 0)
  if [ "$port_start" -gt 80 ]; then
    echo "warning: rootless Podman can't publish port 80 (net.ipv4.ip_unprivileged_port_start=$port_start)." >&2
    echo "         See the README: sudo sysctl net.ipv4.ip_unprivileged_port_start=80" >&2
  fi
fi

echo "Start the stack with: systemctl ${user:+$user }start healthdata-eu-catalogue.target"
