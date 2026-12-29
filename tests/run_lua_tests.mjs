// OpenSummon Lua unit & integration test suite powered by fengari.
// Loads the REAL production .lua files from OpenSummon/OpenSummon/ in exact TOC order.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import assert from "node:assert/strict";
import fengari from "fengari";

const { lua, lauxlib, lualib, to_luastring, to_jsstring } = fengari;

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ADDON_DIR = path.resolve(__dirname, "..", "OpenSummon");
const TOC_PATH = path.join(ADDON_DIR, "OpenSummon.toc");

function readTocFiles() {
  const raw = fs.readFileSync(TOC_PATH, "utf8");
  return raw
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l.length > 0 && !l.startsWith("#"))
    .map((rel) => path.join(ADDON_DIR, rel.replace(/\\/g, path.sep)));
}

function createLuaState() {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);

  const mockBootstrap = `
    MockState = {
      time = 1000,
      epoch = 1735500000,
      playerName = "Test Warlock",
      faction = "Horde",
      realm = "EU-PvE",
      zone = "Orgrimmar",
      subZone = "",
      shards = 10,
      dead = false,
      combat = false,
      restricted = {},
      secretSet = {},
      sentAddon = {},
      sentChat = {},
      invited = {},
      acceptedGroup = 0,
      confirmedSummon = 0,
      chatOpened = {},
      prints = {},
      channels = {
        ["OpenSummonH"] = 7,
        ["WuberRideH"] = 8,
        ["Services"] = 4,
        ["Trade"] = 2,
        ["General"] = 1,
      },
      channelById = {
        [7] = "OpenSummonH",
        [8] = "WuberRideH",
        [4] = "Services",
        [2] = "Trade",
        [1] = "General",
      },
      frames = {},
    }

    function GetTime() return MockState.time end
    function time() return MockState.epoch end
    function UnitName(u) if u == "player" then return MockState.playerName end return nil end
    function UnitFactionGroup(u) return MockState.faction, MockState.faction end
    function UnitClass(u) return "Warlock", "WARLOCK" end
    function UnitIsDeadOrGhost(u) return MockState.dead end
    function GetRealmName() return MockState.realm end
    function GetRealZoneText() return MockState.zone end
    function GetSubZoneText() return MockState.subZone end
    function GetItemCount(id) if id == 6265 then return MockState.shards end return 0 end
    function InCombatLockdown() return MockState.combat end
    function issecretvalue(v) return MockState.secretSet[v] == true end

    C_RestrictedActions = {
      IsAddOnRestrictionActive = function(code)
        return MockState.restricted[code] == true
      end
    }

    C_ChatInfo = {
      RegisterAddonMessagePrefix = function(p) return true end,
      SendAddonMessage = function(prefix, msg, chatType, target)
        MockState.sentAddon[#MockState.sentAddon + 1] = {
          prefix = prefix, msg = msg, chatType = chatType, target = target
        }
        return 0
      end,
    }

    C_PartyInfo = {
      InviteUnit = function(name)
        MockState.invited[#MockState.invited + 1] = name
      end
    }
    function InviteUnit(name) MockState.invited[#MockState.invited + 1] = name end
    function AcceptGroup() MockState.acceptedGroup = MockState.acceptedGroup + 1 end
    C_SummonInfo = {
      ConfirmSummon = function() MockState.confirmedSummon = MockState.confirmedSummon + 1 end
    }
    function ConfirmSummon() MockState.confirmedSummon = MockState.confirmedSummon + 1 end

    function GetChannelName(q)
      if type(q) == "number" then
        local nm = MockState.channelById[q]
        if nm then return q, nm end
        return 0, nil
      end
      local id = MockState.channels[q]
      if id then return id, q end
      return 0, nil
    end
    function JoinTemporaryChannel(name)
      if not MockState.channels[name] then
        local nextId = 10
        while MockState.channelById[nextId] do nextId = nextId + 1 end
        MockState.channels[name] = nextId
        MockState.channelById[nextId] = name
      end
    end
    function JoinChannelByName(name) JoinTemporaryChannel(name) end

    function SendChatMessage(msg, chatType, lang, chanId)
      MockState.sentChat[#MockState.sentChat + 1] = {
        msg = msg, chatType = chatType, chanId = chanId
      }
    end
    function ChatFrame_OpenChat(text)
      MockState.chatOpened[#MockState.chatOpened + 1] = text
    end

    DEFAULT_CHAT_FRAME = {
      AddMessage = function(_, line)
        MockState.prints[#MockState.prints + 1] = tostring(line)
      end
    }

    local function NewMockWidget(wtype, name)
      local w = {
        _type = wtype,
        _name = name,
        _shown = false,
        _attrs = {},
        _scripts = {},
        _text = "",
        _backdrop = nil,
      }
      function w:SetSize(a, b) self._w, self._h = a, b end
      function w:SetPoint(...) end
      function w:ClearAllPoints() end
      function w:SetFrameStrata(s) self._strata = s end
      function w:SetMovable(b) end
      function w:EnableMouse(b) end
      function w:RegisterForDrag(...) end
      function w:RegisterForClicks(...) end
      function w:RegisterEvent(e) end
      function w:SetScript(k, fn) self._scripts[k] = fn end
      function w:GetScript(k) return self._scripts[k] end
      function w:SetAttribute(k, v) self._attrs[k] = v end
      function w:GetAttribute(k) return self._attrs[k] end
      function w:SetBackdrop(bd) self._backdrop = bd end
      function w:SetBackdropColor(...) end
      function w:SetBackdropBorderColor(...) end
      function w:SetText(t) self._text = tostring(t or "") end
      function w:GetText() return self._text end
      function w:SetAutoFocus(b) end
      function w:SetFontObject(f) end
      function w:SetTextInsets(...) end
      function w:ClearFocus() end
      function w:Show() self._shown = true end
      function w:Hide() self._shown = false end
      function w:IsShown() return self._shown end
      function w:StartMoving() end
      function w:StopMovingOrSizing() end
      function w:GetCenter() return 100, 100 end
      function w:GetEffectiveScale() return 1 end
      function w:CreateFontString() return NewMockWidget("FontString") end
      if name then
        _G[name] = w
        MockState.frames[name] = w
      end
      return w
    end

    UIParent = NewMockWidget("Frame", "UIParent")
    Minimap = NewMockWidget("Frame", "Minimap")
    GameTooltip = NewMockWidget("GameTooltip", "GameTooltip")
    function GameTooltip:SetOwner() end
    function GameTooltip:AddLine() end

    function CreateFrame(wtype, name, parent, template)
      local w = NewMockWidget(wtype, name)
      w._template = template
      return w
    end

    SlashCmdList = {}
    OpenSummonDB = nil
  `;

  let rc = lauxlib.luaL_dostring(L, to_luastring(mockBootstrap));
  if (rc !== lua.LUA_OK) {
    throw new Error("Mock bootstrap failed: " + to_jsstring(lua.lua_tostring(L, -1)));
  }

  // Load each addon file passing ("OpenSummon", sharedNamespace) as varargs (...).
  lua.lua_newtable(L);
  lua.lua_setglobal(L, to_luastring("__OS_NS"));

  const files = readTocFiles();
  for (const file of files) {
    const code = fs.readFileSync(file, "utf8");
    const loadRc = lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring("@" + path.basename(file)));
    if (loadRc !== lua.LUA_OK) {
      throw new Error(`Load error in ${path.basename(file)}: ${to_jsstring(lua.lua_tostring(L, -1))}`);
    }
    lua.lua_pushstring(L, to_luastring("OpenSummon"));
    lua.lua_getglobal(L, to_luastring("__OS_NS"));
    const callRc = lua.lua_pcall(L, 2, 0, 0);
    if (callRc !== lua.LUA_OK) {
      throw new Error(`Runtime error in ${path.basename(file)}: ${to_jsstring(lua.lua_tostring(L, -1))}`);
    }
  }

  return L;
}

