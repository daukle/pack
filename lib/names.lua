--- What a name may not be, because the archive could not be unpacked on another system.

local DEVICES = { con = true, prn = true, aux = true, nul = true }
for number = 1, 9 do DEVICES["com" .. number], DEVICES["lpt" .. number] = true, true end

local function is_a_device(name)
  return DEVICES[name:match("^[^.]*"):gsub(" +$", ""):lower()] == true
end

--- Whether a path has a part Windows refuses, or silently shortens or writes to a device.
local function windows_cannot_hold(path)
  if path:find('[<>:"|?*\\]') ~= nil or (path .. "/"):find("[. ]/") ~= nil then return true end
  for name in path:gmatch("[^/]+") do
    if is_a_device(name) then return true end
  end
  return false
end

return { windows_cannot_hold = windows_cannot_hold }
