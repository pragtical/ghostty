-- Runs standalone with LuaJIT and through Pragtical's test runner.
local in_editor, test = pcall(require, "core.test")
local source = debug.getinfo(1, "S").source:sub(2)
local root = source:match("^(.*)[/\\]tests[/\\]") or "."
package.path = root .. "/?.lua;" .. package.path
if not in_editor then
  local data = os.getenv("PRAGTICAL_DATA_DIR") or root .. "/../pragtical/data"
  package.path = data .. "/?.lua;" .. package.path
end

---Load defaults without changing the editor's configuration or environment.
---@param platform string
---@param environment table<string, string>
---@param overrides? table
---@param login? string Account shell returned by the simulated OS.
---@return table
local function configure(platform, environment, overrides, login)
  local config = { plugins = { ghostty = overrides } }
  local posix = {}

  ---@param path string
  function posix.is_executable(path)
    return path == "/bin/zsh" or path == "/path/to/fish"
  end

  function posix.login_shell()
    return login
  end

  local chunk = assert(loadfile(root .. "/plugins/ghostty/config.lua"))
  setfenv(chunk, setmetatable({
    PLATFORM = platform,
    os = { getenv = function(name) return environment[name] end },
    require = function(name)
      if name == "core.config" then return config end
      if name == "plugins.ghostty.posix" then
        assert(platform ~= "Windows")
        return posix
      end
      return require(name)
    end,
  }, { __index = _G }))
  return chunk()
end

---@param name string
---@param fn fun()
local function it(name, fn)
  if in_editor then
    test.it(name, fn)
  else
    fn()
    print("ok - " .. name)
  end
end

it("Windows defaults ignore an inherited Unix shell", function()
  local config = configure("Windows", {
    SHELL = "/bin/zsh", COMSPEC = "C:\\Windows\\System32\\cmd.exe",
  })
  assert(config.shell == "C:\\Windows\\System32\\cmd.exe")
  assert(config.config_spec[1].default == config.shell)
end)

it("Windows defaults to cmd when COMSPEC is absent", function()
  assert(configure("Windows", { SHELL = "/bin/zsh" }).shell == "cmd.exe")
end)

it("Unix defaults use SHELL instead of COMSPEC", function()
  for _, platform in ipairs { "Linux", "Mac OS X" } do
    assert(configure(platform, {
      SHELL = "/bin/zsh", COMSPEC = "cmd.exe",
    }).shell == "/bin/zsh")
  end
end)

it("Unix recovers the account shell after SHELL is removed", function()
  for _, platform in ipairs { "Linux", "Mac OS X" } do
    for _, path in ipairs { "/path/to/brush", "" } do
      local env = { SHELL = path }
      local config = configure(platform, env, nil, "/path/to/fish")
      assert(config.shell == "/path/to/fish")
      assert(config.config_spec[1].default == config.shell)
      assert(config.environment.SHELL == config.shell)
      assert(env.SHELL == path)
    end
  end
end)

it("Unix defaults to sh when neither shell is available", function()
  assert(configure("Linux", {}).shell == "/bin/sh")
  local env = { SHELL = "/path/to/brush" }
  local config = configure("Mac OS X", env, nil, env.SHELL)
  assert(config.shell == "/bin/sh")
  assert(config.environment.SHELL == config.shell)
end)

it("Unix keeps explicit shell and environment overrides", function()
  local config = configure("Mac OS X", { SHELL = "/path/to/brush" }, {
    shell = "/path/to/custom",
    environment = { SHELL = "/bin/zsh" },
  }, "/path/to/fish")
  assert(config.shell == "/path/to/custom")
  assert(config.environment.SHELL == "/bin/zsh")
  assert(config.config_spec[1].default == "/path/to/fish")
end)

it("Unix leaves shell names for the child PATH", function()
  local config = configure("Linux", { SHELL = "fish" })
  assert(config.shell == "fish")
  assert(config.environment.SHELL == nil)
end)

if in_editor and PLATFORM ~= "Windows" then
  it("checks real shell paths and reads the POSIX account", function()
    local posix = require "plugins.ghostty.posix"
    assert(posix.is_executable("/bin/sh"))
    assert(not posix.is_executable("/bin"))
    assert(not posix.is_executable("/bin/sh/missing"))
    assert(not posix.is_executable(root .. "/README.md"))
    local login = posix.login_shell()
    assert(login == nil or type(login) == "string")
  end)
end

it("explicit shell configuration overrides platform defaults", function()
  local config = configure("Windows", { COMSPEC = "cmd.exe" }, {
    shell = "C:\\Tools\\pwsh.exe", arguments = { "-NoProfile" },
  })
  assert(config.shell == "C:\\Tools\\pwsh.exe")
  assert(config.arguments[1] == "-NoProfile")
  assert(config.config_spec[1].default == "cmd.exe")
end)
