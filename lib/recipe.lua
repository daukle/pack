--- Writes the CMake script that lays an archive's files out, and the configuration cpack zips them by.
---
--- @implNote the files are looked at and copied by that CMake script and not by Lua, because core
--- has no verb that copies a file, reads a link or asks whether a file is a program, and on Windows
--- daukle.list answers in the ANSI code page while the manifest is UTF-8.

local STAGING = [==[
cmake_policy(VERSION 4.0)

function(refuse text)
  file(WRITE "${HERE}/problem.txt" "${LABEL}: ${text}")
  message(FATAL_ERROR " ${text}")
endfunction()

function(note_member kind size place target)
  if("${place}${target}" MATCHES "[\t\r\n]")
    refuse("\"${place}\" has a control character in its name")
  endif()
  file(APPEND "${HERE}/members.txt" "${kind}\t${size}\t${place}\t${target}\n")
endfunction()

function(join_place folder name result)
  if(folder STREQUAL "")
    set(${result} "${name}" PARENT_SCOPE)
  else()
    set(${result} "${folder}/${name}" PARENT_SCOPE)
  endif()
endfunction()

function(claim_place shown place)
  string(TOLOWER "${place}" key)
  string(SHA1 key "${key}")
  get_property(taken GLOBAL PROPERTY "place_${key}")
  if(NOT "${taken}" STREQUAL "")
    refuse("${taken} and ${shown} would both be \"${place}\", which one file system or another holds as one file")
  endif()
  set_property(GLOBAL PROPERTY "place_${key}" "${shown}")
  cmake_path(GET place PARENT_PATH folder)
  file(MAKE_DIRECTORY "${TOP}/${folder}" RESULT failure)
  if(NOT failure STREQUAL "0" OR EXISTS "${TOP}/${place}" OR IS_SYMLINK "${TOP}/${place}")
    refuse("${shown} cannot be placed at \"${place}\": another file is there or above it")
  endif()
endfunction()

function(place_file source shown place)
  claim_place("${shown}" "${place}")
  file(COPY_FILE "${source}" "${TOP}/${place}" RESULT failure)
  if(NOT failure STREQUAL "0")
    refuse("${shown} cannot be copied: ${failure}")
  endif()
  set(permissions OWNER_READ OWNER_WRITE GROUP_READ WORLD_READ)
  set(kind file)
  # On Windows every readable file is IS_EXECUTABLE.
  if((CMAKE_HOST_WIN32 AND place MATCHES "\\.[Ee][Xx][Ee]$") OR (NOT CMAKE_HOST_WIN32 AND IS_EXECUTABLE "${source}"))
    set(kind program)
    list(APPEND permissions OWNER_EXECUTE GROUP_EXECUTE WORLD_EXECUTE)
  endif()
  file(CHMOD "${TOP}/${place}" PERMISSIONS ${permissions})
  file(SIZE "${TOP}/${place}" size)
  note_member(${kind} ${size} "${place}" "")
endfunction()

function(with_slashes target result)
  if(CMAKE_HOST_WIN32)
    string(REPLACE "\\" "/" target "${target}")
  endif()
  set(${result} "${target}" PARENT_SCOPE)
endfunction()

function(place_link source shown place)
  claim_place("${shown}" "${place}")
  file(READ_SYMLINK "${source}" target)
  # Windows links to a file and to a folder differently, and CMake looks from its working directory which it is.
  cmake_path(GET place PARENT_PATH folder)
  execute_process(COMMAND "${CMAKE_COMMAND}" -E create_symlink "${target}" "${TOP}/${place}"
                  WORKING_DIRECTORY "${TOP}/${folder}" RESULT_VARIABLE failure ERROR_VARIABLE reason)
  if(NOT failure STREQUAL "0")
    refuse("${shown} is a link, and this account may not create one here: ${reason}")
  endif()
  with_slashes("${target}" target)
  note_member(link 0 "${place}" "${target}")
endfunction()

function(check_link shown place)
  file(READ_SYMLINK "${TOP}/${place}" target)
  file(REAL_PATH "${TOP}" top)
  file(REAL_PATH "${TOP}/${place}" reached)
  cmake_path(IS_PREFIX top "${reached}" NORMALIZE inside)
  if(NOT inside OR NOT EXISTS "${TOP}/${place}" OR IS_ABSOLUTE "${target}")
    with_slashes("${target}" target)
    refuse("${shown} is a link to \"${target}\", which leads to nothing in the archive")
  endif()
endfunction()

function(take_one pass source shown place)
  if(IS_SYMLINK "${source}")
    if(pass STREQUAL "links")
      place_link("${source}" "${shown}" "${place}")
    elseif(pass STREQUAL "check")
      check_link("${shown}" "${place}")
    endif()
  elseif(pass STREQUAL "files")
    place_file("${source}" "${shown}" "${place}")
  endif()
endfunction()

function(take_directory pass source path owner place)
  string(REGEX REPLACE "[[*?]" "[\\0]" pattern "${source}")
  file(GLOB_RECURSE names LIST_DIRECTORIES false RELATIVE "${source}" "${pattern}/*")
  if("${names}" STREQUAL "")
    refuse("\"${path}\"${owner} is a directory with no file in it")
  endif()
  foreach(name IN LISTS names)
    if(NOT EXISTS "${source}/${name}" AND NOT IS_SYMLINK "${source}/${name}")
      refuse("\"${path}\"${owner} holds a file whose name has a \";\" or a lone bracket, so name its files one by one")
    endif()
    join_place("${place}" "${name}" inner)
    take_one(${pass} "${source}/${name}" "\"${path}/${name}\"${owner}" "${inner}")
  endforeach()
endfunction()

function(take pass source path owner place)
  cmake_path(ABSOLUTE_PATH source BASE_DIRECTORY "${DERIVED}" NORMALIZE)
  if(IS_DIRECTORY "${source}" AND NOT IS_SYMLINK "${source}")
    take_directory(${pass} "${source}" "${path}" "${owner}" "${place}")
  elseif(NOT EXISTS "${source}" AND NOT IS_SYMLINK "${source}")
    refuse("\"${path}\"${owner} is not there. A file another task builds needs that task in dependsOn of \"${TASK}\"")
  elseif(place STREQUAL "")
    refuse("\"${path}\"${owner} is a file, and only a directory can be placed at \".\"")
  else()
    take_one(${pass} "${source}" "\"${path}\"${owner}" "${place}")
  endif()
endfunction()
]==]

