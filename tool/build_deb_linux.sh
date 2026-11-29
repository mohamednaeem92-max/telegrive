#!/usr/bin/env bash
#
# Packages a Telegrive Linux build as a Debian package for Linux Mint and
# Ubuntu:
#
#   tool/build_deb_linux.sh [x64|arm64]
#
# It takes the .tar.gz that tool/build_linux.sh writes to build/linux-release,
# so run that first. The package puts the app in /opt/telegrive, with a
# launcher in /usr/bin and a menu entry, and declares the system libraries the
# bundle expects: GTK 3, libsecret, AppIndicator and libmpv. Nothing else is
# needed, because the bundle already carries TDLib, Flutter's engine and the
# app's own code.
#
# Output: build/linux-release/telegrive_<version>_<arch>.deb
#         build/linux-release/SHA256SUMS-deb-<arch>.txt
#
# Run on the machine that will install it (or one like it): it needs only
# tar, dpkg-deb and coreutils, no Docker and no Flutter.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

case "${1:-x64}" in
  x64 | x86_64 | amd64) arch=x64 debarch=amd64 ;;
  arm64 | aarch64) arch=arm64 debarch=arm64 ;;
  *) echo "usage: $0 [x64|arm64]" >&2; exit 2 ;;
esac

version="$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)"
[ -n "$version" ] || { echo "cannot read version from pubspec.yaml" >&2; exit 1; }

out="build/linux-release"
tarball="$out/telegrive-$version-linux-$arch.tar.gz"
[ -f "$tarball" ] ||
  { echo "$tarball is missing: run tool/build_linux.sh $arch first" >&2; exit 1; }

command -v dpkg-deb > /dev/null ||
  { echo "dpkg-deb is missing: this script runs on Debian, Ubuntu or Mint" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# The archive holds the app's folder as telegrive/.
tar -C "$work" -xzf "$tarball"
bundle="$work/telegrive"
[ -x "$bundle/telegrive" ] ||
  { echo "$tarball does not hold a telegrive/ bundle" >&2; exit 1; }
[ -f "$bundle/lib/libtdjson.so" ] ||
  { echo "$tarball carries no lib/libtdjson.so: the build lost TDLib" >&2; exit 1; }

pkg="$work/pkg"
mkdir -p "$pkg/DEBIAN" \
         "$pkg/opt" \
         "$pkg/usr/bin" \
         "$pkg/usr/share/applications" \
         "$pkg/usr/share/icons/hicolor/512x512/apps" \
         "$pkg/usr/share/doc/telegrive"

cp -a "$bundle" "$pkg/opt/telegrive"

# The app finds its data/ and lib/ beside /proc/self/exe, which resolves
# through this link, so the launcher may live anywhere.
ln -s /opt/telegrive/telegrive "$pkg/usr/bin/telegrive"

# The same entry and icon name the AppImage uses, so a menu shows one app
# whichever way it was installed.
cat > "$pkg/usr/share/applications/dev.ragoose.telegrive.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Telegrive
Comment=Your files, kept in your own Telegram
Exec=telegrive
Icon=dev.ragoose.telegrive
Categories=Utility;FileTools;
Keywords=telegram;drive;files;backup;photos;
Terminal=false
StartupWMClass=telegrive
DESKTOP

cp assets/brand/mark.png \
  "$pkg/usr/share/icons/hicolor/512x512/apps/dev.ragoose.telegrive.png"
cp LICENSE "$pkg/usr/share/doc/telegrive/copyright"

maintainer="$(git config user.name 2> /dev/null || true)"
maintainer_email="$(git config user.email 2> /dev/null || true)"
[ -n "$maintainer" ] || maintainer="Telegrive (local build)"
[ -n "$maintainer_email" ] || maintainer_email="telegrive@localhost"

installed_kb="$(du -sk "$pkg/opt" | cut -f1)"

# libgtk-3-0 is libgtk-3-0t64 from Ubuntu 24.04 (Mint 22) on, and libmpv is
# libmpv2 there and libmpv1 on Mint 21, so each names both.
cat > "$pkg/DEBIAN/control" <<CONTROL
Package: telegrive
Version: $version
Architecture: $debarch
Maintainer: $maintainer <$maintainer_email>
Section: utils
Priority: optional
Installed-Size: $installed_kb
Depends: libgtk-3-0t64 | libgtk-3-0, libsecret-1-0, libayatana-appindicator3-1, libmpv2 | libmpv1
Recommends: gnome-keyring
Description: Your Telegram account as an unlimited drive
 Telegrive keeps your files in a private channel in your own Telegram
 account and gives you a simple file manager for them. There is no new
 account to make and no Telegrive server: you sign in with Telegram, and
 your files stay in Telegram.
CONTROL

cat > "$pkg/DEBIAN/postinst" <<'POSTINST'
#!/bin/sh
set -e
if command -v update-desktop-database > /dev/null; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache > /dev/null; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
exit 0
POSTINST

cat > "$pkg/DEBIAN/postrm" <<'POSTRM'
#!/bin/sh
set -e
if command -v update-desktop-database > /dev/null; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache > /dev/null; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
exit 0
POSTRM

chmod 755 "$pkg/DEBIAN/postinst" "$pkg/DEBIAN/postrm"

mkdir -p "$out"
deb="$out/telegrive_${version}_${debarch}.deb"
# --root-owner-group makes root own everything without needing fakeroot.
dpkg-deb --root-owner-group -Zxz --build "$pkg" "$deb" > /dev/null

(cd "$out" && sha256sum "telegrive_${version}_${debarch}.deb" > "SHA256SUMS-deb-$debarch.txt")

ls -l "$deb"
echo
echo "Install with:  sudo apt install ./$deb"
echo "Remove with:   sudo apt remove telegrive"
