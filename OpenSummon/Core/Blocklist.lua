-- OpenSummon: Core/Blocklist.lua
-- Client-local blocklist (zero global lists, never broadcast).

local _, OS = ...
local Block = {}
OS.Block = Block

local VALID_ROLES = {
  rider = true,
  driver = true,
  both = true,
}

local function NormalizeRole(role, defaultRole)
  local r = OS.Str(role, ""):lower()
  if VALID_ROLES[r] then
    return r
  end
  return defaultRole or "both"
end

local function GetStore()
  OS.EnsureDB()
  if type(OS.db.blocklist) ~= "table" then
    OS.db.blocklist = {}
  end
  return OS.db.blocklist
end

local function EmitChanged()
  OS.Emit("BLOCKLIST_CHANGED")
  OS.Emit("DRIVERS_CHANGED")
  OS.Emit("DRIVER_CHANGED")
end

function Block.Add(name, role, note, source)
  local display = OS.CleanName(name)
  local key = OS.Key(name)
  if key == "" then
    return false, "empty"
  end
  local selfKey = OS.Key(OS.PlayerName())
  if selfKey ~= "" and key == selfKey then
    return false, "self"
  end

  local wantRole = NormalizeRole(role, "both")
  local crew = OS.db and OS.db.driver and OS.db.driver.crew
  if wantRole ~= "driver" and type(crew) == "table" then
    for i = 1, #crew do
      if OS.Key(crew[i]) == key then return false, "crew" end
    end
  end

  local store = GetStore()
  local existing = store[key]
  local finalRole = wantRole
  local src = OS.TruncUtf8(OS.Sanitize(source or "manual"), 32)
  if type(existing) == "table" and src ~= "manual" then
    local erole = NormalizeRole(existing.role, "both")
    if erole == "both" or (erole ~= wantRole) then finalRole = "both" end
  end
  local entry = {
    name = display ~= "" and display or key,
    role = finalRole,
    note = OS.TruncUtf8(OS.Sanitize(note or ""), 80),
    ts = OS.Epoch(),
    source = src,
  }
  store[key] = entry
  EmitChanged()
  return true, entry
end

function Block.Remove(name)
  local key = OS.Key(name)
  if key == "" then
    return false
  end
  local store = GetStore()
  if store[key] == nil then
    return false
  end
  store[key] = nil
  EmitChanged()
  return true
end

function Block.Get(name)
  local key = OS.Key(name)
  if key == "" or not (OS.db and type(OS.db.blocklist) == "table") then
    return nil
  end
  local entry = OS.db.blocklist[key]
  if type(entry) ~= "table" then
    return nil
  end
  return entry
end

function Block.IsBlocked(name, role)
  local entry = Block.Get(name)
  if not entry then
    return false
  end
  local erole = NormalizeRole(entry.role, "both")
  if role == nil or role == "" or role == "any" then
    return true
  end
  local want = OS.Str(role, ""):lower()
  if erole == "both" then
    return true
  end
  return erole == want
end

function Block.Toggle(name, role, note, source)
  local key = OS.Key(name)
  if key == "" then
    return false, "empty"
  end
  local selfKey = OS.Key(OS.PlayerName())
  if selfKey ~= "" and key == selfKey then
    return false, "self"
  end

  local store = GetStore()
  local existing = store[key]
  local want = role and NormalizeRole(role, "both") or nil

  if type(existing) == "table" then
    local erole = NormalizeRole(existing.role, "both")
    if want == nil or want == "both" or erole == want then
      store[key] = nil
      EmitChanged()
      return false
    end
    if erole == "both" then
      -- Downgrade to the remaining role.
      existing.role = (want == "driver") and "rider" or "driver"
      existing.ts = OS.Epoch()
      EmitChanged()
      return false
    end
    -- Blocked for the opposite role: upgrade to "both".
    existing.role = "both"
    existing.ts = OS.Epoch()
    if note and note ~= "" then
      existing.note = OS.TruncUtf8(OS.Sanitize(note), 80)
    end
    EmitChanged()
    return true, existing
  end

  return Block.Add(name, want or "both", note, source)
end

function Block.List(roleFilter)
  local store = GetStore()
  local rf = OS.Str(roleFilter, ""):lower()
  local out = {}
  for key, entry in pairs(store) do
    if type(entry) == "table" then
      local erole = NormalizeRole(entry.role, "both")
      local match = false
      if rf == "" or rf == "all" then
        match = true
      elseif rf == "both" then
        match = (erole == "both")
      elseif VALID_ROLES[rf] then
        match = (erole == "both" or erole == rf)
      end
      if match then
        out[#out + 1] = {
          key = key,
          name = OS.Str(entry.name, key),
          role = erole,
          note = OS.Str(entry.note, ""),
          ts = OS.Num(entry.ts, 0),
          source = OS.Str(entry.source, ""),
        }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.ts ~= b.ts then
      return a.ts > b.ts
    end
    return a.key < b.key
  end)
  return out
end

function Block.Count(roleFilter)
  return #Block.List(roleFilter)
end
