#!/bin/sh
# Offline regression for the AppImage lock, staging and desktop/CLI entry points.
set -eu

if [ "${1:-}" = stage ]; then
	shift
	. "$TOP/debian/lib.sh"
	appimage_stage_tools "$1" "$2" "$3" "$4"
	if [ "$3" = build ]; then
		test -z "$LINUXDEPLOY"
		test -z "${APPIMAGE_TOOL_STAGE:-}"
		exit
	fi
	appimage_verify_tool_stage
	case "${5:-}" in
		tamper)
			chmod u+w "$APPIMAGETOOL"
			printf 'changed\n' >> "$APPIMAGETOOL"
			appimage_pack_with_tool "$TOP" "$TOP/refused.AppImage" "$1" fake
			;;
		linuxdeploy)
			appimage_run_linuxdeploy --plugin=qt
			;;
		*)
			cat "$APPIMAGE_TOOL_STAGE/build-tools.tsv"
			;;
	esac
	exit
fi

source_top=$(cd "$(dirname "$0")/.." && pwd)
worker="$source_top/debian/test-appimage-tools.sh"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' 0
TOP="$tmp/repo"
FIXTURE_FILES="$tmp/assets"
DOWNLOAD_LOG="$tmp/downloads"
EXEC_LOG="$tmp/executions"
APPIMAGE_TOOLS_DIR="$tmp/cache"
APPIMAGE_TOOL_ARCH=x86_64
QT_VERSION=6.12.0
export TOP FIXTURE_FILES DOWNLOAD_LOG EXEC_LOG APPIMAGE_TOOLS_DIR APPIMAGE_TOOL_ARCH QT_VERSION
mkdir -p "$TOP/debian" "$TOP/src" "$FIXTURE_FILES" "$tmp/bin"
cp "$source_top"/create-appimage*.sh "$TOP/"
cp "$source_top"/debian/lib.sh "$source_top"/debian/changelog "$source_top"/debian/qt-resolve.sh \
	"$source_top"/debian/chroot-lib.sh "$source_top"/debian/sync-appimages.sh "$TOP/debian/"
printf 'exit 99\n' > "$TOP/debian/fetch-vendor-deps.sh"
printf 'project(rpi-imager)\n' > "$TOP/src/CMakeLists.txt"

cat > "$tmp/bin/curl" <<'EOF'
#!/bin/sh
set -eu
test "${NO_DOWNLOAD:-0}" = 0 || exit 99
while [ "$1" != -o ]; do shift; done
dest=$2
shift 3
asset=${1##*/}
printf '%s\n' "$asset" >> "$DOWNLOAD_LOG"
case "${BAD_ASSET:-}" in
	"$asset") printf corrupt > "$dest"; exit 0 ;;
esac
cp "$FIXTURE_FILES/$asset" "$dest"
EOF
cat > "$tmp/bin/cmake" <<'EOF'
#!/bin/sh
for arg in "$@"; do
	case "$arg" in
		-DSBOM_ARTEFACT=*) exit 0 ;;
	esac
done
exit 99
EOF
chmod +x "$tmp/bin/curl" "$tmp/bin/cmake"
export PATH="$tmp/bin:$PATH"

cat > "$tmp/fake-tool" <<'EOF'
#!/bin/sh
set -eu
case "$0" in
	*/linuxdeploy*) printf '%s\n' linuxdeploy >> "$EXEC_LOG"; exit 0 ;;
esac
test "$1" = --runtime-file
test "$(cat "$2")" = "$ARCH"
shift 2
printf '%s\n' "$ARCH $*" >> "$EXEC_LOG"
for output do :; done
printf 'inert fixture\n' > "$output"
EOF

lock="$TOP/debian/appimage-tools.lock"
: > "$lock"
for arch in x86_64 aarch64 armhf; do
	printf '%s\n' "$arch" > "$FIXTURE_FILES/runtime-$arch"
	cp "$tmp/fake-tool" "$FIXTURE_FILES/appimagetool-$arch.AppImage"
done
cp "$tmp/fake-tool" "$FIXTURE_FILES/linuxdeploy-x86_64.AppImage"
cp "$tmp/fake-tool" "$FIXTURE_FILES/linuxdeploy-plugin-qt-x86_64.AppImage"
for asset in "$FIXTURE_FILES"/*; do
	digest=$(sha256sum < "$asset")
	name=${asset##*/}
	printf '%s\t%s\tfixture\thttps://fixture.invalid/%s\n' "${digest%% *}" "$name" "$name" >> "$lock"
done

expect_failure() {
	expected=$1
	shift
	if "$@" > "$tmp/failure.log" 2>&1; then
		echo "Expected failure: $*" >&2
		exit 1
	fi
	grep -Fq "$expected" "$tmp/failure.log" || { cat "$tmp/failure.log" >&2; exit 1; }
}

cd "$TOP"
NO_DOWNLOAD=1 sh "$worker" stage armhf x86_64 build desktop
test ! -e "$APPIMAGE_TOOLS_DIR"

