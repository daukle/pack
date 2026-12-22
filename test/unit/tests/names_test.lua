local names = daukle.require("lib/names")
local casefold = daukle.require("lib/casefold")
local expect = daukle.require("tests/expect")

local function case(name, actual, wanted)
  return { name = name, check = function() return expect.equal(actual, wanted) end }
end

local cases = {
  case("folds ASCII", casefold.fold("App.H"), "app.h"),
  case("folds umlauts and accents", casefold.fold("GRÖSSE Éa"), "grösse éa"),
  case("folds letters that take turns", casefold.fold("ĀāĶķŁł"), "āāķķłł"),
  case("folds Greek and Cyrillic", casefold.fold("ΣςЖ"), "σσж"),
  case("folds to a shorter letter", casefold.fold("\226\132\170"), "k"),
  case("folds beyond the first plane", casefold.fold("\240\144\144\128"), "\240\144\144\168"),
  case("leaves what has no capitals", casefold.fold("日本×÷ß\255"), "日本×÷ß\255"),
}
for _, name in ipairs{ "aux.h", "lib/CON", "com1.tar.gz", "nul ", "a:b", "a\\b", "a?", "a.", "a /b", "LPT9" } do
  cases[#cases + 1] = case("refuses " .. name, names.windows_cannot_hold(name), true)
end
for _, name in ipairs{ "auxiliary.h", "com10", ".hidden", "a b", "größe[1];x", "lib.d/a", "con-1" } do
  cases[#cases + 1] = case("takes " .. name, names.windows_cannot_hold(name), false)
end
return cases
