#!/usr/bin/env bash
# Run ci.sh in an empty Ubuntu container, with podman or docker.
#   ENGINE_ARGS, RUN_ARGS  extra arguments for the engine and for `run`
#   EXTRA_CA               a CA bundle, for networks behind an inspecting proxy
#   UV_BIN                 use this uv instead of downloading one
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
engine="$(command -v podman || command -v docker)" || { echo "needs podman or docker" >&2; exit 2; }
# ci.sh wants a clean clone. Git is not in the image, so ask here, before the long part.
[ -z "$(GIT_CONFIG_GLOBAL=/dev/null git -C "$here" status --porcelain 2>/dev/null)" ] || { echo "commit first: ci.sh checks that the clone is clean" >&2; exit 2; }
args=(run --rm -e CI=true -v "$here:/src:ro")
for name in HTTPS_PROXY HTTP_PROXY NO_PROXY https_proxy http_proxy no_proxy; do
  [ -z "${!name:-}" ] || args+=(-e "$name=${!name}")
done
if [ -n "${EXTRA_CA:-}" ]; then
  args+=(-v "$EXTRA_CA:/extra-ca.crt:ro")
  for name in SSL_CERT_FILE CURL_CA_BUNDLE GIT_SSL_CAINFO NODE_EXTRA_CA_CERTS; do args+=(-e "$name=/extra-ca.crt"); done
fi
[ -z "${UV_BIN:-}" ] || args+=(-v "$UV_BIN:/usr/local/bin/uv:ro")
# The engine arguments must split, and the script in quotes runs inside the container.
# shellcheck disable=SC2086,SC2016
"$engine" ${ENGINE_ARGS:-} "${args[@]}" ${RUN_ARGS:-} docker.io/library/ubuntu:24.04 bash -c '
  for tool in git zsh curl python3 node; do command -v "$tool" >/dev/null || echo "not in the image: $tool"; done
  # apt reads none of the CA variables above, and some of the apt sources are https.
  [ ! -f /extra-ca.crt ] || echo "Acquire::https::CaInfo \"/extra-ca.crt\";" >/etc/apt/apt.conf.d/99extra-ca
  cp -R /src /root/cornerstone && bash /root/cornerstone/ci.sh'
