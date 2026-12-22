--- Looks at what an archive's files are, with a CMake script that writes it down for Lua to judge.
---
--- @implNote core has no verb that reads a link, a file's size or whether it is a program, and on
--- Windows daukle.list answers in the ANSI code page while the manifest is UTF-8.

local script = daukle.require("lib/script")

local FUNCTIONS = [==[
cmake_path(SET PROJECT NORMALIZE "${DERIVED}/../../..")
file(REAL_PATH "${PROJECT}" PROJECT)
string(ASCII 1 SEMICOLON)
string(ASCII 2 OPENING)
string(ASCII 3 CLOSING)
string(ASCII 4 BACKSLASH)
string(ASCII 1 FIRST_CONTROL)
string(ASCII 31 LAST_CONTROL)

function(note number source name shown)
  if("${name}" MATCHES "[${FIRST_CONTROL}-${LAST_CONTROL}]")
    refuse("${LABEL}: a file of ${shown} has a control character in its name: rename it")
  endif()
  set(size 0)
  set(target "")
  if(IS_SYMLINK "${source}")
    set(kind link)
    file(READ_SYMLINK "${source}" target)
    if(CMAKE_HOST_WIN32)
      string(REPLACE "\\" "/" target "${target}")
    endif()
  else()
    file(SIZE "${source}" size)
    set(kind file)
    if(CMAKE_HOST_WIN32)
      file(READ "${source}" start LIMIT 2 HEX)
      if(start STREQUAL "2321")
        set(kind script)
      endif()
    elseif(IS_EXECUTABLE "${source}")
      set(kind program)
    endif()
  endif()
  file(APPEND "${HERE}/found.txt" "${number}\t${kind}\t${size}\t${name}\t${target}\n")
endfunction()

# A list splits at ";", not inside brackets and not after "\", so these are other characters while
# the names are one.
function(look_into number source shown)
  string(REGEX REPLACE "[[*?]" "[\\0]" pattern "${source}")
  file(GLOB_RECURSE names LIST_DIRECTORIES false "${pattern}/*")
  if("${names}" MATCHES "[${FIRST_CONTROL}-${LAST_CONTROL}]")
    refuse("${LABEL}: a file of ${shown} has a control character in its name: rename it")
  endif()
  if("${names}" STREQUAL "")
    return()
  endif()
  string(REPLACE ";${source}/" "\n" names ";${names}")
  string(REPLACE ";" "${SEMICOLON}" names "${names}")
  string(REPLACE "[" "${OPENING}" names "${names}")
  string(REPLACE "]" "${CLOSING}" names "${names}")
  string(REPLACE "\\" "${BACKSLASH}" names "${names}")
  string(REPLACE "\n" ";" names "${names}")
  foreach(name IN LISTS names)
    if(NOT name STREQUAL "")
      string(REPLACE "${SEMICOLON}" ";" name "${name}")
      string(REPLACE "${OPENING}" "[" name "${name}")
      string(REPLACE "${CLOSING}" "]" name "${name}")
      string(REPLACE "${BACKSLASH}" "\\" name "${name}")
      if(NOT EXISTS "${source}/${name}" AND NOT IS_SYMLINK "${source}/${name}")
        refuse("${LABEL}: \"${name}\" of ${shown} cannot be read")
      endif()
      note(${number} "${source}/${name}" "${name}" "${shown}")
    endif()
  endforeach()
endfunction()

# An excluded folder without a file shows in no list of files, and is not a misspelled one.
function(look_for_an_empty_folder number source name)
  cmake_path(ABSOLUTE_PATH source BASE_DIRECTORY "${DERIVED}" NORMALIZE)
  if(IS_DIRECTORY "${source}/${name}")
    string(REGEX REPLACE "[[*?]" "[\\0]" pattern "${source}/${name}")
    file(GLOB_RECURSE files LIST_DIRECTORIES false "${pattern}/*")
    if("${files}" STREQUAL "")
      file(APPEND "${HERE}/found.txt" "${number}\temptyfolder\t0\t${name}\t\n")
    endif()
  endif()
endfunction()

function(refuse_outside_the_project source shown)
  cmake_path(GET source PARENT_PATH folder)
  file(REAL_PATH "${folder}" folder)
  cmake_path(IS_PREFIX PROJECT "${folder}" NORMALIZE inside)
  if(NOT inside)
    refuse("${LABEL}: ${shown} leads out of the project through a link")
  endif()
endfunction()

function(look number source shown)
  cmake_path(ABSOLUTE_PATH source BASE_DIRECTORY "${DERIVED}" NORMALIZE)
  if(NOT EXISTS "${source}" AND NOT IS_SYMLINK "${source}")
    refuse("${LABEL}: ${shown} is not there. A file another task builds needs that task in dependsOn of \"${TASK}\"")
  endif()
  refuse_outside_the_project("${source}" "${shown}")
  if(IS_DIRECTORY "${source}" AND NOT IS_SYMLINK "${source}")
    file(APPEND "${HERE}/found.txt" "${number}\tdirectory\t0\t\t\n")
    look_into(${number} "${source}" "${shown}")
  else()
    note(${number} "${source}" "" "${shown}")
  endif()
endfunction()

file(WRITE "${HERE}/found.txt" "")
]==]

local function shown(file)
  return '"' .. file.path .. '"' .. file.owner
end

local function write(archive, task)
  local lines = { script.HEAD, script.set_line("LABEL", archive.label), script.set_line("TASK", task), FUNCTIONS }
  for index, file in ipairs(archive.files) do
    lines[#lines + 1] = "look(" .. index .. " " .. script.quote(file.source) .. " " .. script.quote(shown(file)) .. ")\n"
    for _, excluded in ipairs(file.exclude) do
      lines[#lines + 1] = "look_for_an_empty_folder(" .. index .. " " .. script.quote(file.source) .. " "
                          .. script.quote(excluded) .. ")\n"
    end
  end
  return table.concat(lines)
end

--- @implNote CMake ends a line with CR LF on Windows, and a CR kept here ends up in the archive.
local function read(text)
  local found = {}
  for number, kind, size, name, target in text:gmatch("(%d+)\t(%l+)\t(%d+)\t([^\t]*)\t([^\r\n]*)\r?\n") do
    found[#found + 1] = { number = math.tointeger(tonumber(number)), kind = kind,
                          size = math.tointeger(tonumber(size)), name = name, target = target }
  end
  return found
end

return { write = write, read = read }
