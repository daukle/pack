local selection = daukle.require("lib/selection")
local expect = daukle.require("tests/expect")

local LINUX = { os = "linux", arch = "x86_64" }
local WINDOWS = { os = "windows", arch = "x86_64" }

local function read(config, host)
  return selection.read{ name = "pack", config = config, version = "1.2.0", host = host or LINUX, root = "../../.." }
end

local function archive(changes)
  local declared = { name = "app-{version}", files = { { path = "README" } } }
  for key, value in pairs(changes) do declared[key] = value end
  return { archives = { declared } }
end

local function files(...)
  return archive{ files = { ... } }
end

local function reads(name, config, wanted, host)
  return { name = "reads " .. name, check = function()
    local found, problem = read(config, host)
    if problem ~= nil then return problem end
    return expect.equal(wanted(found), true)
  end }
end

local function reads_file(name, declared, wanted)
  return { name = "reads " .. name, check = function()
    local found, problem = read(files(declared))
    if problem ~= nil then return problem end
    return expect.equal(found[1].files[1], wanted)
  end }
end

local function refuses(name, config, needle, host)
  return { name = "refuses " .. name, check = function()
    local _, problem = read(config, host)
    return expect.contains(problem, needle)
  end }
end

return {
  reads("the host in a name", archive{ name = "app-{version}-{os}-{arch}" }, function(found)
    return found[1].name == "app-1.2.0-linux-x86_64"
  end),
  reads("tar.gz as the format of Linux", archive{}, function(found) return found[1].format == "tar.gz" end),
  reads("zip as the format of Windows", archive{}, function(found) return found[1].format == "zip" end, WINDOWS),
  reads("a format that is given", archive{ format = "tar.gz" },
        function(found) return found[1].format == "tar.gz" end, WINDOWS),
  reads("one name in two formats", { archives = {
    { name = "app", format = "zip", files = { { path = "README" } } },
    { name = "app", format = "tar.gz", files = { { path = "README" } } },
  } }, function(found) return #found == 2 end),
  reads_file("a file at its own path", { path = "include/app.h" },
             { source = "../../../include/app.h", path = "include/app.h", owner = "", place = "include/app.h", exclude = {} }),
  reads_file("a version in a path and a place", { path = "libx.so.{version}", as = "lib/libx.so.{version}" },
             { source = "../../../libx.so.1.2.0", path = "libx.so.1.2.0", owner = "", place = "lib/libx.so.1.2.0", exclude = {} }),
  reads_file("what a toolchain built", { toolchain = "cmake", path = "_b/libx.a", as = "lib/libx.a" },
             { source = "../cmake/_b/libx.a", path = "_b/libx.a", owner = ' of toolchain "cmake"', place = "lib/libx.a", exclude = {} }),
  reads_file("a directory written with a slash", { path = "include/" },
             { source = "../../../include", path = "include", owner = "", place = "include", exclude = {} }),
  reads_file("a directory unpacked into the folder itself", { path = "dist", as = "." },
             { source = "../../../dist", path = "dist", owner = "", place = "", exclude = {} }),
  reads_file("blanks, other alphabets and two dots in a name", { path = "a b/größe..txt" },
             { source = "../../../a b/größe..txt", path = "a b/größe..txt", owner = "", place = "a b/größe..txt", exclude = {} }),

  reads("the name as the folder", archive{}, function(found) return found[1].folder == "app-1.2.0" end),
  reads("no folder", archive{ folder = "." }, function(found) return found[1].folder == "" end),
  reads("a folder of another name", archive{ folder = "app-{os}" },
        function(found) return found[1].folder == "app-linux" end),
  reads_file("what is no program and what is left out", { path = "a", program = false, exclude = { "b/", "{os}" } },
             { source = "../../../a", path = "a", owner = "", place = "a", program = false, exclude = { "b", "linux" } }),

  refuses("a folder that is a path", archive{ folder = "a/b" }, '"a/b" is not one name'),
  refuses("a device as a name", archive{ name = "nul" }, 'Windows cannot hold "nul"'),
  refuses("a semicolon in a name", archive{ name = "a;b" }, '"a;b" holds a ";" or a bracket'),
  refuses("a program that is no answer", files{ path = "a", program = "yes" }, '"program" is true or false'),
  refuses("an exclude that is no list", files{ path = "a", exclude = "b" }, '"exclude" lists what to leave out'),
  refuses("an exclude outside the directory", files{ path = "a", exclude = { "../b" } }, '"../b" leads outside'),
  refuses("no archives", {}, 'toolchains.pack needs an "archives" list'),
  refuses("an empty list of archives", { archives = {} }, 'toolchains.pack needs an "archives" list'),
  refuses("an unknown key of the toolchain", { archive = {} }, 'toolchains.pack has no "archive"'),
  refuses("an unknown key of an archive", archive{ directory = "x" }, 'archives[1] has no "directory"'),
  refuses("an unknown key of a file", files{ path = "a", to = "b" }, '"app-1.2.0" files[1] has no "to"'),
  refuses("an archive without a name", { archives = { { files = { { path = "a" } } } } },
          'archives[1] needs a "name"'),
  refuses("an unknown format", archive{ format = "rar" }, '"rar" is no format of this plugin: "zip" or "tar.gz"'),
  refuses("an unknown placeholder", archive{ name = "app-{platform}" },
          "there is no {platform}: {version}, {os} and {arch} are what a name takes"),
  refuses("a name that is a path", archive{ name = "out/app" }, '"out/app" is not one name'),
  refuses("a name that is the folder above", archive{ name = ".." }, '".." is not one name'),
  refuses("an empty selection", archive{ files = {} }, '"app-1.2.0" selects nothing'),
  refuses("a missing selection", { archives = { { name = "app" } } }, '"app" selects nothing'),
  refuses("a file written as text", files("README"), 'files[1] must be a table with a "path"'),
  refuses("a file without a path", files{ as = "a" }, 'files[1] needs a "path"'),
  refuses("a place outside the folder", files{ path = "a", as = "../a" }, '"../a" leads outside'),
  refuses("a place that climbs in the middle", files{ path = "a", as = "b/../../a" }, '"b/../../a" leads outside'),
  refuses("a place from the root", files{ path = "a", as = "/a" }, '"/a" leads outside'),
  refuses("a place on a drive", files{ path = "a", as = "C:/a" }, '"C:/a" leads outside'),
  refuses("a path outside the project", files{ path = "../a", as = "a" }, '"../a" leads outside'),
  refuses("the whole project", files{ path = "." }, '"." names no file'),
  refuses("a backslash", files{ path = "a\\b" }, 'separates folders with "/"'),
  refuses("an empty folder name", files{ path = "a//b" }, '"a//b" has an empty or "." part'),
  refuses("a line break", files{ path = "a\nb" }, "holds a control character"),
  refuses("a toolchain that is a path", files{ toolchain = "../x", path = "a" }, '"../x" is no toolchain name'),
  refuses("two archives of one name", { archives = {
    { name = "app", format = "zip", files = { { path = "a" } } },
    { name = "App", format = "zip", files = { { path = "a" } } },
  } }, 'archives[2] "App.zip" and archives[1] "app.zip" are one file'),
}
