## What this plugin is

A `daukle.toolchain` named `pack`. It takes files your build has finished and packs them into one
archive for a release, such as `app-1.2.0-linux-x86_64.tar.gz` holding a header, a static library and
a shared one. You name the archive and list what goes in; the project may be in any language.

```toml
[[toolchains.pack.archives]]
name = "app-{version}-{os}-{arch}"
format = "tar.gz"
files = [
  { path = "include" },
  { path = "LICENSE" },
  { toolchain = "cmake", path = "_b/libapp.a", as = "lib/libapp.a" },
]

[tasks."pack:archives"]
dependsOn = ["cmake:build"]
```

`daukle pack:archives` writes it to `build/daukle/pack/`, where a publisher picks it up with
`from = "pack"`.

## The same files give the same bytes

Order, times, owners and permissions are fixed, so packing again changes nothing and a repeated
release uploads what is already there. A program stays a program and a symbolic link stays a link.

## It refuses rather than guesses

A file that is not there, two files that would get one name on some system, a name that leads out of the
archive's folder, a link whose target is not packed and a selection that is empty each stop the task
with a message naming the file. A stopped task leaves no archive behind, not even an earlier one;
only when CMake cannot be downloaded does an earlier one stay, since CMake is what deletes it.

## Where the rest is

Every key, a complete release and what the archives hold on each system are in this repository's
`wiki/index.md`, rendered at <https://daukle.github.io/guide/>. `AUTHORING.md` is the measured detail
for anyone changing the plugin.