local FINISH = [==[

file(MAKE_DIRECTORY "${TOP}")
file(WRITE "${HERE}/members.txt" "")
foreach(pass IN ITEMS files links check)
  take_all(${pass})
endforeach()
file(CHMOD_RECURSE "${TOP}" DIRECTORY_PERMISSIONS
     OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE)
]==]

--- A CMake bracket argument, the one form in which CMake reads every character as itself.
local function quote(text)
  local level = "="
  while (text .. "]"):find("]" .. level .. "]", 1, true) ~= nil do level = level .. "=" end
  return "[" .. level .. "[" .. text .. "]" .. level .. "]"
end

local function set_line(name, value)
  return "set(" .. name .. " " .. quote(value) .. ")\n"
end

local function zip_configuration(archive)
  return set_line("CPACK_GENERATOR", "ZIP")
    .. set_line("CPACK_PACKAGE_FILE_NAME", archive.name)
    .. set_line("CPACK_PACKAGE_NAME", "archive")
    .. set_line("CPACK_PACKAGE_VERSION", "1")
    .. set_line("CPACK_PACKAGE_VENDOR", "daukle")
    .. set_line("CPACK_PACKAGE_DESCRIPTION", "archive")
    .. set_line("CPACK_PACKAGE_DESCRIPTION_SUMMARY", "archive")
    .. set_line("CPACK_INCLUDE_TOPLEVEL_DIRECTORY", "OFF")
    .. 'set(CPACK_INSTALL_SCRIPT "${CMAKE_CURRENT_LIST_DIR}/layout.cmake")\n'
    .. 'cmake_path(SET CPACK_PACKAGE_DIRECTORY NORMALIZE "${CMAKE_CURRENT_LIST_DIR}/../..")\n'
end

local function take_line(file)
  return "  take(${pass} " .. quote(file.source) .. " " .. quote(file.path) .. " " .. quote(file.owner) .. " "
         .. quote(file.place) .. ")\n"
end

local function layout(archive, task)
  local top = archive.format == "zip" and "${CMAKE_INSTALL_PREFIX}" or "${CMAKE_CURRENT_LIST_DIR}/files"
  local lines = { STAGING, "\n", set_line("LABEL", archive.label), set_line("TASK", task),
                  'set(HERE "${CMAKE_CURRENT_LIST_DIR}")\n',
                  'cmake_path(SET DERIVED NORMALIZE "${HERE}/../..")\n',
                  set_line("TOP", archive.name), 'string(PREPEND TOP "' .. top .. '/")\n',
                  "\nfunction(take_all pass)\n" }
  for _, file in ipairs(archive.files) do lines[#lines + 1] = take_line(file) end
  lines[#lines + 1] = "endfunction()\n"
  lines[#lines + 1] = FINISH
  return table.concat(lines)
end

return { quote = quote, set_line = set_line, zip_configuration = zip_configuration, layout = layout }