# Two builders share a cold cache; each produces the same verified receipt.
sh "$worker" stage aarch64 x86_64 pack desktop > "$tmp/builder-a.log" &
first=$!
sh "$worker" stage aarch64 x86_64 pack desktop > "$tmp/builder-b.log"
wait "$first"
sed -n '/^#/p; /fixture.invalid/p' "$tmp/builder-a.log" > "$tmp/builder-a.tsv"
sed -n '/^#/p; /fixture.invalid/p' "$tmp/builder-b.log" > "$tmp/builder-b.tsv"
cmp "$tmp/builder-a.tsv" "$tmp/builder-b.tsv"
NO_DOWNLOAD=1 sh "$worker" stage aarch64 x86_64 pack cli > "$tmp/offline.tsv"
cmp "$tmp/builder-a.tsv" "$tmp/offline.tsv"

runtime_digest=$(awk '$2 == "runtime-aarch64" { print $1 }' "$lock")
runtime_path="$APPIMAGE_TOOLS_DIR/$runtime_digest/runtime-aarch64"
printf 'invalid cache\n' > "$runtime_path"
expect_failure "SHA-256 mismatch for runtime-aarch64" sh "$worker" stage aarch64 x86_64 pack desktop
rm "$runtime_path"
ln -s "$FIXTURE_FILES/runtime-aarch64" "$runtime_path"
expect_failure "expected a regular cache file" sh "$worker" stage aarch64 x86_64 pack desktop
rm "$runtime_path" "$FIXTURE_FILES/runtime-aarch64"
expect_failure "runtime-aarch64" sh "$worker" stage aarch64 x86_64 pack desktop
BAD_ASSET=runtime-x86_64 expect_failure "SHA-256 mismatch for runtime-x86_64" \
	sh "$worker" stage x86_64 x86_64 all desktop
native_digest=$(awk '$2 == "runtime-x86_64" { print $1 }' "$lock")
test ! -e "$APPIMAGE_TOOLS_DIR/$native_digest/runtime-x86_64"
expect_failure "appimagetool-x86_64.AppImage" sh "$worker" stage armhf x86_64 pack cli tamper
test ! -e "$EXEC_LOG"

cat > "$tmp/bin/linuxdeploy-plugin-extra" <<'EOF'
#!/bin/sh
exit 99
EOF
chmod +x "$tmp/bin/linuxdeploy-plugin-extra"
expect_failure "unexpected linuxdeploy plugin" sh "$worker" stage x86_64 x86_64 all desktop linuxdeploy
test ! -e "$EXEC_LOG"
rm "$tmp/bin/linuxdeploy-plugin-extra"
sh "$worker" stage x86_64 x86_64 all desktop linuxdeploy
grep -qx linuxdeploy "$EXEC_LOG"

prepare_appdir() {
	dir=$1
	desktop=$2
	mkdir -p "$dir/usr/bin" "$dir/usr/share/applications" \
		"$dir/usr/share/icons/hicolor/scalable/apps" "$dir/usr/share/metainfo" "$3/sbom"
	printf 'Icon=fixture\n' > "$dir/usr/share/applications/$desktop.desktop"
	: > "$dir/usr/share/icons/hicolor/scalable/apps/fixture.svg"
	: > "$3/sbom/bundled.tsv"
}
prepare_appdir AppDir-x86_64 com.raspberrypi.rpi-imager build-x86_64
prepare_appdir AppDir-cli-x86_64 com.raspberrypi.rpi-imager-cli build-cli-x86_64
prepare_appdir AppDir-cli-armhf com.raspberrypi.rpi-imager-cli build-cli-armhf
printf '<release version="26.12.28091347"/>\n' > \
	AppDir-x86_64/usr/share/metainfo/com.raspberrypi.rpi-imager.metainfo.xml
RPI_IMAGER_APPIMAGE_SIGN_KEY=fixture RPI_IMAGER_TRUSTED_APPIMAGE_KEY_FINGERPRINTS=fixture \
	NO_DOWNLOAD=1 sh ./create-appimage.sh --arch=x86_64 --packaging=pack
NO_DOWNLOAD=1 sh ./create-appimage-cli.sh --arch=armhf --packaging=pack
NO_DOWNLOAD=1 sh ./create-appimage-cli.sh --arch=x86_64 --packaging=pack
grep -q '^x86_64 --sign --sign-key fixture --no-appstream ' "$EXEC_LOG"
grep -q '^armhf ' "$EXEC_LOG"
test "$(grep -c 'fixture.invalid' TrustDome_Imager-*-desktop-x86_64.AppImage.build-tools.tsv)" -eq 2
grep -q 'runtime-armhf' imager-cli_*_armhf.AppImage.build-tools.tsv
test -z "$(find "$APPIMAGE_TOOLS_DIR" -maxdepth 1 -name '.stage.*' -print)"

APPIMAGE_ROOT="$tmp/release-cache" sh ./debian/sync-appimages.sh amd64
for receipt in TrustDome_Imager-*-desktop-x86_64.AppImage.build-tools.tsv imager-cli_*_amd64.AppImage.build-tools.tsv; do
	cmp "$receipt" "$tmp/release-cache/amd64/$receipt"
done
echo "AppImage tool lock tests passed."
