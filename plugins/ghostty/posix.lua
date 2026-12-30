-- Shell discovery runs before the PTY and VT libraries are loaded.
local ffi = require "ffi"
local system = require "system"
local M = {}

-- Only read the prefix of struct passwd through pw_shell. Darwin has two
-- extra fields before pw_gecos compared with Linux.
local extra = ffi.os == "OSX" and "long pw_change; char *pw_class;" or ""
ffi.cdef([[
  int access(const char *path, int mode);
  unsigned int getuid(void);
  const struct {
    char *pw_name, *pw_passwd;
    unsigned int pw_uid, pw_gid;
]] .. extra .. [[
    char *pw_gecos, *pw_dir, *pw_shell;
  } *pgt_getpwuid(unsigned int uid) __asm__("getpwuid");
]])
local X_OK = 1

---@param path string
---@return boolean
function M.is_executable(path)
  local info = system.get_file_info(path)
  return info ~= nil and info.type == "file" and ffi.C.access(path, X_OK) == 0
end

---Read the account's login shell independently of the editor's environment.
---@return string?
function M.login_shell()
  local user = ffi.C.pgt_getpwuid(ffi.C.getuid())
  if user ~= nil and user.pw_shell ~= nil then
    return ffi.string(user.pw_shell)
  end
end

return M
