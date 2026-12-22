local zip = daukle.require("lib/zip")
local expect = daukle.require("tests/expect")

local ARCHIVE = { label = "L", folder = "app" }
local LINK = { kind = "link", place = "l", target = "a", shown = '"l"' }

local function lay(os)
  return zip.lay(ARCHIVE, { LINK }, { os = os })
end

return {
  { name = "gives a link its permissions on macOS, where the umask takes some", check = function()
    return expect.contains(lay("macos"), "\nset(LINK_MODE_COMMAND /bin/chmod -h 777)\n")
  end },
  { name = "leaves a link alone where it has every permission", check = function()
    return expect.contains(lay("linux"), "\nset(LINK_MODE_COMMAND)\n")
  end },
}
