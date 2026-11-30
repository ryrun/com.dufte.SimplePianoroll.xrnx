#!/bin/sh
set -eu

workspace=$(mktemp -d)
trap 'rm -rf "$workspace"' EXIT
cp -R Makefile main.lua manifest.xml pianoroll thumbnail.png cover.png LICENSE "$workspace"
cd "$workspace"

target="$workspace/installed tool.xrnx"
make install TARGET_DIR="$target"
make install TARGET_DIR="$target"
diff -r pianoroll "$target/pianoroll"
cmp main.lua "$target/main.lua"
cmp manifest.xml "$target/manifest.xml"

cp manifest.xml manifest.before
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
echo "Installation and XRNX packaging passed."
