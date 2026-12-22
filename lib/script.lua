--- Writes CMake code around text of the user's.

--- A CMake bracket argument, the one form in which CMake reads every character as itself.
local function quote(text)
  local level = "="
  while (text .. "]"):find("]" .. level .. "]", 1, true) ~= nil do level = level .. "=" end
  return "[" .. level .. "[" .. text .. "]" .. level .. "]"
end

local function set_line(name, value)
  return "set(" .. name .. " " .. quote(value) .. ")\n"
end

--- The head of every script: DERIVED is the toolchain's own directory, HERE the script's, and
--- refuse() leaves its reason in the file the plugin reads.
local HEAD = [==[
cmake_policy(VERSION 4.0)
set(HERE "${CMAKE_CURRENT_LIST_DIR}")
cmake_path(SET DERIVED NORMALIZE "${HERE}/../..")
string(REGEX REPLACE "/$" "" DERIVED "${DERIVED}")

function(refuse text)
  file(WRITE "${HERE}/problem.txt" "${text}")
  message(FATAL_ERROR " ${text}")
endfunction()

]==]

return { quote = quote, set_line = set_line, HEAD = HEAD }
