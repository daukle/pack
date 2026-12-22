--- Keeps the folder a publisher reads from: no earlier archive in it, and new ones only once all are whole.

local script = daukle.require("lib/script")

--- @implNote runs before anything can fail, so a refused run leaves nothing a publish could take.
local CLEAR = script.HEAD .. [==[
file(REMOVE_RECURSE "${DERIVED}/recipes")
string(REGEX REPLACE "[[*?]" "[\\0]" pattern "${DERIVED}")
file(GLOB earlier LIST_DIRECTORIES false "${pattern}/*.zip" "${pattern}/*.tar.gz")
foreach(archive IN LISTS earlier)
  file(REMOVE "${archive}")
  if(EXISTS "${archive}")
    refuse("the earlier archive ${archive} cannot be deleted")
  endif()
endforeach()
]==]

local PLACE = [==[
function(place number result name)
  file(RENAME "${DERIVED}/recipes/${number}/${result}" "${DERIVED}/${name}" RESULT failure)
  if(NOT failure STREQUAL "0")
    foreach(placed IN LISTS ALL)
      file(REMOVE "${DERIVED}/${placed}")
    endforeach()
    refuse("${name} cannot be put into ${DERIVED}: ${failure}")
  endif()
endfunction()

]==]

local function place(archives, warnings)
  local all, lines = {}, {}
  for index, archive in ipairs(archives) do
    local name = script.quote(archive.name .. "." .. archive.format)
    all[index] = " " .. name
    lines[index] = "place(" .. index .. " archive." .. archive.format .. " " .. name .. ")\n"
  end
  for _, warning in ipairs(warnings) do
    lines[#lines + 1] = "message(NOTICE " .. script.quote("warning: " .. warning) .. ")\n"
  end
  return script.HEAD .. "set(ALL" .. table.concat(all) .. ")\n" .. PLACE .. table.concat(lines)
end

return { CLEAR = CLEAR, place = place }
