# Authoring notes

| file | does |
| --- | --- |
| `plugin.lua` | the task, in its order: clear the output folder, read the manifest, look, judge, pack, place |
| `lib/output.lua` | deletes earlier archives before anything can fail, and renames the new ones into place once all are whole |
| `lib/selection.lua` | checks `archives` and answers what to pack, or a problem |
| `lib/look.lua` | the CMake script that writes down what the files are; it judges only what Lua cannot see |
| `lib/contents.lua` | judges what was found: exclusions, programs, clashes, links |
| `lib/names.lua`, `lib/casefold.lua` | names Windows cannot hold; capitals beyond ASCII |
| `lib/tar.lua`, `lib/assembly.lua` | tar headers; the script that joins them with the files and compresses |
| `lib/zip.lua` | cpack's configuration, and the script cpack runs to lay the files out in its own folder |
| `lib/script.lua` | CMake quoting and the head of every script |
| `lib/cmake.lua` | the pinned CMake |

What Lua can decide it decides, since only that has unit tests. Each archive's scripts stay in
`build/daukle/pack/recipes/<number>/`, those of the first and last step in `steps/`.

## What core lacks, and what stands in for it

Core has no verb that writes an archive, though it reads zip, tar and tar.gz and carries miniz. It
also has none that copies a file, reads or writes bytes (`daukle.read` cuts a file at its first NUL
and `daukle.write` takes text), reads a link's target or tells a program from another file. And on
Windows `daukle.list` answers in the ANSI code page, so a name outside it does not match the manifest,
which is UTF-8.

So the files are looked at, joined and compressed by a provisioned CMake. The tool of the host was not
an option: Windows, macOS and Linux have three different `tar`, and Linux may have no `zip`. A verb
`daukle.pack` in core would replace `look`, `assembly`, `tar`, `zip`, `output`, `script` and `cmake`.
There is no `print` either, so a warning is a `message(NOTICE)` of the last script, run uncaptured.

## Why the tar is written here and the zip is not

Measured 2026-12-22 with CMake 4.4.3:

- `cmake -E tar` writes the building account's uid, and its name.
- `cpack` writes uid 0, but still the account's name (`bob` in the header with uid 0), and has no
  switch for it. Another account gives other bytes, and unpacking as root gives the files to `bob`.
- A zip carries no name, and `cpack` writes the same zip for another account, time zone, umask and
  folder. `TZ` is set because a zip holds local time.
- `SOURCE_DATE_EPOCH` fixes cpack's times and takes the time out of the gzip header.

So Lua writes the tar headers. No byte can pass through core, so they leave as base64 text: CMake's
unpacker reads the uuencode form `begin-base64`, here holding a tar of numbered pieces, and
`cmake -E cat` joins the pieces with the files. `file(ARCHIVE_CREATE ... FORMAT raw)` compresses it.

## Traps

- `file(APPEND)` ends a line with CR LF on Windows. The CR went into the link field of every header,
  every unpacker accepted it, and only the digest pinned in `packs-a-tar` showed it.
- `IS_EXECUTABLE` is true for every readable file on Windows.
- `file(CREATE_LINK)` on Windows makes a link to a file unless the target is a folder seen from the
  working directory, hence `cmake -E create_symlink` run in the link's own folder. The link needs `\`
  to work there and the archive needs `/`.
- macOS takes the umask off a link's permissions, so a zip packed there held 755 where Linux writes 777.
  The first run on a Mac showed it; `/bin/chmod -h` sets them.
- A listing tool shows what its system makes of a name: on macOS `cmake -E tar tv` prints `ö` as `o` and
  an accent, whatever the archive holds. `test/reader` lists the archive's own bytes instead. Unpacking with it writes such names to the disk too.
- A CMake list splits at `;` and not inside brackets, so `look.lua` swaps both for control characters
  while names are in a list.
- An owner's bits or a umask of the build machine must not matter, so each case packs again elsewhere
  under `umask 077`.

## Tests

```sh
DAUKLE=/path/to/daukle test/cases.sh
DAUKLE_CASE=packs-a-tar test/cases.sh
test/pins.sh
```

`test/cases.sh` runs the unit suite (`test/unit`, a daukle project whose task calls `lib/`) and then
every case; its head says what a case holds. The first run downloads CMake into `test/.cache` unless
`DAUKLE_CACHE_DIR` names another cache. Two runs share `test/.work`, so run one at a time.

`test/reader` is a daukle project that lists an archive for `listing.txt`. The runner prints each
archive's digest, and both listings when they differ.

`digest.txt` in a case is the archive's sha256 on **every** system. It moves only with the pinned
CMake or on purpose: a change there means users' archives change.

`digest-outside-windows.txt` is the same for a zip, on Linux and macOS.

There is no `examples/` yet, since an example names a published release and there is none.
