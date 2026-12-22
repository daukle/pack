--- Puts a tar together from the headers Lua wrote and the files CMake laid out.
---
--- @implNote core reads and writes text only, so no byte of a tar can pass through Lua. The headers
--- go out as base64, which CMake's own unpacker reads (a tar of numbered pieces in the uuencode
--- form), and `cmake -E cat` joins the pieces and the files.

local recipe = daukle.require("lib/recipe")
local tar = daukle.require("lib/tar")

local LINE_BYTES = 57
--- A Windows command line holds 32767 characters, and one path may take a few hundred of them.
local COMMAND_BYTES = 8000

local function pieces_and_files(members)
  local pieces, files, pending = {}, {}, ""
  for _, member in ipairs(members) do
    pending = pending .. tar.header(member)
    if member.kind == "file" or member.kind == "program" then
      pieces[#pieces + 1], files[#files + 1] = pending, member.place
      pending = tar.padding(member.size)
    end
  end
  pieces[#pieces + 1] = pending .. tar.END
  return pieces, files
end

local function encoded(pieces)
  local parts = {}
  for index, piece in ipairs(pieces) do
    parts[index] = tar.header{ kind = "file", place = tostring(index), size = #piece } .. piece .. tar.padding(#piece)
  end
  local bytes = table.concat(parts) .. tar.END
  local lines = { "begin-base64 644 pieces" }
  for start = 1, #bytes, LINE_BYTES do
    lines[#lines + 1] = tar.base64(bytes:sub(start, start + LINE_BYTES - 1))
  end
  return table.concat(lines, "\n") .. "\n====\n"
end

local function joined_in_batches(piece_count, files)
  local batches, batch, length = {}, "", 0
  for index = 1, piece_count do
    local names = " " .. recipe.quote("pieces/" .. index)
    if files[index] ~= nil then names = names .. " " .. recipe.quote("files/" .. files[index]) end
    if length > 0 and length + #names > COMMAND_BYTES then
      batches[#batches + 1], batch, length = batch, "", 0
    end
    batch, length = batch .. names, length + #names
  end
  batches[#batches + 1] = batch
  return batches
end

local function join_line(names, output)
  return 'execute_process(COMMAND "${CMAKE_COMMAND}" -E cat' .. names .. "\n  OUTPUT_FILE " .. output
         .. ' WORKING_DIRECTORY "${CMAKE_CURRENT_LIST_DIR}" COMMAND_ERROR_IS_FATAL ANY)\n'
end

local function join_script(archive, piece_count, files)
  local lines = { "cmake_policy(VERSION 4.0)\n",
                  'file(ARCHIVE_EXTRACT INPUT "${CMAKE_CURRENT_LIST_DIR}/pieces.txt"',
                  ' DESTINATION "${CMAKE_CURRENT_LIST_DIR}/pieces")\n' }
  local parts = ""
  for index, names in ipairs(joined_in_batches(piece_count, files)) do
    lines[#lines + 1] = join_line(names, "pieces/part" .. index)
    parts = parts .. " pieces/part" .. index
  end
  lines[#lines + 1] = join_line(parts, "archive.tar")
  lines[#lines + 1] = recipe.set_line("NAME", archive.name .. ".tar.gz")
  lines[#lines + 1] = 'file(ARCHIVE_CREATE OUTPUT "${CMAKE_CURRENT_LIST_DIR}/../../${NAME}"\n'
                      .. '     PATHS "${CMAKE_CURRENT_LIST_DIR}/archive.tar" FORMAT raw COMPRESSION GZip)\n'
  return table.concat(lines)
end

--- Reads members.txt, which layout.cmake wrote: kind, size, place and a link's target on each line.
--- @implNote CMake ends a line with CR LF on Windows, and a CR kept here ends up in the header.
local function read_members(text)
  local members = {}
  for kind, size, place, target in text:gmatch("(%l+)\t(%d+)\t([^\t]*)\t([^\r\n]*)\r?\n") do
    members[#members + 1] = { kind = kind, size = math.tointeger(tonumber(size)), place = place, target = target }
  end
  return members
end

local function plan(archive, members_text)
  local members = tar.with_directories(read_members(members_text), archive.name)
  local pieces, files = pieces_and_files(members)
  return { pieces = encoded(pieces), join = join_script(archive, #pieces, files) }
end

return { plan = plan }
