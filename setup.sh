#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# One-time setup: make this directory a git repo and add the palette submodule.

set -eu
cd "$(dirname "$0")"

if [ -f extern/caelestia-palette/qmldir ]; then
    echo "extern/caelestia-palette already present"
    exit 0
fi

git init
git submodule add https://github.com/ashuuya/caelestia-palette.git extern/caelestia-palette
echo "Ready. Next: cmake -B build -DCMAKE_INSTALL_PREFIX=~/.local"
