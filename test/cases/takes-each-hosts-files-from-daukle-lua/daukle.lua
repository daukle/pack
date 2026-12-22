local built = { linux = "libapp.a", macos = "libapp.a", windows = "app.lib" }

local files = daukle.config.toolchains.pack.archives[1].files
files[#files + 1] = { path = "out/" .. built[daukle.host.os], as = "lib/library" }
