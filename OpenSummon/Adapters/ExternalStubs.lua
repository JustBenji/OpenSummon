-- OpenSummon: Adapters/ExternalStubs.lua
-- Disabled-by-default adapter stubs ready for Phase 2 once external wire
-- protocols are verified in-game against public addon releases.

local _, OS = ...

local function MakeStub(id, label, note)
  local stub = {
    id = id,
    label = label,
    prefix = nil,
    enabledDefault = false,
    readOnly = true,
    isStub = true,
    stubNote = note,
    stats = { rx = 0, tx = 0, dropped = 0 },
  }
  function stub:Init() end
  function stub:SetEnabled() end
  function stub:Stats()
    return { rx = 0, tx = 0, dropped = 0, seen = 0, stub = true }
  end
  return stub
end

OS.AdapterHost.Register(MakeStub("demondash", "Demon Dash (Stub)", "Phase 2 adapter slot — wire prefix pending verification."))
OS.AdapterHost.Register(MakeStub("oddjobs", "Odd Jobs (Stub)", "Phase 2 adapter slot — wire prefix pending verification."))
OS.AdapterHost.Register(MakeStub("muber", "MUBER Forever (Stub)", "Phase 2 adapter slot — wire prefix pending verification."))
