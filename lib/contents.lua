--- Judges what was found: which files the archive holds, where, and what it must not hold.
--- Answers a problem instead of raising, because the sandbox has no pcall for a test to catch it.

local casefold = daukle.require("lib/casefold")
local names = daukle.require("lib/names")

local MOST_LINKS = 40

local function joined(folder, name)
  if folder == "" or name == "" then return folder .. name end
  return folder .. "/" .. name
end

local function is_within(name, folder)
  return name == folder or name:sub(1, #folder + 1) == folder .. "/"
end

local function is_excluded(file, name, used)
  local excluded = false
  for index, each in ipairs(file.exclude) do
    if is_within(name, each) then used[index], excluded = true, true end
  end
  return excluded
end

local function kind_of(file, found, place, host)
  if found.kind == "link" then return "link" end
  if file.program ~= nil then return file.program and "program" or "file" end
  if host.os == "windows" then return place:lower():find("%.exe$") and "program" or "file" end
  return found.kind
end

local function member_of(file, found, host)
  local place = joined(file.place, found.name)
  return { shown = '"' .. joined(file.path, found.name) .. '"' .. file.owner, place = place,
           kind = kind_of(file, found, place, host), size = found.size, target = found.target,
           source = joined(file.source, found.name),
           untold = found.kind == "script" and file.program == nil }
end

local function by_file(all_found)
  local grouped = {}
  for _, found in ipairs(all_found) do
    grouped[found.number] = grouped[found.number] or {}
    table.insert(grouped[found.number], found)
  end
  return grouped
end

local function add_directory(members, file, found, host)
  local shown = '"' .. file.path .. '"' .. file.owner
  if #found == 1 then return shown .. " is a directory with no file in it" end
  local used, before = {}, #members
  for index = 2, #found do
    local excluded = is_excluded(file, found[index].name, used)
    if not excluded and found[index].kind ~= "emptyfolder" then
      members[#members + 1] = member_of(file, found[index], host)
    end
  end
  for index, excluded in ipairs(file.exclude) do
    if not used[index] then
      return '"exclude" of ' .. shown .. ' names "' .. excluded .. '", and nothing of that name is in it'
    end
  end
  if #members == before then return '"exclude" of ' .. shown .. " leaves no file" end
end

local function add_file(members, file, found, host)
  local shown = '"' .. file.path .. '"' .. file.owner
  if file.place == "" then return shown .. ' is a file, and only a directory can be placed at "."' end
  if #file.exclude > 0 then return shown .. ' is a file, and "exclude" is for a directory' end
  if found.kind == "link" and file.program ~= nil then
    return shown .. ' is a link, and "program" is said of the file it leads to'
  end
  members[#members + 1] = member_of(file, found, host)
end

local function name_problem(member)
  if not names.windows_cannot_hold(member.place) then return nil end
  return member.shown .. ' cannot be placed at "' .. member.place .. '", a name Windows cannot hold: rename it,'
         .. ' or leave it out with "exclude"'
end

local function clash(member, other)
  if member.place == other.place then
    return other.shown .. " and " .. member.shown .. ' would both be "' .. member.place .. '"'
  end
  return other.shown .. ' at "' .. other.place .. '" and ' .. member.shown .. ' at "' .. member.place
         .. '" need one name twice, which Windows and macOS hold once'
end

--- Every name on the way to a member's place, with whether it is the member itself.
local function names_on_the_way(place)
  local ways = {}
  for ending in place:gmatch("()/") do ways[#ways + 1] = { name = place:sub(1, ending - 1), last = false } end
  ways[#ways + 1] = { name = place, last = true }
  return ways
end

local function clash_problem(members)
  local seen = {}
  for _, member in ipairs(members) do
    for _, way in ipairs(names_on_the_way(member.place)) do
      local key = casefold.fold(way.name)
      local earlier = seen[key]
      if earlier == nil then
        seen[key] = { name = way.name, last = way.last, member = member }
      elseif earlier.last or way.last or earlier.name ~= way.name then
        return clash(member, earlier.member)
      end
    end
  end
end

local function tree_of(members, top)
  local tree = { [""] = { is_the_archive = top == "" } }
  for _, member in ipairs(members) do
    local place = joined(top, member.place)
    for _, way in ipairs(names_on_the_way(place)) do tree[way.name] = tree[way.name] or {} end
    tree[place] = { target = member.kind == "link" and member.target or nil }
  end
  return tree
end

local function parent_of(place)
  return place:match("^(.*)/[^/]*$") or ""
end

local function parts_of(path)
  local parts = {}
  for part in path:gmatch("[^/]+") do parts[#parts + 1] = part end
  return parts
end

local function with_parts_before(first, rest, from)
  local all = parts_of(first)
  for index = from, #rest do all[#all + 1] = rest[index] end
  return all
end

--- Walks a link's target in the archive's own tree, as it will be once unpacked anywhere.
local function leads_somewhere(tree, folder, target)
  local at, parts, index, links = folder, parts_of(target), 1, 0
  if target:sub(1, 1) == "/" or target:find("^%a:") ~= nil then return false end
  while index <= #parts do
    local part = parts[index]
    index = index + 1
    if part == ".." then
      if at == "" then return false end
      at = parent_of(at)
    elseif part ~= "." then
      local reached = tree[joined(at, part)]
      if reached == nil then return false end
      if reached.target == nil then
        at = joined(at, part)
      else
        links = links + 1
        if links > MOST_LINKS or reached.target:sub(1, 1) == "/" then return false end
        parts, index = with_parts_before(reached.target, parts, index), 1
      end
    end
  end
  return at ~= "" or tree[""].is_the_archive
end

local function link_problem(members, top)
  local tree = tree_of(members, top)
  for _, member in ipairs(members) do
    if member.kind == "link" and not leads_somewhere(tree, parent_of(joined(top, member.place)), member.target) then
      return member.shown .. ' is a link to "' .. member.target .. '", which leads to nothing in the archive'
    end
  end
end

local function warnings_of(members, archive, host)
  local warnings = {}
  if host.os ~= "windows" then return warnings end
  for _, member in ipairs(members) do
    local told = member.kind == "program" and not member.place:lower():find("%.exe$")
    if told and archive.format == "zip" then
      warnings[#warnings + 1] = member.shown .. " is a program, which a zip written on Windows cannot hold:"
                                .. ' it takes format = "tar.gz"'
    elseif member.untold then
      warnings[#warnings + 1] = member.shown .. ' starts with "#!" and is not packed as a program, which Windows'
                                .. ' cannot tell: say program = true or false'
    end
  end
  return warnings
end

local function judge(archive, all_found, host)
  local members, grouped = {}, by_file(all_found)
  for index, file in ipairs(archive.files) do
    local found = grouped[index]
    local add = found[1].kind == "directory" and add_directory or add_file
    local problem = add(members, file, add == add_file and found[1] or found, host)
    if problem ~= nil then return nil, archive.label .. ": " .. problem end
  end
  local problem
  for _, member in ipairs(members) do problem = problem or name_problem(member) end
  problem = problem or clash_problem(members) or link_problem(members, archive.folder)
  if problem ~= nil then return nil, archive.label .. ": " .. problem end
  return { members = members, warnings = warnings_of(members, archive, host) }
end

return { judge = judge }
