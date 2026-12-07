#!/bin/bash
set -e
cd "$(dirname "$0")"
[ -n "$1" ] || { echo "usage: ./build_chip.sh <run_tag> [extra librelane flags]"; exit 1; }
RTL=../rtl
mkdir -p build
sv2v  $RTL/kv_block_ram.sv \
    $RTL/kv_mem_interface.sv \
    $RTL/kvp_pkg.sv \
    > build/design.v

tag="$1"; shift
nix-shell ~/librelane/shell.nix --run "librelane --run-tag '$tag' $* config.json"