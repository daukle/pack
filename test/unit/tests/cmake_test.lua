local cmake = daukle.require("lib/cmake")
local expect = daukle.require("tests/expect")

local function finds(os_name, arch, file, cpack)
  return { name = "finds the cpack of " .. os_name .. "/" .. arch, check = function()
    local pick, problem = cmake.for_host{ os = os_name, arch = arch }
    if problem ~= nil then return problem end
    return expect.contains(pick.url, file) or expect.equal(pick.tools .. "cpack" .. pick.suffix, cpack)
  end }
end

return {
  finds("linux", "x86_64", "/v4.4.3/cmake-4.4.3-linux-x86_64.tar.gz", "cmake-4.4.3-linux-x86_64/bin/cpack"),
  finds("linux", "aarch64", "/cmake-4.4.3-linux-aarch64.tar.gz", "cmake-4.4.3-linux-aarch64/bin/cpack"),
  finds("windows", "x86_64", "/cmake-4.4.3-windows-x86_64.zip", "cmake-4.4.3-windows-x86_64/bin/cpack.exe"),
  finds("windows", "aarch64", "/cmake-4.4.3-windows-arm64.zip", "cmake-4.4.3-windows-arm64/bin/cpack.exe"),
  finds("macos", "aarch64", "/cmake-4.4.3-macos-universal.tar.gz",
        "cmake-4.4.3-macos-universal/CMake.app/Contents/bin/cpack"),
  { name = "names a host it has no CMake for", check = function()
    local _, problem = cmake.for_host{ os = "linux", arch = "riscv64" }
    return expect.contains(problem, "linux/riscv64")
  end },
}
