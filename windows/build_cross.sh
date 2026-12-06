#!/bin/bash
# Cross-compile native Windows VoxTap.exe (x86_64) using Zig on macOS/Linux.
set -e
cd "$(dirname "$0")"
ZIG="${ZIG:-$(command -v zig || echo /tmp/zig-win-cross/zig)}"
if [ ! -x "$ZIG" ]; then
    echo "Zig not found. Install zig or set ZIG=/path/to/zig" >&2
    exit 1
fi
python3 make_ico.py AppIcon.ico /tmp/voxtap_win.res
"$ZIG" c++ -std=c++17 -Os -s -target x86_64-windows-gnu \
    -DUNICODE -D_UNICODE -Wl,--subsystem,windows \
    main.cpp /tmp/voxtap_win.res -o VoxTap.exe \
    -luser32 -lgdi32 -lshell32 -lole32 -loleaut32 -luuid \
    -lwinhttp -lwinmm -ldwmapi -lcomctl32 -ladvapi32
rm -f /tmp/voxtap_win.res
echo "Built $(pwd)/VoxTap.exe ($(wc -c < VoxTap.exe | tr -d ' ') bytes)"
