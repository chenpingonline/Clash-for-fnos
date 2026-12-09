#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/fpk"
OUT="$ROOT/dist"
if [ -n "${CLASH_CI_UNSIGNED_DIR:-}" ]; then
  mkdir -p "$CLASH_CI_UNSIGNED_DIR"
  OUT="$(cd "$CLASH_CI_UNSIGNED_DIR" && pwd -P)"
  [ "$OUT" != "$ROOT/dist" ] || { echo "CI packages require a separate output directory" >&2; exit 1; }
fi
TARGET="${1:-}"
UPDATE_REPO="$(python3 "$ROOT/scripts/read-update-source.py" "$ROOT/update-source.json")"

usage() {
  echo "Usage: $0 <x86|arm|all>" >&2
  echo "  x86 -> fnOS x86 package, bundled linux/amd64 Mihomo" >&2
  echo "  arm -> fnOS ARM package, bundled linux/arm64 Mihomo" >&2
  echo "  all -> fnOS x86 + ARM package, no bundled Mihomo; downloads by runtime architecture" >&2
}

BUNDLE_CORE=true
case "$TARGET" in
  x86|amd64|x86_64)
    PLATFORM="x86"
    PACKAGE_ARCH="x86_64"
    CORE_SUBDIR=x86
    CORE_ASSET_GLOB='mihomo-linux-amd64-*.gz'
    ;;
  arm|arm64|aarch64)
    PLATFORM="arm"
    PACKAGE_ARCH="arm64"
    CORE_SUBDIR=arm
    CORE_ASSET_GLOB='mihomo-linux-arm64-*.gz'
    ;;
  all|universal)
    PLATFORM="all"
    PACKAGE_ARCH="all"
    BUNDLE_CORE=false
    CORE_SUBDIR=""
    CORE_ASSET_GLOB=""
    ;;
  *)
    usage
    exit 2
    ;;
esac

command -v fnpack >/dev/null || { echo "fnpack 1.3.3 or later is required" >&2; exit 1; }
GO_BIN="$(command -v go || true)"
[ -n "$GO_BIN" ] || { echo 'Missing Go compiler' >&2; exit 1; }
python3 "$ROOT/scripts/security-toolchains.py"
WORK="$(mktemp -d)"
# npm 11 resolves /var -> /private/var as a linked package; use one physical path.
WORK="$(cd "$WORK" && pwd -P)"
trap 'rm -rf "$WORK"' EXIT
SHARED="$WORK/shared"
"$ROOT/scripts/prepare-shared.sh" "$SHARED"
WEB="$SHARED/web"
CORE_DIR="$SHARED/resources/core/$CORE_SUBDIR"
CORE_ASSETS=()
if [ "$BUNDLE_CORE" = true ]; then
  for f in EXPECTED_ASSET.txt THIRD_PARTY_NOTICES.txt bundled-core.json; do
    [ -f "$CORE_DIR/$f" ] || { echo "Missing $CORE_DIR/$f" >&2; exit 1; }
  done
  shopt -s nullglob
  CORE_ASSETS=("$CORE_DIR"/$CORE_ASSET_GLOB)
  shopt -u nullglob
  [ "${#CORE_ASSETS[@]}" -eq 1 ] || { echo 'Expected one architecture-specific Mihomo asset' >&2; exit 1; }
fi
if [ "$BUNDLE_CORE" = true ]; then
  gzip -dc "${CORE_ASSETS[0]}" > "$WORK/mihomo"
  python3 "$ROOT/scripts/security-toolchains.py" "$WORK/mihomo"
fi
STAGE="$WORK/stage"
mkdir -p "$OUT" "$STAGE"
VITE_APP_BASE=/app/clash-for-fnos/ npm --prefix "$WEB" run build

# Stage common source. Only this staged copy is modified.
cp -a "$SRC/." "$STAGE/"
"$ROOT/scripts/sync-version.sh" "$STAGE"
rm -rf "$STAGE/app/server"
mkdir -p "$STAGE/app/server/public"
cp -a "$WEB/dist/." "$STAGE/app/server/public/"
mkdir -p "$STAGE/app/geodata" "$STAGE/app/licenses" "$STAGE/app/core"
cp -a "$SHARED/assets/geodata/." "$STAGE/app/geodata/"
cp -a "$SHARED/assets/licenses/." "$STAGE/app/licenses/"
cp "$SHARED/assets/licenses/Mihomo-LICENSE-GPL-3.txt" "$STAGE/app/core/"
python3 - "$ROOT/upstream.lock" "$STAGE/app/build-info.json" "$WEB/dist" "$STAGE/manifest" "$UPDATE_REPO" <<'PYTHON'
import hashlib, json, sys
from pathlib import Path
info=json.loads(Path(sys.argv[1]).read_text())
public=Path(sys.argv[3])
version=next(line.split('=',1)[1].strip() for line in Path(sys.argv[4]).read_text().splitlines() if line.startswith('version'))
info=dict(upstream=info, packageVersion=version, updateRepository=sys.argv[5], frontend={str(p.relative_to(public)):hashlib.sha256(p.read_bytes()).hexdigest() for p in public.rglob('*') if p.is_file()})
Path(sys.argv[2]).write_text(json.dumps(info, indent=2)+'\n')
PYTHON