function runLua(L, code, label) {
  const rc = lauxlib.luaL_dostring(L, to_luastring(code));
  if (rc !== lua.LUA_OK) {
    const err = to_jsstring(lua.lua_tostring(L, -1));
    throw new Error(`${label || "Lua test"} failed: ${err}`);
  }
}

const suites = [
  {
    name: "1. Zero-VIP Fairness Proof",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- Driver A: expensive (10g), forged field 25 & 34 flags
        local fA = {}
        for i = 1, 35 do fA[i] = "" end
        fA[1] = "Kargath"
        fA[5] = "100000"
        fA[7] = "open"
        fA[9] = "3"
        fA[10] = "H"
        fA[11] = "2.9.31"
        fA[13] = "0"
        fA[17] = "Expensive Guy"
        fA[25] = "1"
        fA[34] = "SIGPROOF_FAKE"
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fA, "~"), "CHANNEL", "Expensive Guy")

        -- Driver B: cheaper (5g), no flags
        local fB = {}
        for i = 1, 35 do fB[i] = "" end
        fB[1] = "Kargath"
        fB[5] = "50000"
        fB[7] = "open"
        fB[9] = "3"
        fB[10] = "H"
        fB[11] = "2.9.31"
        fB[13] = "0"
        fB[17] = "Fair Lock"
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fB, "~"), "CHANNEL", "Fair Lock")

        local list = OS.AdapterHost.GetDrivers("Kargath")
        assert(#list == 2, "Expected 2 drivers, got " .. #list)
        assert(list[1].name == "Fair Lock", "Cheaper driver MUST beat flagged expensive driver, got " .. list[1].name)
        assert(OS.db.stats.ignoredVigFlags == 1, "Expected 1 ignored flag")
        assert(OS.db.stats.ignoredVigProofs == 1, "Expected 1 ignored proof")

        -- Local favorite overrides ONLY locally
        OS.Rider.ToggleFav("Expensive Guy")
        local favList = OS.AdapterHost.GetDrivers("Kargath")
        assert(favList[1].name == "Expensive Guy", "Local fav must rank first for user")
        OS.Rider.ToggleFav("Expensive Guy")

        -- Hourly TieHash rotates equal ties
        local equal = {
          { key = "alpha", name = "Alpha", dest = "Orgrimmar", state = "open", price = 50000, queue = 0 },
          { key = "bravo", name = "Bravo", dest = "Orgrimmar", state = "open", price = 50000, queue = 0 },
          { key = "charlie", name = "Charlie", dest = "Orgrimmar", state = "open", price = 50000, queue = 0 },
        }
        local firstSeen = {}
        for h = 1, 24 do
          local s = OS.FairSort.Sort(equal, { hour = h, dest = "Orgrimmar" })
          firstSeen[s[1].key] = true
        end
        local distinct = 0
        for _ in pairs(firstSeen) do distinct = distinct + 1 end
        assert(distinct >= 2, "TieHash must rotate leaders across hours, got " .. distinct)

        -- Local letDown sorts last
        local ldList = OS.FairSort.Sort(equal, { hour = 1, dest = "Orgrimmar", letDown = { alpha = true } })
        assert(ldList[#ldList].key == "alpha", "letDown driver must sort last")
      `,
        "Zero-VIP Fairness Proof"
      );
    },
  },
  {
    name: "2. Cross-Network Deduplication",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        OS.AdapterHost.ReportDriver("chat", { name = "Shared Warlock-EU-PvE", dest = "Gadgetzan", price = 80000, state = "open", readOnly = true, ts = 1000 })
        OS.AdapterHost.ReportDriver("wuber", { name = "Shared Warlock", dest = "Gadgetzan", price = 75000, state = "open", queue = 1, readOnly = false, ts = 1000 })
        OS.AdapterHost.ReportDriver("native", { name = "Shared Warlock", dest = "Gadgetzan", price = 70000, state = "open", queue = 0, readOnly = false, ts = 1000 })

        local list = OS.AdapterHost.GetDrivers("Gadgetzan")
        assert(#list == 1, "Expected 1 merged driver, got " .. #list)
        assert(list[1].price == 70000, "Structured native sighting should win exact tie")
        assert(not list[1].readOnly, "Merged row should not be readOnly when structured sightings exist")
        assert(#list[1].sources == 3, "Expected 3 merged sources, got " .. #list[1].sources)
        assert(list[1].sources[1] == "chat" and list[1].sources[2] == "native" and list[1].sources[3] == "wuber", "Sources mismatch")
      `,
        "Cross-Network Deduplication"
      );
    },
  },
  {
    name: "3. Wuber Wire Round-Trip (35-field beacon & VG drop)",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- Outbound beacon must be <= 250 bytes and keep fields 25 & 34 empty
        OS.Driver.Open("Riverglades", 100000, 3, "Fast clicks")
        local foundWuber = nil
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "WUBER" and m.msg:sub(1, 4) == "D~1~" then
            foundWuber = m.msg
          end
        end
        assert(foundWuber ~= nil, "Expected outbound WUBER D beacon")
        assert(#foundWuber <= 250, "WUBER beacon exceeded 250 bytes: " .. #foundWuber)
        local parts = OS.Split(foundWuber, "~")
        assert(parts[27] == "" or parts[27] == nil, "Outbound f[25] must be blank")
        assert(parts[36] == "" or parts[36] == nil, "Outbound f[34] must be blank")

        -- Inbound VG packet must be dropped and counted
        local beforeProofs = OS.db.stats.ignoredVigProofs
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "VG~1~fake~sig~data", "CHANNEL", "Some Sender")
        assert(OS.db.stats.ignoredVigProofs == beforeProofs + 1, "VG packet must increment ignoredVigProofs")

        -- Inbound R/A/N/C/P/S/L/Y lifecycle
        local events = {}
        OS.On("RIDE_EVENT", function(e) events[#events + 1] = e end)
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "R~1~AbCdEf~Riverglades~100000~0~0~2.9.31", "WHISPER", "Rider One")
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].id == "AbCdEf", "Expected queued WUBER request")
        OS.Driver.AcceptById("AbCdEf")
        assert(OS.Driver.queue[1].status == "accepted", "Expected accepted status")

        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "S~1~AbCdEf~waiting", "WHISPER", "Test Warlock")
        assert(events[#events].stage == "portal", "Expected WUBER 'waiting' mapped to 'portal'")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Y~1~AbCdEf", "WHISPER", "Rider One")
        assert(OS.Driver.queue[1].stage == "summon_accepted", "Expected summon_accepted")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "L~1~AbCdEf", "WHISPER", "Rider One")
        assert(OS.Driver.queue[1].stage == "arrived", "Expected arrived")
        OS.Driver.MarkDone("AbCdEf")
        assert(#OS.Driver.queue == 0, "Expected empty queue after MarkDone")
      `,
        "Wuber Wire Round-Trip"
      );
    },
  },
  {
    name: "4. PublicChat Parser & /Services-Only Ad Guard",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        OS.FireWowEvent("CHAT_MSG_CHANNEL", "WTS summon to Kargath 10g fast!", "Chat Lock-EU-PvE", "", "4. Services", "", "", 0, 4, "Services")
        local drivers = OS.AdapterHost.GetDrivers("Kargath")
        assert(#drivers == 1 and drivers[1].readOnly == true, "Expected read-only [Chat] driver")
        assert(drivers[1].price == 100000, "Expected parsed 10g price, got " .. drivers[1].price)

        OS.FireWowEvent("CHAT_MSG_CHANNEL", "WTB summon to Riverglades pst", "Need Ride", "", "4. Services", "", "", 0, 4, "Services")
        local gaps = OS.Rider.DemandGaps()
        assert(#gaps == 1 and gaps[1].name == "Riverglades" and gaps[1].demand == 1, "Expected Riverglades demand gap")

        local chat = OS.AdapterHost.Get("chat")
        local okTrade, errTrade = chat.PostServicesAd("WTS Summon", 2)
        assert(not okTrade and errTrade == "services_only", "Must refuse Trade channel ad")
        local okGen, errGen = chat.PostServicesAd("WTS Summon", 1)
        assert(not okGen and errGen == "services_only", "Must refuse General channel ad")
        local okSvc = chat.PostServicesAd("WTS Summon to Kargath 10g", 4)
        assert(okSvc, "Must allow Services channel ad")
        assert(#MockState.sentChat == 1 and MockState.sentChat[1].chanId == 4, "Expected exactly 1 chat send to Services")
      `,
        "PublicChat Parser & /Services-Only Ad Guard"
      );
    },
  },
  {
    name: "5. Shard/Combat Auto-Pause & 3-Window Crew",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        OS.Driver.Open("Orgrimmar", 100000, 3)
        assert(OS.Driver.state == "open", "Expected open state")

        MockState.shards = 0
        OS.FireWowEvent("BAG_UPDATE")
        assert(OS.Driver.state == "paused" and OS.Driver.pauseReason == "shards", "Expected auto-pause on 0 shards")

        MockState.shards = 5
        OS.FireWowEvent("BAG_UPDATE")
        assert(OS.Driver.state == "open", "Expected auto-resume when shards restored")

        MockState.combat = true
        OS.FireWowEvent("PLAYER_REGEN_DISABLED")
        assert(OS.Driver.state == "paused" and OS.Driver.pauseReason == "combat", "Expected auto-pause on combat")

        MockState.combat = false
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        assert(OS.Driver.state == "open", "Expected auto-resume after combat")

        -- Manual pause must NOT auto-resume
        OS.Driver.Pause("manual", true)
        OS.FireWowEvent("BAG_UPDATE")
        assert(OS.Driver.state == "paused", "Manual pause must persist")

        -- Crew cap of 3
        assert(OS.Driver.AddCrew("Clicker One"))
        assert(OS.Driver.AddCrew("Clicker Two"))
        assert(OS.Driver.AddCrew("Clicker Three"))
        local ok4, err4 = OS.Driver.AddCrew("Clicker Four")
        assert(not ok4 and err4 == "max", "Crew cap must be 3")
        assert(OS.Driver.CrewOnlineCount() == 3, "Expected 3 crew online")
        OS.Driver.ToggleMyWindow("Clicker Two")
        assert(OS.Driver.CrewOnlineCount() == 2, "Expected 2 crew online after toggle")
      `,
        "Shard/Combat Auto-Pause & 3-Window Crew"
      );
    },
  },
  {
    name: "6. Secret-Value Safety",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        local poison = "SECRET_VALUE_TOKEN"
        MockState.secretSet[poison] = true

        assert(OS.IsSecret(poison) == true, "Expected IsSecret true")
        assert(OS.Str(poison, "fallback") == "fallback", "Expected fallback string")
        assert(OS.Num(poison, 42) == 42, "Expected fallback number")

        -- Must never throw on tainted chat or addon payloads
        OS.FireWowEvent("CHAT_MSG_CHANNEL", poison, "Normal Sender", "", "4. Services")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", poison, "CHANNEL", "Normal Sender")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", poison, "CHANNEL", "Normal Sender")
      `,
        "Secret-Value Safety"
      );
    },
  },
  {
    name: "7. UI Load Smoke Test & Slash Commands",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        assert(MockState.frames["OpenSummonMinimapButton"] ~= nil, "Minimap button missing")
        assert(MockState.frames["OpenSummonMainFrame"] ~= nil, "Main frame missing")
        assert(MockState.frames["OpenSummonMainFrame"]._template == "BackdropTemplate", "Main frame must use BackdropTemplate")

        local castBtn = MockState.frames["OpenSummonCastButton"]
        assert(castBtn ~= nil, "Summon cast button missing")
        assert(castBtn._template:find("SecureActionButtonTemplate", 1, true), "Summon button must use SecureActionButtonTemplate")
        assert(castBtn:GetAttribute("macrotext") == "/cast Ritual of Summoning", "Macrotext mismatch")

        -- Slash commands & tab switches
        SlashCmdList["OPENSUMMON"]("show")
        assert(OS.MainWindow.frame:IsShown(), "/os show must display frame")
        SlashCmdList["OPENSUMMON"]("drive")
        SlashCmdList["OPENSUMMON"]("networks")
        SlashCmdList["OPENSUMMON"]("fairness")
        SlashCmdList["OPENSUMMON"]("ride")
        SlashCmdList["OPENSUMMON"]("status")
        SlashCmdList["OPENSUMMON"]("toggle")
        assert(not OS.MainWindow.frame:IsShown(), "/os toggle must hide frame")
      `,
        "UI Load Smoke Test & Slash Commands"
      );
    },
  },
];

let passed = 0;
for (const s of suites) {
  s.run();
  console.log(`PASS: ${s.name}`);
  passed++;
}
console.log(`\nALL ${passed}/${suites.length} LUA TEST SUITES PASSED (fengari).`);
