#!/usr/bin/env bash
# Run ci.sh in an empty Ubuntu container, with podman or docker, as a normal user with sudo.
#   ENGINE_ARGS, RUN_ARGS  extra arguments for the engine and for `run`
#   EXTRA_CA               a CA bundle, for networks behind an inspecting proxy
#   SERVER=1               a machine with no desktop; by default it has one, so the desktop apps install
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
engine="$(command -v podman || command -v docker)" || { echo "needs podman or docker" >&2; exit 2; }
# ci.sh wants a clean clone. Git is not in the image, so ask here, before the long part.
[ -z "$(GIT_CONFIG_GLOBAL=/dev/null git -C "$here" status --porcelain 2>/dev/null)" ] || { echo "commit first: ci.sh checks that the clone is clean" >&2; exit 2; }
# A clone of what is committed: the .git of a worktree points outside its folder, which the
# container does not see.
src="$(mktemp -d)"
trap 'rm -rf "$src"' EXIT
GIT_CONFIG_GLOBAL=/dev/null git clone -q --no-local "$here" "$src/cornerstone"
args=(run --rm -e CI=true -e "SERVER=${SERVER:-}" -v "$src/cornerstone:/src:ro")
for name in HTTPS_PROXY HTTP_PROXY NO_PROXY https_proxy http_proxy no_proxy; do
  [ -z "${!name:-}" ] || args+=(-e "$name=${!name}")
done
if [ -n "${EXTRA_CA:-}" ]; then
  args+=(-v "$EXTRA_CA:/extra-ca.crt:ro")
  for name in SSL_CERT_FILE CURL_CA_BUNDLE GIT_SSL_CAINFO NODE_EXTRA_CA_CERTS; do args+=(-e "$name=/extra-ca.crt"); done
fi
# The engine arguments must split, and the script in quotes runs inside the container.
# shellcheck disable=SC2086,SC2016
"$engine" ${ENGINE_ARGS:-} "${args[@]}" ${RUN_ARGS:-} docker.io/library/ubuntu:24.04 bash -c '
  for tool in sudo git zsh curl python3 node; do command -v "$tool" >/dev/null || echo "not in the image: $tool"; done
  # apt reads none of the CA variables above, and some of the apt sources are https.
  [ ! -f /extra-ca.crt ] || echo "Acquire::https::CaInfo \"/extra-ca.crt\";" >/etc/apt/apt.conf.d/99extra-ca
  # What a person has on a new machine before they can clone: sudo and git.
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq >/dev/null && apt-get install -y -qq sudo git ca-certificates >/dev/null
  useradd -m -s /bin/bash dev && echo "dev ALL=(ALL) NOPASSWD:ALL" >/etc/sudoers.d/dev
  # What a desktop leaves for a login screen to offer: init.sh takes it to mean there is one.
  [ -n "$SERVER" ] || { mkdir -p /usr/share/xsessions && printf "[Desktop Entry]\nType=Application\nName=probe\nExec=true\n" >/usr/share/xsessions/probe.desktop; }
  cp -R /src /home/dev/cornerstone && chown -R dev:dev /home/dev/cornerstone
  su dev -c "bash /home/dev/cornerstone/ci.sh"'
