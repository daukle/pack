daukle.plugin{ api = 3, uses = { "provision", "exec", "write", "read" } }

local selection = daukle.require("lib/selection")
local recipe = daukle.require("lib/recipe")
local assembly = daukle.require("lib/assembly")
local cmake = daukle.require("lib/cmake")

--- 1980-01-01 00:00 UTC, the earliest time a zip can hold. A zip holds local time, hence the zone.
local FIXED_TIME = { SOURCE_DATE_EPOCH = "315532800", TZ = "UTC0" }

local function raise(problem)
  if problem ~= nil then error(problem, 0) end
end

local function provision_tools(host)
  local pick, problem = cmake.for_host(host)
  raise(problem)
  local root = daukle.provision{ url = pick.url, sha256 = pick.sha256, as = "cmake " .. pick.version }
  return { cmake = root:tool(pick.tools .. "cmake" .. pick.suffix),
           cpack = root:tool(pick.tools .. "cpack" .. pick.suffix) }
end

local function recipe_folder(context, archive, index)
  local folder = { path = "recipes/" .. index }
  function folder.write(name, text) daukle.write{ path = folder.path .. "/" .. name, text = text } end
  function folder.read(name)
    return daukle.read("build/daukle/" .. context.toolchain.name .. "/" .. folder.path .. "/" .. name)
  end
  function folder.run(tool, argv)
    folder.write("problem.txt", "")
    local result = daukle.exec(tool, argv, { check = false, capture = true, env = FIXED_TIME })
    local problem = folder.read("problem.txt")
    if problem ~= "" then raise(problem) end
    if result.code ~= 0 then raise(archive.label .. " could not be packed: " .. result.stderr) end
  end
  return folder
end

local function pack_a_zip(tools, archive, folder)
  folder.write("zip.cmake", recipe.zip_configuration(archive))
  folder.run(tools.cpack, { "--config", folder.path .. "/zip.cmake" })
end

local function pack_a_tar(tools, archive, folder)
  folder.run(tools.cmake, { "-E", "rm", "-rf", folder.path .. "/files", folder.path .. "/pieces" })
  folder.run(tools.cmake, { "-P", folder.path .. "/layout.cmake" })
  local plan = assembly.plan(archive, folder.read("members.txt"))
  folder.write("pieces.txt", plan.pieces)
  folder.write("join.cmake", plan.join)
  folder.run(tools.cmake, { "-P", folder.path .. "/join.cmake" })
end

local PACKERS = { ["zip"] = pack_a_zip, ["tar.gz"] = pack_a_tar }

daukle.toolchain{ name = "pack", generate = function() return {} end }

daukle.task{
  name = "pack:archives",
  run = function(context)
    local archives, problem = selection.read{ name = context.toolchain.name, config = context.toolchain.config,
                                              version = context.version, host = context.host, root = context.root }
    raise(problem)
    local tools = provision_tools(context.host)
    for index, archive in ipairs(archives) do
      local folder = recipe_folder(context, archive, index)
      folder.write("layout.cmake", recipe.layout(archive, context.name))
      PACKERS[archive.format](tools, archive, folder)
    end
  end,
}
