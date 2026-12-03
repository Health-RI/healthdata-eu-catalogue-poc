#!/bin/sh
# Installs the Quadlet units in this directory for the current user (rootless), or system-wide when run
# as root, and reloads systemd so it generates the services. Run it again after changing a unit here;
# changes to config/ and .env only need a restart of the service concerned.
#
# Quadlet needs absolute paths for build contexts, bind mounts and the .env file, so the units use
# @REPO_DIR@, which is replaced here with this repository's absolute path.
#
#   quadlet/install.sh                install and reload systemd
#   quadlet/install.sh --uninstall    remove what install.sh installed (stop the stack first)
#   quadlet/install.sh --render DIR   only write the rendered units to DIR (used by check.sh); the
#                                     REPO_DIR variable overrides the path written into them
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd -P)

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
aliases=$containers/registries.conf.d/healthdata-eu-catalogue.conf

if [ "${1:-}" = "--uninstall" ]; then
  rm -rf "$quadlet_dir"
  rm -f "$unit_dir/healthdata-eu-catalogue.target" "$aliases"
  systemctl $user daemon-reload
  echo "Removed the units. Images and volumes (data) are kept: see podman image ls / podman volume ls."
  exit 0
fi

if [ "${1:-}" = "--render" ]; then
  repo_dir=${REPO_DIR:-$repo}
else
  repo_dir=$repo
fi
# Only characters that are safe as is in a systemd unit and in the sed replacement below.
case "$repo_dir" in
  *[!A-Za-z0-9._/+@-]*)
    echo "error: the repository path '$repo_dir' contains a space or another character systemd units" >&2
    echo "       can't take as is (allowed: letters, digits and . _ / + @ -). Clone it somewhere else," >&2
    echo "       for example ~/healthdata-eu-catalogue-poc." >&2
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

# Preconditions: each of these would otherwise only show up later, as a failed start.
if [ ! -f "$repo/.env" ]; then
  echo "error: $repo/.env is missing. Create it first: cp .env.example .env" >&2
  exit 1
fi
for build in "$repo"/quadlet/*.build; do
  context=$(sed -n 's|^SetWorkingDirectory=@REPO_DIR@/||p' "$build")
  if [ ! -f "$repo/$context/Dockerfile" ]; then
    echo "error: $context/Dockerfile is missing. Fetch the submodules: git submodule update --init" >&2
    exit 1
  fi
done
version=$(podman version --format '{{.Client.Version}}' 2>/dev/null || true)
case "$version" in
  '') echo "error: podman not found." >&2; exit 1 ;;
  [0-4].*|5.[01].*)
    echo "error: Podman $version is too old: the units need Podman 5.2 or later (.build units)." >&2
    exit 1 ;;
esac

mkdir -p "$quadlet_dir" "$unit_dir" "$containers/registries.conf.d"
# The directory belongs to this project: drop units that no longer exist here.
rm -f "$quadlet_dir"/*.network "$quadlet_dir"/*.volume "$quadlet_dir"/*.build "$quadlet_dir"/*.container
render "$quadlet_dir"
cp "$repo/quadlet/healthdata-eu-catalogue.target" "$unit_dir/"
cp "$repo/quadlet/registries.conf" "$aliases"
systemctl $user daemon-reload
echo "Installed the units in $quadlet_dir and $unit_dir,"
echo "and the base-image aliases in $aliases."

# systemd has no defaults for empty values: warn about keys .env.example fills in that .env leaves empty
# (a .env made from an older .env.example).
for key in $(sed -n 's/^\([A-Z_][A-Z0-9_]*\)=..*/\1/p' "$repo/.env.example"); do
  if ! grep -q "^$key=." "$repo/.env"; then
    echo "warning: $key is empty or missing in .env; .env.example sets it." >&2
  fi
done

if [ -n "$user" ]; then
  port_start=$(cat /proc/sys/net/ipv4/ip_unprivileged_port_start 2>/dev/null || echo 0)
  if [ "$port_start" -gt 80 ]; then
    echo "warning: rootless Podman can't publish port 80 (net.ipv4.ip_unprivileged_port_start=$port_start)." >&2
    echo "         See the README: net.ipv4.ip_unprivileged_port_start=80 in /etc/sysctl.d/" >&2
  fi
fi

echo "Start the stack with: systemctl ${user:+$user }start healthdata-eu-catalogue.target"
