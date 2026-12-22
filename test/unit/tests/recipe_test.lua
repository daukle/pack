local recipe = daukle.require("lib/recipe")
local expect = daukle.require("tests/expect")

local function quotes(text, wanted)
  return { name = "quotes " .. text, check = function() return expect.equal(recipe.quote(text), wanted) end }
end

return {
  quotes("plain", "[=[plain]=]"),
  quotes("${HOME} \"a\" ; \\n", "[=[${HOME} \"a\" ; \\n]=]"),
  quotes("a]", "[=[a]]=]"),
  quotes("a]=]b", "[==[a]=]b]==]"),
  quotes("a]=", "[==[a]=]==]"),
}
