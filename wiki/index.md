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

`{version}` is the project's version, `{os}` is `linux`, `macos` or `windows`, and `{arch}` is
`x86_64` or `aarch64`. These are the names `daukle/github` fills in as well.

## Keys of a file

| key | meaning |
| --- | --- |
| `path` | required: a file or a directory, relative to the project, separated with `/` |
| `as` | its place in the archive's folder. Without it, the same as `path` |
| `toolchain` | reads `path` from what that toolchain built, `build/daukle/<toolchain>/`, and not from the project |

`{version}`, `{os}` and `{arch}` are filled in in `path` and `as` too, as in `libapp.so.{version}`.

**A directory** is packed with everything below it. An empty directory in it is left out. `as = "."`
puts what a directory holds straight into the archive's folder, for a build that already laid its
files out: `{ path = "dist", as = "." }`.

**There are no globs.** Name a file or a directory.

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

One list serves every system when the archives have one format, so give `format = "tar.gz"` or
`format = "zip"` in the archive.

## What is refused

Each stops the task with a message naming the archive and the file:

- a file that is not there
- two files that would get one place, also where the names differ only in capitals, since Windows and
  macOS would keep one of them
- a place outside the archive's folder: `..`, a leading `/`, a drive, a `\`
- a selection with nothing in it, and a directory with no file in it
- a symbolic link whose target is not in the archive, or that leads out of it
- an unknown key, format or placeholder
- on Windows, a name Windows cannot hold

## What is fixed, and what each system can hold

Members are in the order of their names' bytes, dated 1980-01-01 00:00 UTC (the earliest a zip can
hold) and owned by user and group 0 with no names. Permissions are `755` for programs and folders and
`644` for everything else, whatever the build machine's were.

**A symbolic link stays one**, so list a shared library's whole chain: `libapp.so`, `libapp.so.1` and
`libapp.so.1.2.0`. On Windows packing one takes an account that may create links (an administrator,
or developer mode); any other is refused by name rather than given a copy.

**Windows has no executable bit.** Packed there, only a file whose place ends in `.exe` is a program,
and a zip says that everybody may write each file. So pack what runs on Linux or macOS on that system.
Apart from these permissions, the same files packed on two systems give the same archive; a `tar.gz`
without programs is the same to the byte.

## What it does not do

It writes no checksums, signs nothing and packs for no other system than the one it runs on. The
CMake it uses needs glibc on Linux, so it does not run on Alpine. A name in a packed directory may not
hold a `;`; name such a file by itself.

A new version of this plugin may bring a newer CMake and so other bytes for the same files.
