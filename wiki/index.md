# daukle/pack

Packs finished build files into one `zip` or `tar.gz` for a release. The same files give the same
bytes on every run. Nothing has to be installed: the plugin downloads the CMake that writes the
archives once, about 60 MB, pinned by digest. It is the one `daukle/cmake` uses by default, so a
project with both downloads it once.

## Declaring it

```toml
schema = 1
project = "example/app"
version = "1.2.0"

[modules]

[resolvers.github]
url = "https://raw.githubusercontent.com/daukle/daukle/1f515141e06d16eace718a45944a39933611fa39/plugins/github-releases.lua"
sha256 = "3789865c266eb53fafcf7300d77a24461170c615195d92d0ddf88078c556e23e"

[plugins]
pack = { resolver = "github", coordinate = "daukle/pack@^1.0.0" }

[[toolchains.pack.archives]]
name = "app-{version}-{os}-{arch}"
format = "tar.gz"
files = [
  { path = "include" },
  { path = "out/app.h", as = "include/app.h" },
]
```

```sh
daukle pack:archives
```

On Linux this writes `build/daukle/pack/app-1.2.0-linux-x86_64.tar.gz`. Everything in it lies in one
folder of the archive's name, `app-1.2.0-linux-x86_64/`.

## Keys of an archive

| key | meaning |
| --- | --- |
| `name` | required: the archive's name without its ending, and the folder in it. `{version}`, `{os}` and `{arch}` are filled in |
| `files` | required: what it holds, at least one entry |
| `format` | `"zip"` or `"tar.gz"`. Without it, `zip` on Windows and `tar.gz` elsewhere |
| `folder` | the folder everything in the archive lies in. Without it, the archive's name; `"."` for none |

`{version}` is the project's version, `{os}` is `linux`, `macos` or `windows`, and `{arch}` is
`x86_64` or `aarch64`. These are the names `daukle/github` fills in as well.

## Keys of a file

| key | meaning |
| --- | --- |
| `path` | required: a file or a directory, relative to the project, separated with `/` |
| `as` | its place in the archive's folder. Without it, the same as `path` |
| `toolchain` | reads `path` from what that toolchain built, `build/daukle/<toolchain>/`, and not from the project |
| `program` | `true` or `false`: whether the file, or every file of the directory, is a program. Without it, what the build machine says |
| `exclude` | for a directory: files and folders in it to leave out, relative to it |

`{version}`, `{os}` and `{arch}` are filled in in `path`, `as`, `folder` and `exclude` too, as in `libapp.so.{version}`.

**A directory** is packed with everything below it. An empty directory in it is left out. `as = "."`
puts what a directory holds straight into the archive's folder, for a build that already laid its
files out: `{ path = "dist", as = "." }`.

**There are no globs.** Name a file or a directory. `exclude` names them too, and one that is not
there is refused. A directory's programs can be named by leaving them out of it:

```toml
files = [
  { path = "dist", as = ".", exclude = ["bin"] },
  { path = "dist/bin", as = "bin", program = true },
]
```

## Build first

This plugin cannot know which task builds your files, so say it, or the task packs what was last
built or stops at a file that is not there:

```toml
[tasks."pack:archives"]
dependsOn = ["cmake:build"]
```

## Files that differ between systems

A static library is `libapp.a` on Linux and `app.lib` on Windows. Put what differs in a `daukle.lua`
beside `daukle.toml`, which runs after it:

```lua
local built = { linux = "libapp.a", macos = "libapp.a", windows = "Release/app.lib" }
local place = { linux = "lib/libapp.a", macos = "lib/libapp.a", windows = "lib/app.lib" }
local os = daukle.host.os

local files = daukle.config.toolchains.pack.archives[1].files
files[#files + 1] = { toolchain = "cmake", path = "_b/" .. built[os], as = place[os] }
```

## Publishing the archives

With `daukle/github` 2, which fills in `{os}` and `{arch}`:

```toml
[publish.github-release]
from = "pack"
repo = "example/app"
files = ["app-{version}-{os}-{arch}.tar.gz"]

[tasks."publish:github-release"]
dependsOn = ["pack:archives"]
```

One list serves every system because the archive above names its `format`. Without it Windows writes
a `zip`, and this list names none.

`pack:archives` first deletes the archives an earlier run left, and puts the new ones there once all of
them are whole, so a half one is never there. **An earlier archive stays in one case**: CMake, which
does the deleting, cannot be downloaded. The task fails then, and a publisher with the `dependsOn` above
stops with it. One without it publishes the old archive.

## What is refused

Each stops the task with a message naming the archive and the file:

- a file that is not there
- two files that would get one place, and names that differ only in capitals (`lib/` beside `Lib/`, `É`
  beside `é`), since Windows and macOS hold one of them
- a name Windows cannot hold, such as `aux.h` or `a:b`, on every system
- a place outside the archive's folder: `..`, a leading `/`, a drive, a `\`
- a path that leads out of the project, also through a link to a folder
- a selection with nothing in it, a directory with no file in it, and an `exclude` that names nothing
- a symbolic link whose target is not in the archive, or that leads out of it
- an unknown key, format or placeholder

## What is fixed, and what each system can hold

Members are in the order of their names' bytes, dated 1980-01-01 00:00 UTC (the earliest a zip can
hold) and owned by user and group 0 with no names. Permissions are `755` for programs and folders and
`644` for everything else, whatever the build machine's were.

**Every release's files have the same date**, so after unpacking a new version over an old one, make
and Ninja do not see that a header changed. Unpack each version into a folder of its own, as the
archive's name suggests, or build anew.

**A symbolic link stays one**, so list a shared library's whole chain: `libapp.so`, `libapp.so.1` and
`libapp.so.1.2.0`. A zip on Windows takes an account that may create links (an administrator, or
developer mode); any other is refused by name rather than given a copy. A `tar.gz` does not.

**Windows has no executable bit.** Packed there, only a file whose place ends in `.exe` is a program.
A project whose one archive serves every system, such as a Java or Node program with a start script,
says `program = true` for the script. A file that starts with `#!` and has no `program` is named in a
warning.

**A zip written on Windows cannot hold permissions**: it says that everybody may write each file, and
only an `.exe` is a program, whatever `program` says. Give such an archive `format = "tar.gz"`; a
warning names the file. With `program` said for every program, a `tar.gz` of the same files is the same
to the byte on every system.

**Say `program = true` too when the build folder is mounted `noexec`.** Linux then calls no file in it a
program, and the archive would follow.

## What it does not do

**It holds no name another system cannot**, not even in an archive for one system. So Linux headers
(`xt_DSCP.h` beside `xt_dscp.h`) and Perl's man pages (`A::B.3pm`) cannot be packed: leave them out with
`exclude`.

It writes no checksums, signs nothing and packs for no other system than the one it runs on. The
CMake it uses needs glibc on Linux, so it does not run on Alpine.

Two names that differ only in how an accent is written (one character, or a letter and an accent) are
not refused, and macOS holds one of them.

Some unpackers on macOS write an accented name with the letter and the accent apart, whatever the
archive holds. The Finder and every program that opens the file by its name work as before; a script
that compares names byte by byte sees another one.

The `tar.exe` of Windows leaves out a file whose name its code page does not have, such as `日本.txt`
in Europe, and says so. That is so for any tar; a `zip` opened in the Explorer or by `Expand-Archive`
is unpacked whole.

A `tar.gz` takes the size of its files twice in the build folder while it is made. 20000 small files
took 50 seconds and 160 MB on a loaded desktop.

A new version of this plugin may bring a newer CMake and so other bytes for the same files.
