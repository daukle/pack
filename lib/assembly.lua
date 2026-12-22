--- Puts a tar together from the headers Lua wrote and the project's files.
---
--- @implNote core reads and writes text only, so no byte of a tar can pass through Lua. The headers
--- go out as base64, which CMake's own unpacker reads (a tar of numbered pieces in the uuencode
--- form), and `cmake -E cat` joins the pieces and the files.

local script = daukle.require("lib/script")
local tar = daukle.require("lib/tar")

local LINE_BYTES = 57
--- A Windows command line holds 32767 characters, and one path may take a few hundred of them.
local COMMAND_BYTES = 8000

local function pieces_and_files(members)
  local pieces, files, pending, bytes = {}, {}, "", 0
  for _, member in ipairs(members) do
    pending = pending .. tar.header(member)
    if member.kind == "file" or member.kind == "program" then
      pieces[#pieces + 1], files[#files + 1] = pending, member
      bytes = bytes + #pending + member.size
      pending = tar.padding(member.size)
    end
  end
  pieces[#pieces + 1] = pending .. tar.END
  return pieces, files, bytes + #pieces[#pieces]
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

local function joined_in_batches(folder, piece_count, files)
  local batches, batch, length = {}, "", 0
  for index = 1, piece_count do
    local names = " " .. folder .. "/pieces/" .. index
    if files[index] ~= nil then names = names .. " " .. script.quote(files[index].source) end
    if length > 0 and length + #names > COMMAND_BYTES then
      batches[#batches + 1], batch, length = batch, "", 0
    end
    batch, length = batch .. names, length + #names
  end
  batches[#batches + 1] = batch
  return batches
end

local function join_line(names, output)
  return 'execute_process(COMMAND "${CMAKE_COMMAND}" -E cat' .. names .. '\n  OUTPUT_FILE "${HERE}/' .. output
         .. '" WORKING_DIRECTORY "${DERIVED}" COMMAND_ERROR_IS_FATAL ANY)\n'
end

--- @implNote sizes are asked again once the files are joined: two that changed can leave the total as it was.
local CHECK_SIZE = [==[
function(check_size source size shown)
  if(EXISTS "${DERIVED}/${source}")
    file(SIZE "${DERIVED}/${source}" now)
  endif()
  if(NOT "${now}" STREQUAL size)
    refuse("${LABEL}: ${shown} changed while it was packed")
  endif()
endfunction()

]==]

local function check_line(member)
  return "check_size(" .. script.quote(member.source) .. string.format(" %d ", member.size)
         .. script.quote(member.shown) .. ")\n"
end

local function join_script(archive, folder, piece_count, files, bytes)
  local lines = { script.HEAD, script.set_line("LABEL", archive.label), CHECK_SIZE,
                  'file(ARCHIVE_EXTRACT INPUT "${HERE}/pieces.txt" DESTINATION "${HERE}/pieces")\n' }
  local parts = ""
  for index, names in ipairs(joined_in_batches(folder, piece_count, files)) do
    lines[#lines + 1] = join_line(names, "pieces/part" .. index)
    parts = parts .. " " .. folder .. "/pieces/part" .. index
  end
  lines[#lines + 1] = join_line(parts, "archive.tar")
  for _, member in ipairs(files) do lines[#lines + 1] = check_line(member) end
  lines[#lines + 1] = 'file(SIZE "${HERE}/archive.tar" size)\nif(NOT size EQUAL ' .. string.format("%d", bytes) .. ")\n"
                      .. '  refuse("${LABEL}: a file changed while it was packed")\nendif()\n'
  lines[#lines + 1] = 'file(ARCHIVE_CREATE OUTPUT "${HERE}/archive.tar.gz" PATHS "${HERE}/archive.tar"'
                      .. " FORMAT raw COMPRESSION GZip)\n"
  return table.concat(lines)
end

local function plan(archive, members, folder)
  local pieces, files, bytes = pieces_and_files(tar.with_directories(members, archive.folder))
  return { pieces = encoded(pieces), join = join_script(archive, folder, #pieces, files, bytes) }
end

return { plan = plan }
