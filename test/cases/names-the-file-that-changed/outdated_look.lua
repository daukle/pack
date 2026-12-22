local look = daukle.require("lib/true_look")

local function read(text)
  local found = look.read(text)
  found[2].size, found[3].size = found[3].size, found[2].size
  return found
end

return { write = look.write, read = read }
