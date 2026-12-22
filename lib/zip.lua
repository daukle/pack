--- Writes a zip: cpack's configuration, and the script cpack runs to lay the files out in its folder.

local script = daukle.require("lib/script")

local FUNCTIONS = [==[
function(make_room place shown)
  cmake_path(GET place PARENT_PATH folder)
  file(MAKE_DIRECTORY "${CMAKE_INSTALL_PREFIX}/${folder}")
  if(EXISTS "${CMAKE_INSTALL_PREFIX}/${place}" OR IS_SYMLINK "${CMAKE_INSTALL_PREFIX}/${place}")
    refuse("${LABEL}: ${shown} is at \"${place}\", and this file system takes that for a name another file has")
  endif()
endfunction()

function(lay_file source shown place)
  make_room("${place}" "${shown}")
  file(COPY_FILE "${DERIVED}/${source}" "${CMAKE_INSTALL_PREFIX}/${place}" RESULT failure)
  if(NOT failure STREQUAL "0")
    refuse("${LABEL}: ${shown} cannot be copied: ${failure}")
  endif()
  file(CHMOD "${CMAKE_INSTALL_PREFIX}/${place}" PERMISSIONS ${ARGN})
endfunction()

# Windows links to a file and to a folder differently, CMake looks from its working directory which
# it is, and such a link works with "\" only.
function(lay_link target shown place)
  make_room("${place}" "${shown}")
  cmake_path(GET place PARENT_PATH folder)
  file(TO_NATIVE_PATH "${target}" target)
  execute_process(COMMAND "${CMAKE_COMMAND}" -E create_symlink "${target}" "${CMAKE_INSTALL_PREFIX}/${place}"
                  WORKING_DIRECTORY "${CMAKE_INSTALL_PREFIX}/${folder}" RESULT_VARIABLE failure ERROR_VARIABLE reason)
  if(NOT failure STREQUAL "0")
    refuse("${LABEL}: ${shown} is a link, and this account may not create one here: ${reason}")
  endif()
  if(LINK_MODE_COMMAND)
    execute_process(COMMAND ${LINK_MODE_COMMAND} "${CMAKE_INSTALL_PREFIX}/${place}" COMMAND_ERROR_IS_FATAL ANY)
  endif()
endfunction()

]==]

local FINISH = [==[
file(CHMOD_RECURSE "${CMAKE_INSTALL_PREFIX}" DIRECTORY_PERMISSIONS
     OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE)
]==]

local PERMISSIONS = {
  file = " OWNER_READ OWNER_WRITE GROUP_READ WORLD_READ",
  program = " OWNER_READ OWNER_WRITE OWNER_EXECUTE GROUP_READ GROUP_EXECUTE WORLD_READ WORLD_EXECUTE",
}

--- @implNote only macOS gives a link permissions of its own, less what the umask takes, and CMake's
--- file(CHMOD) follows a link. Its own chmod does not with -h.
local function link_mode_line(host)
  return "set(LINK_MODE_COMMAND" .. (host.os == "macos" and " /bin/chmod -h 777" or "") .. ")\n"
end

local CONFIGURATION = [==[
set(CPACK_GENERATOR ZIP)
set(CPACK_PACKAGE_FILE_NAME archive)
set(CPACK_PACKAGE_NAME archive)
set(CPACK_PACKAGE_VERSION 1)
set(CPACK_PACKAGE_VENDOR daukle)
set(CPACK_PACKAGE_DESCRIPTION archive)
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY archive)
set(CPACK_INCLUDE_TOPLEVEL_DIRECTORY OFF)
set(CPACK_PACKAGE_DIRECTORY "${CMAKE_CURRENT_LIST_DIR}")
set(CPACK_INSTALL_SCRIPT "${CMAKE_CURRENT_LIST_DIR}/lay.cmake")
]==]

local function lay_line(archive, member)
  local place = archive.folder == "" and member.place or archive.folder .. "/" .. member.place
  local ending = " " .. script.quote(member.shown) .. " " .. script.quote(place)
  if member.kind == "link" then return "lay_link(" .. script.quote(member.target) .. ending .. ")\n" end
  return "lay_file(" .. script.quote(member.source) .. ending .. PERMISSIONS[member.kind] .. ")\n"
end

local function lay(archive, members, host)
  local files, links = {}, {}
  for _, member in ipairs(members) do
    local lines = member.kind == "link" and links or files
    lines[#lines + 1] = lay_line(archive, member)
  end
  return script.HEAD .. script.set_line("LABEL", archive.label) .. link_mode_line(host) .. FUNCTIONS
         .. table.concat(files) .. table.concat(links) .. FINISH
end

return { lay = lay, CONFIGURATION = CONFIGURATION }
