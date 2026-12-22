--- The CMake that writes the archives, per host, and the digest it is pinned by.
---
--- @implNote one version and not a range, because the bytes of an archive are this version's work:
--- moving it may change every archive, so it moves with a release of this plugin only. It is the
--- version daukle/cmake provisions by default, so a project using both downloads it once.

local VERSION = "4.4.3"

-- Transcribed from cmake-4.4.3-SHA-256.txt, which Kitware publishes beside the assets.
local DIGESTS = {
  ["linux/x86_64"]    = "d6c83076c575bc00b823522ac974bda66d0af05d6ddc30e739c12385cf32c6cc",
  ["linux/aarch64"]   = "2efc974dbd63b4444c0e8494b92f2e80c2d7e635b4b80eac2916985ddd8f72a6",
  ["macos/x86_64"]    = "0c5d65251c14cc884bfa16bdbed3c263ce5bffe2e21c0d0d00962cb0610464fa",
  ["macos/aarch64"]   = "0c5d65251c14cc884bfa16bdbed3c263ce5bffe2e21c0d0d00962cb0610464fa",
  ["windows/x86_64"]  = "4d52ebab7193a698651639ed80d8d04fd903358843572cf44c7fd234cb7c26ab",
  ["windows/aarch64"] = "7b410ddd00e24c7250eec7452da2348a4a70437aa87e9cda0a20d6a85662fcff",
}

local ASSETS = {
  ["linux/x86_64"]    = { name = "linux-x86_64", extension = "tar.gz", tools = "bin/", suffix = "" },
  ["linux/aarch64"]   = { name = "linux-aarch64", extension = "tar.gz", tools = "bin/", suffix = "" },
  ["macos/x86_64"]    = { name = "macos-universal", extension = "tar.gz", tools = "CMake.app/Contents/bin/", suffix = "" },
  ["macos/aarch64"]   = { name = "macos-universal", extension = "tar.gz", tools = "CMake.app/Contents/bin/", suffix = "" },
  ["windows/x86_64"]  = { name = "windows-x86_64", extension = "zip", tools = "bin/", suffix = ".exe" },
  ["windows/aarch64"] = { name = "windows-arm64", extension = "zip", tools = "bin/", suffix = ".exe" },
}

local function for_host(host)
  local key = tostring(host.os) .. "/" .. tostring(host.arch)
  local asset = ASSETS[key]
  if asset == nil then return nil, "this plugin pins no CMake for " .. key .. ", which writes the archives" end
  local folder = "cmake-" .. VERSION .. "-" .. asset.name
  return {
    version = VERSION,
    url = "https://github.com/Kitware/CMake/releases/download/v" .. VERSION .. "/" .. folder .. "." .. asset.extension,
    sha256 = DIGESTS[key],
    tools = folder .. "/" .. asset.tools,
    suffix = asset.suffix,
  }
end

return { for_host = for_host }
