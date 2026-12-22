--- Writes the parts of a tar that are not a file's own bytes: headers, padding and the end.
---
--- @implNote CMake writes the name of the building account into a tar and has no switch against it,
--- so the headers are written here, where they are also the same on every system.

local BLOCK = 512
local END = ("\0"):rep(2 * BLOCK)
local NAME_BYTES = 100
local LARGEST_SIZE = tonumber("77777777777", 8)
--- 1980-01-01 00:00 UTC, the time the zip carries too.
local TIME = 315532800

local MODES = { file = 420, program = 493, directory = 493, link = 511, extension = 420 }
local TYPES = { file = "0", program = "0", directory = "5", link = "2", extension = "x" }

local function padding(size)
  return ("\0"):rep(-size % BLOCK)
end

local function field(text, width)
  return text .. ("\0"):rep(width - #text)
end

local function octal(value, width)
  return string.format("%0" .. (width - 1) .. "o", value) .. "\0"
end

local function checksum_of(header)
  local sum = 0
  for index = 1, #header do sum = sum + header:byte(index) end
  return sum
end

local function plain_name(text)
  return (text:gsub("[\128-\255]", "_"):sub(1, NAME_BYTES))
end

local function block(kind, name, size, target)
  local start = field(plain_name(name), NAME_BYTES) .. octal(MODES[kind], 8) .. octal(0, 8) .. octal(0, 8)
                .. octal(size, 12) .. octal(TIME, 12)
  local rest = TYPES[kind] .. field(plain_name(target), NAME_BYTES) .. "ustar\0" .. "00"
  rest = field(rest, BLOCK - #start - 8)
  local sum = checksum_of(start) + checksum_of(rest) + 8 * (" "):byte()
  return start .. string.format("%06o", sum) .. "\0 " .. rest
end

--- One record of a pax extended header, whose length counts the digits it is written in.
local function record(key, value)
  local text = " " .. key .. "=" .. value .. "\n"
  local length = #text + #tostring(#text)
  if #tostring(length) + #text ~= length then length = length + 1 end
  return length .. text
end

local function needs_a_record(text)
  return #text > NAME_BYTES or text:find("[\128-\255]") ~= nil
end

local function extension_of(member, target)
  local records = ""
  if needs_a_record(member.place) then records = records .. record("path", member.place) end
  if needs_a_record(target) then records = records .. record("linkpath", target) end
  if member.size > LARGEST_SIZE then records = records .. record("size", string.format("%d", member.size)) end
  if records == "" then return "" end
  return block("extension", "PaxHeaders/" .. member.place, #records, "") .. records .. padding(#records)
end

local function header(member)
  local target = member.target or ""
  local size = member.size > LARGEST_SIZE and 0 or member.size
  return extension_of(member, target) .. block(member.kind, member.place, size, target)
end

local function folders_above(place)
  local folders = {}
  for ending in place:gmatch("()/") do folders[#folders + 1] = place:sub(1, ending) end
  return folders
end

--- The members below the folder `top`, or below none where it is empty, with every folder they need, in the order of their bytes.
local function with_directories(members, top)
  local all, added = {}, {}
  for _, member in ipairs(members) do
    local place = top == "" and member.place or top .. "/" .. member.place
    for _, folder in ipairs(folders_above(place)) do
      if not added[folder] then all[#all + 1] = { kind = "directory", place = folder, size = 0 } end
      added[folder] = true
    end
    all[#all + 1] = { kind = member.kind, place = place, size = member.size, target = member.target,
                       source = member.source, shown = member.shown }
  end
  table.sort(all, function(one, other) return one.place < other.place end)
  return all
end

local DIGITS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function base64_digit(bits, shift)
  local index = (bits >> shift) & 63
  return DIGITS:sub(index + 1, index + 1)
end

local function base64(bytes)
  local groups = {}
  for index = 1, #bytes, 3 do
    local one, two, three = bytes:byte(index, index + 2)
    local bits = one << 16 | (two or 0) << 8 | (three or 0)
    groups[#groups + 1] = base64_digit(bits, 18) .. base64_digit(bits, 12)
                          .. (two and base64_digit(bits, 6) or "=") .. (three and base64_digit(bits, 0) or "=")
  end
  return table.concat(groups)
end

return { header = header, padding = padding, with_directories = with_directories, base64 = base64, END = END }
