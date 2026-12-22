local contents = daukle.require("lib/contents")
local expect = daukle.require("tests/expect")

local LINUX = { os = "linux" }

--- Judges a directory "d" holding these names, each a file unless a target makes it a link.
local function judge(found, folder)
  local all = { { number = 1, kind = "directory", size = 0, name = "", target = "" } }
  for _, each in ipairs(found) do
    all[#all + 1] = { number = 1, kind = each[2] and "link" or "file", size = 0, name = each[1], target = each[2] or "" }
  end
  return contents.judge({ label = "L", folder = folder or "app", format = "tar.gz", files = {
    { source = "../../../d", path = "d", owner = "", place = "", exclude = {} },
  } }, all, LINUX)
end

local function takes(name, found, folder)
  return { name = "takes " .. name, check = function()
    local _, problem = judge(found, folder)
    return expect.equal(problem, nil)
  end }
end

local function refuses(name, found, needle, folder)
  return { name = "refuses " .. name, check = function()
    local _, problem = judge(found, folder)
    return expect.contains(problem, needle)
  end }
end

local NOWHERE = "which leads to nothing in the archive"

return {
  takes("a link beside its target", { { "l", "a" }, { "a" } }),
  takes("a link to a link", { { "l", "m" }, { "m", "x/a" }, { "x/a" } }),
  takes("a link to a folder", { { "v/now", "one" }, { "v/one/a" } }),
  takes("a link through a linked folder", { { "l", "now/a" }, { "now", "one" }, { "one/a" } }),
  takes("a link up and down again", { { "x/l", "../y/a" }, { "y/a" } }),
  takes("a link through the archive's own folder", { { "l", "../app/a" }, { "a" } }),
  takes("a link out of a linked folder", { { "l", "now/../a" }, { "now", "x/one" }, { "x/one/b" }, { "x/a" } }),
  refuses("a link above the archive", { { "l", "../../files/app/a" }, { "a" } }, NOWHERE),
  refuses("a link to the folder the archive is unpacked into", { { "t/l", "sub/../../.." }, { "t/sub/a" } }, NOWHERE),
  refuses("a link to nothing", { { "l", "b" }, { "a" } }, '"d/l" is a link to "b", ' .. NOWHERE),
  refuses("a link from the root", { { "l", "/a" }, { "a" } }, NOWHERE),
  refuses("a link on a drive", { { "l", "C:/a" }, { "a" } }, NOWHERE),
  refuses("links in a circle", { { "l", "m" }, { "m", "l" } }, NOWHERE),
  refuses("a link whose folder would be another once linked", { { "l", "now/../a" }, { "now", "x/one" },
          { "x/one/b" }, { "a" } }, NOWHERE),
  refuses("a link above an archive without a folder", { { "l", "../app/a" }, { "a" } }, NOWHERE, ""),
  refuses("two spellings of a folder", { { "Lib/a" }, { "lib/b" } }, '"d/Lib/a" at "Lib/a" and "d/lib/b" at "lib/b"'),
  takes("many files in one folder", { { "lib/a" }, { "lib/b" }, { "lib/x/c" } }),
}
