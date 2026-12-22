#!/bin/sh
# Every pinned digest, against the SHA-256.txt Kitware publishes beside the assets. The cases
# provision the runner's own CMake only, which leaves the other rows asserted by nothing.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
table="$root/lib/cmake.lua"

version=$(sed -n 's/^local VERSION = "\([^"]*\)"$/\1/p' "$table")
published=$(curl -sSL --fail \
  "https://github.com/Kitware/CMake/releases/download/v$version/cmake-$version-SHA-256.txt")

checked=0
for host in linux/x86_64 linux/aarch64 macos/x86_64 macos/aarch64 windows/x86_64 windows/aarch64; do
  pinned=$(sed -n "s|^  \[\"$host\"\] *= \"\([0-9a-f]\{64\}\)\",\$|\1|p" "$table")
  asset=$(sed -n "s|^  \[\"$host\"\] *= { name = \"\([^\"]*\)\", extension = \"\([^\"]*\)\".*|\1.\2|p" "$table")
  if [ -z "$pinned" ] || ! printf '%s\n' "$published" | grep -qxF "$pinned  cmake-$version-$asset"; then
    echo "FAIL $host: Kitware publishes no cmake-$version-$asset of digest \"$pinned\"" >&2
    exit 1
  fi
  checked=$((checked + 1))
done
echo "$checked pinned digests match the CMake $version release"
