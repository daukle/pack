#!/bin/sh
# Every case is run against a real daukle and the real CMake the plugin provisions, because what
# an archive holds is their work and a stub of either would be testing the stub.
#
# A case is a project in test/cases/<name>/ and what must come of `daukle pack:archives` in it:
#   arrange.sh        run in the copy first, for what git or a Windows checkout does not carry
#   needs-links       skipped, and counted, where the account may not create a symbolic link
#   not-on-windows    skipped there, where the file system cannot hold what the case needs
#   expect-error.txt  the run must fail with a message carrying this ONE clause
#   archive.txt       the archive that must be there, {os} and {arch} replaced
#   listing.txt       that archive's members in order: mode, owner, date, name
#   instance          the toolchain instance that packs, where it is not named "pack"
#   digest.txt        that archive's sha256, which is one on every host
#   digest-outside-windows.txt  the same for a zip, where Windows cannot hold the permissions
#   expected/         that archive's files, compared byte for byte
#   absent.txt        files that must not be in the output folder afterwards, refused or not
#   warning-on-windows.txt  what the run must say on Windows and must not say elsewhere
# A case that packs is packed again after its files were touched, and in another folder under
# another umask, and all three archives must be the same bytes. DAUKLE_CASE runs one case alone.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work="$root/test/.work"
DAUKLE_CACHE_DIR=${DAUKLE_CACHE_DIR:-$root/test/.cache}
MSYS=winsymlinks:nativestrict
export DAUKLE_CACHE_DIR MSYS

daukle=${DAUKLE:-}
if [ -z "$daukle" ]; then
  for candidate in \
    "$root/siblings/daukle/build/daukle" \
    "$root/siblings/daukle/build/daukle.exe" \
    "$root/siblings/daukle/build/Release/daukle.exe" \
    "$root/siblings/daukle/build/Debug/daukle.exe"
  do
    [ -x "$candidate" ] && daukle=$candidate && break
  done
fi
if [ -z "$daukle" ] || [ ! -x "$daukle" ]; then
  echo "no daukle binary: set DAUKLE, or check out daukle/daukle into siblings/daukle and build it" >&2
  exit 1
fi

case $(uname -s) in
  Linux*) os=linux ;;
  Darwin*) os=macos ;;
  *) os=windows ;;
esac
case $(uname -m) in
  arm64 | aarch64) arch=aarch64 ;;
  *) arch=x86_64 ;;
esac

passed=0
failed=0
skipped=0

fail() {
  echo "FAIL $1: $2" >&2
  failed=$((failed + 1))
}

show_output_of() {
  tail -n 20 "$1/stdout.txt" >&2
  tail -n 20 "$1/stderr.txt" >&2
}

place_project() {
  rm -rf "$2"
  mkdir -p "$2"
  cp -R "$1/." "$2"
  rm -rf "$2/expected" "$2/expect-error.txt" "$2/archive.txt" "$2/listing.txt" \
         "$2/digest.txt" "$2/digest-outside-windows.txt" "$2/absent.txt" "$2/warning-on-windows.txt"
  mkdir -p "$2/plugins/pack"
  cp "$root/plugin.lua" "$2/plugins/pack/plugin.lua"
  cp -R "$root/lib" "$2/plugins/pack/lib"
  [ ! -f "$2/arrange.sh" ] || (cd "$2" && sh ./arrange.sh)
}

instance_of() {
  if [ -f "$1/instance" ]; then cat "$1/instance"; else echo pack; fi
}

pack_in() {
  (cd "$1" && "$daukle" "$(instance_of .):archives" >stdout.txt 2>stderr.txt)
}

links_can_be_made() {
  mkdir -p "$work"
  rm -f "$work/link"
  ln -s nowhere "$work/link" 2>/dev/null && [ -L "$work/link" ]
}

cmake_of_the_plugin() {
  for candidate in "$DAUKLE_CACHE_DIR"/toolchains/*/cmake-4.4.3-*/bin/cmake \
                   "$DAUKLE_CACHE_DIR"/toolchains/*/cmake-4.4.3-*/CMake.app/Contents/bin/cmake \
                   "$DAUKLE_CACHE_DIR"/toolchains/*/cmake-4.4.3-*/bin/cmake.exe
  do
    [ -x "$candidate" ] && echo "$candidate" && return
  done
}

