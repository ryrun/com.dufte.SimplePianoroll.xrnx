#!/bin/sh
set -eu

workspace=$(mktemp -d)
trap 'rm -rf "$workspace"' EXIT
cp -R Makefile main.lua manifest.xml pianoroll thumbnail.png cover.png LICENSE "$workspace"
cd "$workspace"

target="$workspace/installed tool.xrnx"
cp manifest.xml manifest.before
make install TARGET_DIR="$target"
cp "$target/manifest.xml" first-install.xml
sleep 1
make install TARGET_DIR="$target"
diff -r pianoroll "$target/pianoroll"
cmp main.lua "$target/main.lua"
build_info='<BuildInfo>Dev · Installed: [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} UTC</BuildInfo>'
for installed_manifest in first-install.xml "$target/manifest.xml"; do
    grep -Eq "$build_info" "$installed_manifest"
    sed -E "s|$build_info|<BuildInfo>Dev</BuildInfo>|" "$installed_manifest" > normalized.xml
    cmp manifest.before normalized.xml
done
if cmp -s first-install.xml "$target/manifest.xml"; then
    echo "Reinstall did not update the build timestamp." >&2
    exit 1
fi
cmp manifest.xml manifest.before

make package
cmp manifest.xml manifest.before
version=$(sed -n 's|.*<Version>\(.*\)</Version>.*|\1|p' manifest.xml)
api=$(sed -n 's|.*<ApiVersion>\(.*\)</ApiVersion>.*|\1|p' manifest.xml)
archive="com.duftetools.SimplePianoroll_v${version}_api${api}.xrnx"
unzip -q "$archive" -d unpacked
diff -r -x .DS_Store pianoroll unpacked/pianoroll
for file in main.lua thumbnail.png cover.png LICENSE; do
    cmp "$file" "unpacked/$file"
done
grep -q '<BuildInfo>Stable</BuildInfo>' unpacked/manifest.xml
test ! -e unpacked/tests
make package-dev
unzip -p "${archive%.xrnx}_dev.xrnx" manifest.xml > dev-manifest.xml
cmp manifest.before dev-manifest.xml
cmp manifest.xml manifest.before
echo "Installation and XRNX packaging passed."
