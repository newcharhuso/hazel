--!nonstrict
-- What differs between machines: the user's own choices (~/.config/hazel/config.json, all optional) and the
-- date and time conventions of the system locale.
local M = {}

function M.config()
  local raw = noctalia.readFile(noctalia.expandPath("~/.config/hazel/config.json"))
  local value = raw and noctalia.json.decode(raw)
  return if type(value) == "table" then value else {}
end

-- Whether to show a 24 hour clock: the "clock" setting, else what the locale does (12 hour locales name AM/PM).
function M.hour24()
  local choice = M.config().clock
  if choice == "24" or choice == "12" then return choice == "24" end
  return os.date("%p") == ""
end

-- The first n characters (not bytes) of a day or month name.
function M.short(name, n)
  local stop = utf8.offset(name, n + 1)
  return if stop then string.sub(name, 1, stop - 1) else name
end

return M