# The archive's own bytes, read by test/reader on every system alike.
list_members() {
  rm -rf "$1/reader"
  cp -R "$root/test/reader" "$1/reader"
  case $2 in
    *.tar.gz) gunzip -c "$1/$2" ;;
    *) cat "$1/$2" ;;
  esac | od -An -v -tx1 >"$1/reader/archive.hex"
  (cd "$1/reader" && "$daukle" reader:list >stdout.txt 2>stderr.txt) || show_output_of "$1/reader"
  cat "$1/reader/build/daukle/reader/listing.txt"
}

# Windows keeps no permissions, so only a name ending in .exe is a program there, and in a zip
# CMake adds that everybody may write.
listing_on_this_host() {
  if [ "$os" != windows ]; then cat; return; fi
  awk -v zip="$(case $1 in *.zip) echo 1 ;; esac)" '
       /^-/ && !/\.exe$/ { sub(/^[^ ]+/, "-rw-r--r--") }
       zip && /^d/ { sub(/^[^ ]+/, "drwxrwxrwx") }
       zip && /^l/ { sub(/^[^ ]+/, "lrw-rw-rw-") }
       zip && /^-rwx/ { sub(/^[^ ]+/, "-rwxrwxrwx") }
       zip && /^-rw-/ { sub(/^[^ ]+/, "-rw-rw-rw-") }
       { print }'
}

check_absent() {
  [ -f "$2/absent.txt" ] || return 0
  while IFS= read -r file; do
    [ ! -e "$1/build/daukle/$(instance_of "$2")/$file" ] || { echo "$file is still there" >&2; return 1; }
  done <"$2/absent.txt"
}

check_warning() {
  [ -f "$2/warning-on-windows.txt" ] || return 0
  if [ "$os" = windows ]; then
    grep -qF -- "$(cat "$2/warning-on-windows.txt")" "$1/stderr.txt"
  else
    ! grep -qF -- "$(cat "$2/warning-on-windows.txt")" "$1/stderr.txt"
  fi
}

check_error() {
  if pack_in "$2"; then
    fail "$1" "expected a failure, got success"
    return
  fi
  if ! grep -qF -- "$(cat "$3/expect-error.txt")" "$2/stderr.txt"; then
    show_output_of "$2"
    fail "$1" "message does not carry: $(cat "$3/expect-error.txt")"
    return
  fi
  if ! check_absent "$2" "$3"; then
    fail "$1" "an archive is left"
    return
  fi
  passed=$((passed + 1))
}

check_listing() {
  sed -e "s/{os}/$os/" -e "s/{arch}/$arch/" "$2/listing.txt" | listing_on_this_host "$3" >"$1/wanted.txt"
  list_members "$1" "$3" >"$1/found.txt"
  cmp -s "$1/wanted.txt" "$1/found.txt" && return
  show_listing "wanted" "$1/wanted.txt"
  show_listing "found" "$1/found.txt"
  return 1
}

# cat -v spells every byte beyond ASCII, so that two spellings of one letter look different.
show_listing() {
  echo "--- $1 ---" >&2
  cat -v "$2" >&2
}

sha256_of() {
  "$(cmake_of_the_plugin)" -E sha256sum "$1" | cut -d' ' -f1
}

digest_wanted() {
  if [ -f "$1/digest.txt" ]; then
    cat "$1/digest.txt"
  elif [ -f "$1/digest-outside-windows.txt" ] && [ "$os" != windows ]; then
    cat "$1/digest-outside-windows.txt"
  fi
}

count_files() {
  (cd "$1" && find . ! -type d) | wc -l
}

