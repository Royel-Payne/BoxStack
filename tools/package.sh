#!/bin/sh
# Builds dist/BoxStack-<version>.zip with the BoxStack folder inside, ready to unzip into Interface/AddOns.
set -e
cd "$(dirname "$0")/.."
version=$(sed -n 's/^## Version: *//p' BoxStack/BoxStack.toc | tr -d '\r')
mkdir -p dist
rm -f "dist/BoxStack-$version.zip"
zip -qr "dist/BoxStack-$version.zip" BoxStack -x '*.DS_Store'
echo "dist/BoxStack-$version.zip"