# Select one architecture-specific Core, or mark the all package for online delivery.
rm -f "$STAGE/app/core"/mihomo-linux-*.gz \
      "$STAGE/app/core/EXPECTED_ASSET.txt" \
      "$STAGE/app/core/THIRD_PARTY_NOTICES.txt" \
      "$STAGE/app/core/bundled-core.json" \
      "$STAGE/app/core/online-core.json"
if [ "$BUNDLE_CORE" = true ]; then
  cp "$CORE_DIR/EXPECTED_ASSET.txt" "$STAGE/app/core/"
  cp "$CORE_DIR/THIRD_PARTY_NOTICES.txt" "$STAGE/app/core/"
  cp "$CORE_DIR/bundled-core.json" "$STAGE/app/core/"
  cp "${CORE_ASSETS[0]}" "$STAGE/app/core/"
else
  printf '%s\n' '{"mode":"online","source":"MetaCubeX/mihomo GitHub Releases"}' > "$STAGE/app/core/online-core.json"
fi

# Patch architecture only in the staged manifest.
sed -E "s/^platform[[:space:]]*=.*/platform        = ${PLATFORM}/" "$STAGE/manifest" > "$WORK/manifest"
cp "$WORK/manifest" "$STAGE/manifest"

VERSION="$(awk -F= '/^version[[:space:]]*=/{gsub(/[[:space:]]/,"",$2);print $2;exit}' "$STAGE/manifest")"
[ -n "$VERSION" ] || { echo "manifest version missing" >&2; exit 1; }

# The Go gateway is the public fnOS service. Architecture packages contain one
# matching binary; the universal package contains both and selects at runtime.
mkdir -p "$STAGE/app/server/bin"
build_go_web() {
  local goarch="$1" suffix="$2"
  (
    cd "$SHARED/backend"
    CGO_ENABLED=0 GOOS=linux GOARCH="$goarch" "$GO_BIN" build \
      -trimpath -ldflags "-s -w -X main.version=$VERSION -X github.com/chenpingonline/Clash-Manager/backend/internal/appupdate.Repository=$UPDATE_REPO" \
      -o "$STAGE/app/server/bin/clash-for-fnos-web-$suffix" \
      ./cmd/clash-for-fnos-web
    CGO_ENABLED=0 GOOS=linux GOARCH="$goarch" "$GO_BIN" build \
      -trimpath -ldflags "-s -w -X main.version=$VERSION -X github.com/chenpingonline/Clash-Manager/backend/internal/appupdate.Repository=$UPDATE_REPO" \
      -o "$STAGE/app/server/bin/clash-for-fnos-helper-$suffix" \
      ./cmd/clash-for-fnos-helper
  )
}
# Bundle the local subscription converter. It binds to loopback only and is
# started on demand when an imported subscription is not already a Clash config.
SUBCONVERTER_VERSION=0.9.0
stage_subconverter() {
  local goarch="$1" suffix="$2" asset extract
  asset="subconverter_linux64.tar.gz"
  if [ "$goarch" = arm64 ]; then asset="subconverter_linuxarm64.tar.gz"; fi
  extract="$WORK/subconverter-$goarch"
  mkdir -p "$extract" "$STAGE/app/subconverter"
  curl -fsSL --retry 3 -m 300 \
    "https://github.com/tindy2013/subconverter/releases/download/v${SUBCONVERTER_VERSION}/${asset}" \
    -o "$WORK/$asset"
  tar -xzf "$WORK/$asset" -C "$extract" --strip-components=1
  # Rules are architecture independent, stage them once.
  if [ ! -d "$STAGE/app/subconverter/rules" ]; then
    cp -a "$extract/rules" "$STAGE/app/subconverter/rules"
  fi
  install -m 0755 "$extract/subconverter" "$STAGE/app/subconverter/subconverter-$suffix"
}

case "$PACKAGE_ARCH" in
  x86_64)
    build_go_web amd64 x86_64
    stage_subconverter amd64 x86_64
    ;;
  arm64)
    build_go_web arm64 arm64
    stage_subconverter arm64 arm64
    ;;
  all)
    build_go_web amd64 x86_64
    build_go_web arm64 arm64
    stage_subconverter amd64 x86_64
    stage_subconverter arm64 arm64
    ;;
esac
chmod 755 "$STAGE/app/server/bin/"* "$STAGE/cmd/"*
pack_args=(--directory "$STAGE")
if [ -n "${CLASH_CI_UNSIGNED_DIR:-}" ]; then
  pack_args+=(--nosign)
fi
(cd "$WORK" && fnpack build "${pack_args[@]}")
PACKAGE="$WORK/clash-for-fnos.fpk"
test -s "$PACKAGE"
if [ -z "${CLASH_CI_UNSIGNED_DIR:-}" ]; then
  python3 "$ROOT/scripts/fpk_signature.py" "$PACKAGE"
fi

NAME="Clash for fnos_${VERSION}_${PACKAGE_ARCH}.fpk"
mv "$PACKAGE" "$OUT/$NAME"
(cd "$OUT" && sha256sum "$NAME" > "$NAME.sha256")
echo "$OUT/$NAME"
