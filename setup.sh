#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Check the system palette module before building.

set -eu
cd "$(dirname "$0")"

if [ ! -f /usr/lib/qt6/qml/Caelestia/Palette/qmldir ]; then
    echo "Caelestia.Palette module is missing; install caelestia-palette>=1.0.1" >&2
    exit 1
fi

echo "Ready. Next: cmake -B build -DCMAKE_INSTALL_PREFIX=~/.local"
