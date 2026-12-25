#!/bin/sh
# Сборка: sh tools/build.sh -> out/KRINTEGRITY-<версия>.zip (готовый файл не перезаписывает)
set -eu
cd "$(dirname "$0")/.."
v=$(sed -n 's/^version=//p' module/module.prop)
mkdir -p out; o=$PWD/out/KRINTEGRITY-$v.zip
[ ! -e "$o" ] || { echo "уже есть: $o" >&2; exit 1; }
(cd module && find . -type f | LC_ALL=C sort | zip -qX "$o" -@)
echo "$o"
