daukle.plugin{ api = 3, uses = { "provision", "exec", "write", "read" } }

local selection = daukle.require("lib/selection")
local look = daukle.require("lib/look")
local contents = daukle.require("lib/contents")
local assembly = daukle.require("lib/assembly")
local zip = daukle.require("lib/zip")
local output = daukle.require("lib/output")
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

--- A folder of the derived directory whose scripts are run, and which carries back why one refused.
local function script_folder(context, tools, path)
  local folder = { path = path }
  function folder.write(name, text) daukle.write{ path = path .. "/" .. name, text = text } end
  function folder.read(name)
    return daukle.read("build/daukle/" .. context.toolchain.name .. "/" .. path .. "/" .. name)
  end
  local function run(tool, argv, capture)
    folder.write("problem.txt", "")
    local result = daukle.exec(tool, argv, { check = false, capture = capture, env = FIXED_TIME })
    local problem = folder.read("problem.txt")
    if problem ~= "" then raise(problem) end
    if result.code ~= 0 then raise("CMake failed: " .. (result.stderr or "see above")) end
  end
  function folder.run(name, text, shown)
    folder.write(name, text)
    run(tools.cmake, { "-P", path .. "/" .. name }, not shown)
  end
  function folder.run_cpack(name) run(tools.cpack, { "--config", path .. "/" .. name }, true) end
  return folder
end

local PACKERS = {
  ["zip"] = function(folder, archive, members, host)
    folder.write("lay.cmake", zip.lay(archive, members, host))
    folder.write("zip.cmake", zip.CONFIGURATION)
    folder.run_cpack("zip.cmake")
  end,
  ["tar.gz"] = function(folder, archive, members)
    local plan = assembly.plan(archive, members, folder.path)
    folder.write("pieces.txt", plan.pieces)
    folder.run("join.cmake", plan.join)
  end,
}

local function pack(folder, archive, context, warnings)
  folder.run("look.cmake", look.write(archive, context.name))
  local judged, problem = contents.judge(archive, look.read(folder.read("found.txt")), context.host)
  raise(problem)
  PACKERS[archive.format](folder, archive, judged.members, context.host)
  for _, warning in ipairs(judged.warnings) do warnings[#warnings + 1] = archive.label .. ": " .. warning end
end

daukle.toolchain{ name = "pack", generate = function() return {} end }

daukle.task{
  name = "pack:archives",
  run = function(context)
    local tools = provision_tools(context.host)
    script_folder(context, tools, "steps/clear").run("clear.cmake", output.CLEAR)

    local archives, problem = selection.read{ name = context.toolchain.name, config = context.toolchain.config,
                                              version = context.version, host = context.host, root = context.root }
    raise(problem)
    local warnings = {}
    for index, archive in ipairs(archives) do
      pack(script_folder(context, tools, "recipes/" .. index), archive, context, warnings)
    end
    script_folder(context, tools, "steps/place").run("place.cmake", output.place(archives, warnings), true)
  end,
}
