--- Lists an archive's members from its own bytes, given as hex in archive.hex.
---
--- @implNote a tool of the host shows what its system makes of a name: on macOS every one of them,
--- `cmake -E tar` too, takes accented letters apart. So the bytes are read here.
daukle.plugin{ api = 1, uses = { "read", "write" } }

daukle.toolchain{ name = "reader", generate = function() return {} end }

local FIXED_TIME = 315532800
local BLOCK = 512

local function bytes_of(hex)
  return (hex:gsub("%s+", ""):gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end))
end

local function permissions(mode)
  local text = ""
  for shift = 8, 0, -1 do
    text = text .. ((mode >> shift) & 1 == 1 and ("xwr"):sub(shift % 3 + 1, shift % 3 + 1) or "-")
  end
  return text
end

local function line(member)
  local date = member.time == FIXED_TIME and "1980-Jan-1" or tostring(member.time)
  local target = member.target and " -> " .. member.target or ""
  return member.letter .. permissions(member.mode) .. " " .. member.owner .. " " .. date .. " " .. member.name .. target
end

local function text_at(bytes, start, length)
  return (bytes:sub(start, start + length - 1):gsub("\0.*", ""))
end

local function octal_at(bytes, start, length)
  return tonumber(text_at(bytes, start, length), 8)
end

local function pax_records(text)
  local records, at = {}, 1
  while at <= #text do
    local length = math.tointeger(tonumber(text:match("^%d+", at)))
    local key, value = text:sub(at, at + length - 2):match("^%d+ ([^=]+)=(.*)$")
    records[key], at = value, at + length
  end
  return records
end

local TAR_LETTERS = { ["0"] = "-", ["2"] = "l", ["5"] = "d" }

local function tar_member(bytes, at, records)
  local kind = bytes:sub(at + 156, at + 156)
  local names = text_at(bytes, at + 265, 32) .. text_at(bytes, at + 297, 32)
  return { letter = TAR_LETTERS[kind] or kind, mode = octal_at(bytes, at + 100, 8),
           owner = octal_at(bytes, at + 108, 8) .. "/" .. octal_at(bytes, at + 116, 8) .. names,
           time = octal_at(bytes, at + 136, 12), name = records.path or text_at(bytes, at, 100),
           target = kind == "2" and (records.linkpath or text_at(bytes, at + 157, 100)) or nil }
end

local function read_tar(bytes)
  local lines, at, records = {}, 1, {}
  while bytes:byte(at) ~= 0 do
    local size = octal_at(bytes, at + 124, 12)
    if bytes:sub(at + 156, at + 156) == "x" then
      records = pax_records(bytes:sub(at + BLOCK, at + BLOCK + size - 1))
    else
      lines[#lines + 1] = line(tar_member(bytes, at, records))
      records = {}
    end
    at = at + BLOCK + size + -size % BLOCK
  end
  return lines
end

local function extra_field(extra, wanted)
  local at = 1
  while at < #extra do
    local id, length = ("<I2I2"):unpack(extra, at)
    if id == wanted then return extra:sub(at + 4, at + 3 + length) end
    at = at + 4 + length
  end
end

local UNIX_OWNER, UNIX_TIME = 0x7875, 0x5455
local ZIP_LETTERS = { [8] = "-", [10] = "l", [4] = "d" }

local function stored_text(bytes, at, method, size)
  if method ~= 0 then error("a link's target is compressed", 0) end
  local name_length, extra_length = ("<I2I2"):unpack(bytes, at + 26)
  return bytes:sub(at + 30 + name_length + extra_length, at + 29 + name_length + extra_length + size)
end

local function zip_member(bytes, at)
  local method, clock, day, _, size = ("<I2I2I2I4I4"):unpack(bytes, at + 10)
  local name_length, extra_length = ("<I2I2"):unpack(bytes, at + 28)
  local attributes, offset = ("<I4I4"):unpack(bytes, at + 38)
  local mode = attributes >> 16
  local extra = bytes:sub(at + 46 + name_length, at + 45 + name_length + extra_length)
  local user, group = ("<xs1s1"):unpack(extra_field(extra, UNIX_OWNER))
  local time = ("<xi4"):unpack(extra_field(extra, UNIX_TIME))
  if clock ~= 0 or day ~= 33 then time = "dos " .. day .. " " .. clock end
  local letter = ZIP_LETTERS[mode >> 12] or "?"
  return { letter = letter, mode = mode, owner = ("<I4"):unpack(user) .. "/" .. ("<I4"):unpack(group), time = time,
           name = bytes:sub(at + 46, at + 45 + name_length),
           target = letter == "l" and stored_text(bytes, offset + 1, method, size) or nil }, at + 46 + name_length + extra_length
end

local function read_zip(bytes)
  local ending = #bytes - 21
  local count, _, offset = ("<I2I4I4"):unpack(bytes, ending + 10)
  local lines, at = {}, offset + 1
  for index = 1, count do
    local member
    member, at = zip_member(bytes, at)
    lines[index] = line(member)
  end
  return lines
end

daukle.task{
  name = "reader:list",
  run = function()
    local bytes = bytes_of(daukle.read("archive.hex"))
    local lines = bytes:sub(1, 2) == "PK" and read_zip(bytes) or read_tar(bytes)
    daukle.write{ path = "listing.txt", text = table.concat(lines, "\n") .. "\n" }
  end,
}
