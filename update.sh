#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

repo="accl-kaust/PhiTeX"
flake="flake.nix"

if [ $# -ge 1 ] && [ -n "$1" ]; then
  version="${1#v}"
else
  version="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest")"
  version="${version##*/tag/v}"
fi

if [ -z "$version" ]; then
  echo "could not determine version" >&2
  exit 1
fi

current="$(sed -n 's/^      version = "\(.*\)";$/\1/p' "$flake")"

if [ "$version" = "$current" ]; then
  echo "already at $version"
  exit 0
fi

echo "updating $current -> $version"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

hex_to_sri() {
  local hex="$1"
  if command -v xxd >/dev/null 2>&1; then
    printf 'sha256-%s\n' "$(printf '%s' "$hex" | xxd -r -p | base64)"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c 'import base64, sys; print("sha256-" + base64.b64encode(bytes.fromhex(sys.argv[1])).decode())' "$hex"
  else
    return 1
  fi
}

sed "s/^      version = \".*\";$/      version = \"$version\";/" "$flake" > "$tmp/flake.nix"

sums_url="https://github.com/$repo/releases/download/v$version/SHA256SUMS"
has_sums=false
if curl -fsSL -o "$tmp/SHA256SUMS" "$sums_url" 2>/dev/null; then
  has_sums=true
fi

for asset in $(sed -n 's/^ *asset = "\(.*\)";$/\1/p' "$flake"); do
  hash=""
  if [ "$has_sums" = true ]; then
    hex="$(awk -v f="$asset" '$2 == f || $2 == "*" f {print $1}' "$tmp/SHA256SUMS")"
    if [[ "$hex" =~ ^[0-9a-fA-F]{64}$ ]]; then
      hash="$(hex_to_sri "$hex" || true)"
    fi
  fi

  if [ -z "$hash" ]; then
    url="https://github.com/$repo/releases/download/v$version/$asset"
    echo "fetching $url"
    curl -fsSL -o "$tmp/$asset" "$url"
    hash="sha256-$(openssl dgst -sha256 -binary "$tmp/$asset" | base64)"
  fi

  echo "$asset $hash"
  sed "/asset = \"$asset\";/{n;s|hash = \".*\";|hash = \"$hash\";|;}" "$tmp/flake.nix" > "$tmp/flake.nix.new"
  mv "$tmp/flake.nix.new" "$tmp/flake.nix"
done

mv "$tmp/flake.nix" "$flake"
echo "updated to $version"
