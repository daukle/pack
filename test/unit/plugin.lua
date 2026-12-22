daukle.plugin{ api = 1, uses = { "write" } }

daukle.toolchain{ name = "unit", generate = function() return {} end }

local SUITES = {
  selection_test = daukle.require("tests/selection_test"),
  names_test = daukle.require("tests/names_test"),
  contents_test = daukle.require("tests/contents_test"),
  script_test = daukle.require("tests/script_test"),
  tar_test = daukle.require("tests/tar_test"),
  zip_test = daukle.require("tests/zip_test"),
  cmake_test = daukle.require("tests/cmake_test"),
}
local SUITE_ORDER = { "selection_test", "names_test", "contents_test", "script_test", "tar_test",
                      "zip_test", "cmake_test" }

daukle.task{
  name = "unit:test",
  run = function()
    local failures, count = {}, 0
    for _, suite in ipairs(SUITE_ORDER) do
      for _, case in ipairs(SUITES[suite]) do
        count = count + 1
        local problem = case.check()
        if problem ~= nil then failures[#failures + 1] = suite .. ": " .. case.name .. ": " .. problem end
      end
    end
    if #failures > 0 then
      error(#failures .. " of " .. count .. " failed:\n" .. table.concat(failures, "\n"), 0)
    end
    daukle.write{ path = "unit.txt", text = count .. " passed\n" }
  end,
}
