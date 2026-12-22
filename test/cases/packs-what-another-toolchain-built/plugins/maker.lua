daukle.plugin{ api = 1, uses = { "write" } }

daukle.toolchain{ name = "maker", generate = function() return {} end }

daukle.task{ name = "maker:make", run = function() daukle.write{ path = "out/made.txt", text = "made\n" } end }
