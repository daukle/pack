local tar = daukle.require("lib/tar")
local expect = daukle.require("tests/expect")

--- The headers below were written by Python's tarfile for the same members, so they are another
--- implementation's reading of ustar and not this one's.
local A_FILE = "app/libx.a" .. ("\0"):rep(90) .. "0000644" .. ("\0"):rep(1) .. "0000000" .. ("\0"):rep(1) .. "0000000" .. ("\0"):rep(1) .. "00000000007" .. ("\0"):rep(1) .. "02263523000" .. ("\0"):rep(1) .. "007651" .. ("\0"):rep(1) .. " 0" .. ("\0"):rep(100) .. "ustar" .. ("\0"):rep(1) .. "00" .. ("\0"):rep(247)
local A_LINK = "app/libx.so" .. ("\0"):rep(89) .. "0000777" .. ("\0"):rep(1) .. "0000000" .. ("\0"):rep(1) .. "0000000" .. ("\0"):rep(1) .. "00000000000" .. ("\0"):rep(1) .. "02263523000" .. ("\0"):rep(1) .. "011512" .. ("\0"):rep(1) .. " 2libx.so.1" .. ("\0"):rep(91) .. "ustar" .. ("\0"):rep(1) .. "00" .. ("\0"):rep(247)
local A_DIRECTORY = "app/" .. ("\0"):rep(96) .. "0000755" .. ("\0"):rep(1) .. "0000000" .. ("\0"):rep(1) .. "0000000" .. ("\0"):rep(1) .. "00000000000" .. ("\0"):rep(1) .. "02263523000" .. ("\0"):rep(1) .. "006554" .. ("\0"):rep(1) .. " 5" .. ("\0"):rep(100) .. "ustar" .. ("\0"):rep(1) .. "00" .. ("\0"):rep(247)

local function case(name, actual, wanted)
  return { name = name, check = function() return expect.equal(actual(), wanted) end }
end

local function places(members)
  return function()
    local found = {}
    for _, member in ipairs(tar.with_directories(members, "app")) do found[#found + 1] = member.place end
    return table.concat(found, " ")
  end
end

return {
  case("writes a file as ustar does",
       function() return tar.header{ kind = "file", place = "app/libx.a", size = 7 } end, A_FILE),
  case("writes a link as ustar does",
       function() return tar.header{ kind = "link", place = "app/libx.so", size = 0, target = "libx.so.1" } end, A_LINK),
  case("writes a directory as ustar does",
       function() return tar.header{ kind = "directory", place = "app/", size = 0 } end, A_DIRECTORY),
  case("names a place outside ASCII in an extended header", function()
    local header = tar.header{ kind = "file", place = "app/größe.h", size = 0 }
    return #header .. " " .. header:sub(513, 535)
  end, "1536 22 path=app/größe.h\n\0"),
  case("names a place longer than ustar holds in an extended header", function()
    return tar.header{ kind = "file", place = ("d"):rep(120), size = 0 }:sub(513, 645)
  end, "130 path=" .. ("d"):rep(120) .. "\n\0\0\0"),
  case("names a target longer than ustar holds in an extended header", function()
    return tar.header{ kind = "link", place = "a", size = 0, target = ("d"):rep(101) }:sub(513, 528)
  end, "115 linkpath=ddd"),
  case("gives a size ustar cannot hold to an extended header", function()
    return tar.header{ kind = "file", place = "a", size = 8589934592 }:sub(513, 531)
  end, "19 size=8589934592\n"),
  case("fills a file up to a whole block", function()
    return #tar.padding(0) .. " " .. #tar.padding(1) .. " " .. #tar.padding(512) .. " " .. #tar.padding(513)
  end, "0 511 0 511"),
  case("adds every folder once, before what is in it", places{
    { kind = "file", place = "lib/b" }, { kind = "file", place = "lib/a" }, { kind = "file", place = "bin/x/y" },
  }, "app/ app/bin/ app/bin/x/ app/bin/x/y app/lib/ app/lib/a app/lib/b"),
  case("encodes one byte", function() return tar.base64("a") end, "YQ=="),
  case("encodes two bytes", function() return tar.base64("a\255") end, "Yf8="),
  case("encodes three bytes", function() return tar.base64("\0\0a") end, "AABh"),
  case("encodes nothing", function() return tar.base64("") end, ""),
}