# Each file is asked for by its name, and not the names compared: on macOS unpacking takes accented
# letters apart, and the file is still found by the name in the archive.
check_contents() {
  [ -d "$2/expected" ] || return 0
  mkdir -p "$1/unpacked"
  (cd "$1/unpacked" && "$(cmake_of_the_plugin)" -E tar xf "../$3")
  (cd "$2/expected" && find . -type f) >"$1/expected.txt"
  while IFS= read -r file; do
    cmp "$2/expected/$file" "$1/unpacked/$file" >&2 || return 1
  done <"$1/expected.txt"
  if [ "$(count_files "$2/expected")" -ne "$(count_files "$1/unpacked")" ]; then
    (cd "$1/unpacked" && find . ! -type d) >&2
    return 1
  fi
}

check_archive() {
  name=$1 sandbox=$2 case_dir=$3
  file=$(sed -e "s/{os}/$os/" -e "s/{arch}/$arch/" "$case_dir/archive.txt")
  archive="build/daukle/$(instance_of "$case_dir")/$file"
  if ! pack_in "$sandbox" || [ ! -f "$sandbox/$archive" ]; then
    show_output_of "$sandbox"
    fail "$name" "no $archive"
    return
  fi
  if ! check_absent "$sandbox" "$case_dir"; then
    fail "$name" "an earlier archive is left"
    return
  fi
  if ! check_warning "$sandbox" "$case_dir"; then
    show_output_of "$sandbox"
    fail "$name" "the warning is missing, or there where it should not be"
    return
  fi
  digest=$(sha256_of "$sandbox/$archive")
  echo "$name: $digest"
  wanted=$(digest_wanted "$case_dir")
  if [ -n "$wanted" ] && [ "$digest" != "$wanted" ]; then
    fail "$name" "the digest is not $wanted"
    return
  fi
  if [ -f "$case_dir/listing.txt" ] && ! check_listing "$sandbox" "$case_dir" "$archive"; then
    fail "$name" "the members differ from listing.txt"
    return
  fi
  if ! check_contents "$sandbox" "$case_dir" "$archive"; then
    fail "$name" "the files differ from expected/"
    return
  fi
  check_the_same_bytes "$name" "$sandbox" "$case_dir" "$archive"
}

check_the_same_bytes() {
  cp "$2/$4" "$2/first"
  sleep 1
  find "$2" -name plugins -prune -o -type f ! -name first -exec touch {} +
  if ! pack_in "$2" || ! cmp "$2/first" "$2/$4" >&2; then
    fail "$1" "packed again, the archive is not the same bytes"
    return
  fi
  elsewhere="$work/else where/$1"
  if ! (umask 077 && place_project "$3" "$elsewhere" && pack_in "$elsewhere") \
     || ! cmp "$2/first" "$elsewhere/$4" >&2; then
    fail "$1" "packed in another folder, the archive is not the same bytes"
    return
  fi
  passed=$((passed + 1))
}

run_case() {
  name=$(basename "$1")
  if [ -f "$1/needs-links" ] && ! links_can_be_made; then
    echo "skip $name: this account may not create a symbolic link here" >&2
    skipped=$((skipped + 1))
    return
  fi
  if [ -f "$1/not-on-windows" ] && [ "$os" = windows ]; then
    echo "skip $name: Windows cannot hold what it needs" >&2
    skipped=$((skipped + 1))
    return
  fi
  place_project "$1" "$work/$name"
  if [ -f "$1/expect-error.txt" ]; then
    check_error "$name" "$work/$name" "$1"
  else
    check_archive "$name" "$work/$name" "$1"
  fi
}

run_unit_suite() {
  rm -rf "$work/unit"
  mkdir -p "$work/unit/plugins"
  cp "$root/test/unit/daukle.toml" "$work/unit/daukle.toml"
  cp -R "$root/test/unit/plugin.lua" "$root/test/unit/tests" "$root/lib" "$work/unit/plugins"
  if ! (cd "$work/unit" && "$daukle" unit:test >stdout.txt 2>stderr.txt); then
    show_output_of "$work/unit"
    fail unit "the unit suite failed"
    return
  fi
  echo "unit: $(cat "$work/unit/build/daukle/unit/unit.txt")"
}

rm -rf "$work"
run_unit_suite
for case_dir in "$root"/test/cases/${DAUKLE_CASE:-*}/; do
  run_case "${case_dir%/}"
done

echo "$passed passed, $failed failed, $skipped skipped"
[ "$failed" -eq 0 ]
