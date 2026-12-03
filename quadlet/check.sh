#!/bin/sh
# Checks the Quadlet units with Podman's own generator (quadlet -dryrun): syntax, unsupported keys and
# references between units. Run it after changing a unit; it doesn't start anything.
#
# Uses the local generator when there is one, otherwise the generator in a Podman container (run with
# podman or docker). PODMAN_IMAGE picks that image; the default is the oldest supported Podman.
#
#   quadlet/check.sh
#   PODMAN_IMAGE=quay.io/podman/stable:latest quadlet/check.sh
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd -P)
image=${PODMAN_IMAGE:-quay.io/podman/stable:v5.2}
generator=/usr/libexec/podman/quadlet

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/units"
# The generator doesn't look at the paths, so any valid one does (the real one may contain spaces).
REPO_DIR=/srv/healthdata-eu-catalogue-poc sh "$repo/quadlet/install.sh" --render "$tmp/units"

if [ -z "${PODMAN_IMAGE:-}" ] && [ -x "$generator" ]; then
  QUADLET_UNIT_DIRS="$tmp/units" "$generator" -dryrun -user > "$tmp/out" 2> "$tmp/err" || status=$?
else
  engine=$(command -v podman || command -v docker || true)
  [ -n "$engine" ] || { echo "error: needs $generator, podman or docker" >&2; exit 1; }
  units=$tmp/units
  # Git Bash on Windows: give docker a Windows path and keep MSYS from rewriting the container path.
  command -v cygpath > /dev/null && units=$(cygpath -m "$units")
  MSYS_NO_PATHCONV=1 "$engine" run --rm -v "$units:/units:ro,z" -e QUADLET_UNIT_DIRS=/units "$image" \
    "$generator" -dryrun -user > "$tmp/out" 2> "$tmp/err" || status=$?
fi

# Base images in the builds' Dockerfiles must be fully qualified or have an alias in registries.conf:
# a build run by systemd can't answer Podman's short-name prompt.
unaliased=
for build in "$repo"/quadlet/*.build; do
  context=$(sed -n 's|^SetWorkingDirectory=@REPO_DIR@/||p' "$build" | tr -d '\r')
  dockerfile=$repo/$context/Dockerfile
  if [ ! -f "$dockerfile" ]; then
    unaliased="$unaliased $context/Dockerfile(missing)"
    continue
  fi
  tr -d '\r' < "$dockerfile" | awk '
    # ARG defaults, so that FROM ${BASE} can be checked too.
    toupper($1) == "ARG" && split($2, kv, "=") == 2 { args[kv[1]] = kv[2] }
    toupper($1) == "FROM" {
      image = ""
      for (i = 2; i <= NF; i++) {
        if (image == "" && $i !~ /^--/) image = $i
        if (toupper($i) == "AS" && i < NF) stages[tolower($(i + 1))] = 1
      }
      for (a in args) {
        while ((p = index(image, "${" a "}")) > 0) image = substr(image, 1, p - 1) args[a] substr(image, p + length(a) + 3)
      }
      images[++n] = tolower(image)
    }
    END { for (i = 1; i <= n; i++) if (!(images[i] in stages) && images[i] != "scratch") print images[i] }' > "$tmp/images"
  while read -r image; do
    case "$image" in
      *'$'*) unaliased="$unaliased $context:$image(unresolved-ARG)"; continue ;;
      */*) case "${image%%/*}" in *.*|*:*|localhost) continue ;; esac ;;  # has a registry
    esac
    name=${image%%[:@]*}
    grep -q "^\"$name\" = " "$repo/quadlet/registries.conf" || unaliased="$unaliased $context:$name"
  done < "$tmp/images"
done
if [ -n "$unaliased" ]; then
  echo "FAILED: short image names without an alias in quadlet/registries.conf:$unaliased" >&2
  exit 1
fi

# Quadlet passes [Unit], [Service] and [Install] through to systemd unchecked, and systemd only logs a
# warning for an unknown key: a typo in TimeoutStartSec= silently means a 90 s build timeout. So those
# sections may only use the keys below; add one here when a unit needs it.
systemd_keys='Description|PartOf|Requires|Wants|After|Type|RemainAfterExit|Restart|RestartSec|TimeoutStartSec|EnvironmentFile|WantedBy'
unknown=$(for f in "$repo"/quadlet/*.network "$repo"/quadlet/*.volume "$repo"/quadlet/*.build "$repo"/quadlet/*.container; do
  tr -d '\r' < "$f" | awk -v file="${f##*/}" -v keys="^($systemd_keys)=" '
    /^\[/ { passthrough = ($0 == "[Unit]" || $0 == "[Service]" || $0 == "[Install]"); next }
    passthrough && /^[A-Za-z]/ && $0 !~ keys { print file ": " $0 }'
done)
if [ -n "$unknown" ]; then
  echo "$unknown" >&2
  echo "FAILED: systemd keys missing from check.sh's list (a typo? otherwise add them to systemd_keys)" >&2
  exit 1
fi

expected=$(ls "$tmp/units" | wc -l)
generated=$(grep -c '^---.*---$' "$tmp/out" || true)
problems=$(grep -iE 'error|unsupported|invalid|warning|converting' "$tmp/err" || true)

if [ "${status:-0}" -ne 0 ] || [ -n "$problems" ] || [ "$generated" -ne "$expected" ]; then
  cat "$tmp/err" >&2
  echo "FAILED: generator exit ${status:-0}, $generated of $expected units generated" >&2
  exit 1
fi
echo "OK: $generated units generated"
