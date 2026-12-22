--- Reads what the manifest wants packed: each archive's name, format and files.
--- Answers a problem instead of raising, because the sandbox has no pcall for a test to catch it.

local names = daukle.require("lib/names")

local PLACEHOLDERS = "{version}, {os} and {arch}"
local ARCHIVE_KEYS = { name = true, format = true, folder = true, files = true }
local FILE_KEYS = { path = true, as = true, toolchain = true, exclude = true, program = true }
local FORMATS = { ["zip"] = true, ["tar.gz"] = true }

local function unknown_key(where, table_of, known)
  local unknown = {}
  for key in pairs(table_of) do
    if not known[key] then unknown[#unknown + 1] = tostring(key) end
  end
  if #unknown == 0 then return nil end
  table.sort(unknown)
  local taken = {}
  for key in pairs(known) do taken[#taken + 1] = key end
  table.sort(taken)
  return where .. ' has no "' .. unknown[1] .. '". It takes ' .. table.concat(taken, ", ")
end

local function interpolate(where, template, request)
  local values = { version = request.version, os = request.host.os, arch = request.host.arch }
  local unknown
  local text = template:gsub("{([^{}]*)}", function(name)
    if values[name] == nil then unknown = unknown or name end
    return values[name]
  end)
  if unknown == nil then return text end
  return nil, where .. ' holds "' .. template .. '", and there is no {' .. unknown .. "}: " .. PLACEHOLDERS
              .. " are what a name takes"
end

local function leads_outside(path)
  return path:sub(1, 1) == "/" or path:find("^%a:") ~= nil or ("/" .. path .. "/"):find("/../", 1, true) ~= nil
end

local function has_an_empty_part(path)
  local parts = "/" .. path .. "/"
  return parts:find("//", 1, true) ~= nil or parts:find("/./", 1, true) ~= nil
end

local function path_problem(path)
  if path:find("%c") ~= nil then return "a path holds a control character" end
  if path:find("\\", 1, true) ~= nil then return '"' .. path .. '" separates folders with "/" and not "\\"' end
  if leads_outside(path) then return '"' .. path .. '" leads outside: a path is relative and has no ".."' end
  if path == "." then return '"." names no file' end
  if has_an_empty_part(path) then return '"' .. path .. '" has an empty or "." part' end
end

local function read_path(where, declared, key, request)
  if type(declared[key]) ~= "string" or declared[key] == "" then
    return nil, where .. ' needs a "' .. key .. '"'
  end
  local path, problem = interpolate(where, declared[key], request)
  if problem ~= nil then return nil, problem end
  if #path > 1 then path = path:gsub("/$", "") end
  return path
end

local function source_of(where, declared, path, request)
  local toolchain = declared.toolchain
  if toolchain == nil then return request.root .. "/" .. path, "" end
  if type(toolchain) ~= "string" or toolchain:find("^%w[%w._-]*$") == nil then
    return nil, nil, where .. ': "' .. tostring(toolchain) .. '" is no toolchain name'
  end
  return "../" .. toolchain .. "/" .. path, ' of toolchain "' .. toolchain .. '"'
end

local function read_exclude(where, declared, request)
  if declared == nil then return {} end
  if type(declared) ~= "table" or #declared == 0 then
    return nil, where .. ': "exclude" lists what to leave out of the directory'
  end
  local excluded = {}
  for index, path in ipairs(declared) do
    if type(path) ~= "string" or path == "" then
      return nil, where .. " exclude[" .. index .. "] must be a path in the directory"
    end
    local named, problem = interpolate(where, path, request)
    if problem ~= nil then return nil, problem end
    if #named > 1 then named = named:gsub("/$", "") end
    problem = path_problem(named)
    if problem ~= nil then return nil, where .. ": " .. problem end
    excluded[index] = named
  end
  return excluded
end

local function read_file(where, declared, request)
  if type(declared) ~= "table" then return nil, where .. ' must be a table with a "path"' end
  local problem = unknown_key(where, declared, FILE_KEYS)
  if problem ~= nil then return nil, problem end

  local path, place, source, owner, exclude
  path, problem = read_path(where, declared, "path", request)
  if problem ~= nil then return nil, problem end
  place, problem = path, nil
  if declared.as ~= nil then place, problem = read_path(where, declared, "as", request) end
  if problem ~= nil then return nil, problem end

  problem = path_problem(path) or place ~= "." and path_problem(place) or nil
  if problem ~= nil then return nil, where .. ": " .. problem end
  source, owner, problem = source_of(where, declared, path, request)
  if problem ~= nil then return nil, problem end
  if declared.program ~= nil and type(declared.program) ~= "boolean" then
    return nil, where .. ': "program" is true or false'
  end
  exclude, problem = read_exclude(where, declared.exclude, request)
  if problem ~= nil then return nil, problem end
  return { source = source, path = path, owner = owner, place = place == "." and "" or place,
           program = declared.program, exclude = exclude }
end

local function read_files(where, declared, request)
  if type(declared) ~= "table" or #declared == 0 then
    return nil, where .. ' selects nothing: "files" lists what the archive holds'
  end
  local files = {}
  for index, each in ipairs(declared) do
    local file, problem = read_file(where .. " files[" .. index .. "]", each, request)
    if problem ~= nil then return nil, problem end
    files[index] = file
  end
  return files
end

local function one_name_problem(where, name)
  if name:find("[/\\%c]") ~= nil or name == "." or name == ".." then
    return where .. ': "' .. name .. '" is not one name'
  end
  if name:find("[][;]") ~= nil then return where .. ': "' .. name .. '" holds a ";" or a bracket' end
  if names.windows_cannot_hold(name) then return where .. ': Windows cannot hold "' .. name .. '"' end
end

local function read_name(where, declared, request)
  if type(declared.name) ~= "string" or declared.name == "" then return nil, where .. ' needs a "name"' end
  local name, problem = interpolate(where, declared.name, request)
  problem = problem or one_name_problem(where, name)
  if problem ~= nil then return nil, problem end
  return name
end

local function read_folder(where, declared, request, name)
  if declared.folder == nil then return name end
  if type(declared.folder) ~= "string" or declared.folder == "" then
    return nil, where .. ': "folder" is one name, or "." for none'
  end
  if declared.folder == "." then return "" end
  local folder, problem = interpolate(where, declared.folder, request)
  problem = problem or one_name_problem(where, folder)
  if problem ~= nil then return nil, problem end
  return folder
end

local function read_format(where, declared, host)
  if declared.format == nil then return host.os == "windows" and "zip" or "tar.gz" end
  if FORMATS[declared.format] then return declared.format end
  return nil, where .. ': "' .. tostring(declared.format) .. '" is no format of this plugin: "zip" or "tar.gz"'
end

local function read_archive(where, declared, request)
  if type(declared) ~= "table" then return nil, where .. " must be a table" end
  local problem = unknown_key(where, declared, ARCHIVE_KEYS)
  if problem ~= nil then return nil, problem end

  local name, folder, format, files
  name, problem = read_name(where, declared, request)
  if problem ~= nil then return nil, problem end
  folder, problem = read_folder(where, declared, request, name)
  if problem ~= nil then return nil, problem end
  format, problem = read_format(where, declared, request.host)
  if problem ~= nil then return nil, problem end
  local label = where .. ' "' .. name .. '"'
  files, problem = read_files(label, declared.files, request)
  if problem ~= nil then return nil, problem end
  return { label = label, name = name, folder = folder, format = format, files = files }
end

local function repeated_archive(where, archives)
  local seen = {}
  for index, archive in ipairs(archives) do
    local file = archive.name .. "." .. archive.format
    local shown = "archives[" .. index .. '] "' .. file .. '"'
    local other = seen[file:lower()]
    if other ~= nil then return where .. ": " .. shown .. " and " .. other .. " are one file" end
    seen[file:lower()] = shown
  end
end

local function read(request)
  local where = "toolchains." .. request.name
  local problem = unknown_key(where, request.config, { archives = true })
  if problem ~= nil then return nil, problem end
  local declared = request.config.archives
  if type(declared) ~= "table" or #declared == 0 then
    return nil, where .. ' needs an "archives" list naming at least one archive'
  end
  local archives = {}
  for index, each in ipairs(declared) do
    archives[index], problem = read_archive(where .. ".archives[" .. index .. "]", each, request)
    if problem ~= nil then return nil, problem end
  end
  problem = repeated_archive(where, archives)
  if problem ~= nil then return nil, problem end
  return archives
end

return { read = read }
