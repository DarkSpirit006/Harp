#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "Usage: $0 <flutter-linux-bundle> [output-directory]" >&2
  exit 2
fi

bundle_dir=$(realpath "$1")
out_dir=${2:-artifacts}
version=${HARP_UI_PREVIEW_VERSION:-0.1.0}

if [[ ! $version =~ ^[0-9][A-Za-z0-9.+~-]*$ ]]; then
  echo "Invalid Debian package version" >&2
  exit 2
fi
for entry in local_media_downloader lib data; do
  if [[ ! -e "$bundle_dir/$entry" ]]; then
    echo "Missing Flutter bundle component: $entry" >&2
    exit 1
  fi
done

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/../.." && pwd)
mkdir -p "$out_dir"
out_dir=$(realpath "$out_dir")
package_root=$(mktemp -d)
trap 'rm -rf "$package_root"' EXIT

install -d "$package_root/DEBIAN" \
  "$package_root/opt/harp-ui-preview" \
  "$package_root/usr/share/applications" \
  "$package_root/usr/share/doc/harp-ui-preview"
cp -a "$bundle_dir/." "$package_root/opt/harp-ui-preview/"
install -m 0644 "$script_dir/control" "$package_root/DEBIAN/control"
sed -i "s/^Version: .*/Version: $version/" "$package_root/DEBIAN/control"
install -m 0644 "$script_dir/harp-ui-preview.desktop" \
  "$package_root/usr/share/applications/harp-ui-preview.desktop"
install -m 0644 "$repo_root/packaging/linux/README-UI-PREVIEW.md" \
  "$package_root/usr/share/doc/harp-ui-preview/README"
install -m 0644 "$repo_root/THIRD_PARTY_NOTICES.md" \
  "$package_root/usr/share/doc/harp-ui-preview/THIRD_PARTY_NOTICES.md"

package="$out_dir/harp-ui-preview_${version}_amd64.deb"
dpkg-deb --build --root-owner-group "$package_root" "$package" >/dev/null
echo "$package"
