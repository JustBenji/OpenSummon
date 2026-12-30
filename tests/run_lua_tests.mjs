// OpenSummon Lua unit & 2-client E2E test suite powered by fengari.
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

function createLuaState(initOverridesLua = "") {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);

  const mockBootstrap = `
    MockState = {
      time = 1000,
      epoch = 1735500000,
      playerName = "Test Warlock",
      playerClass = "WARLOCK",
      playerLevel = 60,
      faction = "Horde",
      realm = "EU-PvE",
      guid = "Player-4454-00001234",
      zone = "Orgrimmar",
      subZone = "",
      mapID = 1454,
      mapType = 3,
      mapX = 0.452,
      mapY = 0.638,
      shards = 10,
      dead = false,
      combat = false,
      inInstance = false,
      instanceType = "none",
      onTaxi = false,
      afk = false,
      mounted = false,
      inGroup = false,
      inRaid = false,
      isLeader = true,
      isAssist = false,
      groupMembers = {},
      friends = {},
      inGuild = false,
      guildMembers = {},
      friendRefreshes = 0,
      guildRefreshes = 0,
      interactInRange = true,
      playerTradeMoney = 0,
      targetTradeMoney = 0,
      summonTimeLeft = 120,
      summonSummoner = "Test Warlock",
      sendAddonResult = 0,
      restricted = {},
      secretSet = {},
      sentAddon = {},
      sentChat = {},
      invited = {},
      uninvited = {},
      initiatedTrade = {},
      leftParty = 0,
      acceptedGroup = 0,
      confirmedSummon = 0,
      chatOpened = {},
      tellsOpened = {},
      soundsPlayed = {},
      flashedIcon = 0,
      popups = {},
      hiddenPopups = {},
      prints = {},
      joinedAttempts = {},
      refusedChannels = {},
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
      reloaded = 0,
      loggedOut = 0,
      setBackdropCalls = 0,
      mapArtLayers = nil,
      mapArtTextures = nil,
      worldPosFn = nil,
      mapPosFn = nil,
      frames = {},
      textures = {},
    }

    Enum = {
      AddOnRestrictionType = {
        Combat = 0,
        Encounter = 1,
        ChallengeMode = 2,
        PvPMatch = 3,
        Map = 4,
      },
      SendAddonMessageResult = {
        Success = 0,
        AddonMessageThrottle = 3,
        ChannelThrottle = 8,
      },
    }

    SOUNDKIT = {
      TELL_MESSAGE = 3081,
      IG_PLAYER_INVITE = 880,
      READY_CHECK = 8960,
      IG_QUEST_LIST_COMPLETE = 878,
      IG_QUEST_LIST_CLOSE = 876,
    }

    ERR_TRADE_COMPLETE = "Trade complete."

    function GetTime() return MockState.time end
    function time() return MockState.epoch end
    function UnitClass(u)
      if u == "player" then return MockState.playerClass, MockState.playerClass end
      return "WARRIOR", "WARRIOR"
    end
    function UnitLevel(u)
      if u == "player" then return MockState.playerLevel or 60 end
      return 60
    end
    function UnitName(u)
      if u == "player" then return MockState.playerName end
      if u == "NPC" then return MockState.npcName, MockState.npcRealm end
      for i = 1, #MockState.groupMembers do
        local m = MockState.groupMembers[i]
        if m.unit == u then return m.name, m.realm end
      end
      return nil
    end
    function UnitGUID(u) if u == "player" then return MockState.guid end return nil end
    function UnitFactionGroup(u) return MockState.faction, MockState.faction end
    function UnitIsDeadOrGhost(u) return MockState.dead end
    function UnitIsConnected(u)
      for i = 1, #MockState.groupMembers do
        local m = MockState.groupMembers[i]
        if m.unit == u then return m.connected ~= false end
      end
      return true
    end
    function UnitOnTaxi(u) return MockState.onTaxi end
    function UnitIsAFK(u) return MockState.afk end
    function IsInInstance() return MockState.inInstance, MockState.instanceType end
    function IsMounted() return MockState.mounted end
    function IsInGroup() return MockState.inGroup end
    function IsInRaid() return MockState.inRaid end
    function GetNumGroupMembers()
      if not MockState.inGroup and not MockState.inRaid then return 0 end
      return #MockState.groupMembers + 1
    end
    function UnitIsGroupLeader(u) return MockState.isLeader end
    function UnitIsGroupAssistant(u) return MockState.isAssist end
    function GetRaidRosterInfo(idx)
      local m = MockState.groupMembers[idx]
      if not m then return nil end
      local full = m.realm and (m.name .. "-" .. m.realm) or m.name
      return full, m.rank or 0, 1, 60, "Warlock", "WARLOCK", MockState.zone, m.connected ~= false
    end
    function GetRealmName() return MockState.realm end
    function GetRealZoneText() return MockState.zone end
    function GetSubZoneText() return MockState.subZone end
    function GetItemCount(id) if id == 6265 then return MockState.shards end return 0 end
    function InCombatLockdown() return MockState.combat end
    function issecretvalue(v) return MockState.secretSet[v] == true end
    function CheckInteractDistance(unit, dist) return MockState.interactInRange end
    function InitiateTrade(unit) MockState.initiatedTrade[#MockState.initiatedTrade + 1] = unit end
    function GetPlayerTradeMoney() return MockState.playerTradeMoney end
    function GetTargetTradeMoney() return MockState.targetTradeMoney end
    function PlaySound(id, ch) MockState.soundsPlayed[#MockState.soundsPlayed + 1] = id end
    function FlashClientIcon() MockState.flashedIcon = MockState.flashedIcon + 1 end
    function GetCursorPosition() return 100, 100 end

    C_Item = {
      GetItemCount = function(id) if id == 6265 then return MockState.shards end return 0 end
    }

    C_Spell = {
      GetSpellName = function(id)
        if id == 698 then return "Ritual of Summoning" end
        return nil
      end
    }

    C_Map = {
      GetBestMapForUnit = function(u)
        if u == "player" then return MockState.mapID end
        return nil
      end,
      GetMapInfo = function(mapID)
        if not mapID or mapID <= 0 then return nil end
        return { mapID = mapID, mapType = MockState.mapType, name = MockState.zone }
      end,
      GetPlayerMapPosition = function(mapID, unit)
        if not mapID or mapID <= 0 or MockState.mapX == nil then return nil end
        return {
          GetXY = function() return MockState.mapX, MockState.mapY end
        }
      end,
      GetMapArtLayers = function(mapID)
        if MockState.mapArtLayers then return MockState.mapArtLayers[mapID] or MockState.mapArtLayers end
        return nil
      end,
      GetMapArtLayerTextures = function(mapID, layerIndex)
        if MockState.mapArtTextures then return MockState.mapArtTextures[mapID] or MockState.mapArtTextures end
        return nil
      end,
      GetWorldPosFromMapPos = function(mapID, pos)
        if MockState.worldPosFn then return MockState.worldPosFn(mapID, pos) end
        return nil
      end,
      GetMapPosFromWorldPos = function(contID, worldPos, mapID)
        if MockState.mapPosFn then return MockState.mapPosFn(contID, worldPos, mapID) end
        return nil
      end,
    }

    C_FriendList = {
      ShowFriends = function() MockState.friendRefreshes = MockState.friendRefreshes + 1 end,
      GetFriendInfo = function(name)
        if not name then return nil end
        return MockState.friends[name:lower()]
      end,
    }

    C_GuildInfo = {
      GuildRoster = function() MockState.guildRefreshes = MockState.guildRefreshes + 1 end,
    }

    function IsInGuild() return MockState.inGuild end
    function GetNumGuildMembers() return #MockState.guildMembers end
    function GetGuildRosterInfo(i)
      local g = MockState.guildMembers[i]
      if not g then return nil end
      -- Slot 9 is isOnline (slot 8 is officerNote).
      return g.name, "Member", 1, 60, "Warlock", "Orgrimmar", "", "SECRET_OFFICER_NOTE", g.online == true
    end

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
        return MockState.sendAddonResult
      end,
      SendChatMessage = function(msg, chatType, lang, chanId)
        MockState.sentChat[#MockState.sentChat + 1] = {
          msg = msg, chatType = chatType, chanId = chanId
        }
      end,
    }

    C_PartyInfo = {
      InviteUnit = function(name)
        MockState.invited[#MockState.invited + 1] = name
      end,
      LeaveParty = function()
        MockState.leftParty = MockState.leftParty + 1
        MockState.inGroup = false
        MockState.inRaid = false
      end,
    }
    function InviteUnit(name) MockState.invited[#MockState.invited + 1] = name end
    function UninviteUnit(name) MockState.uninvited[#MockState.uninvited + 1] = name end
    function AcceptGroup() MockState.acceptedGroup = MockState.acceptedGroup + 1 end
    function LeaveParty() C_PartyInfo.LeaveParty() end

    C_SummonInfo = {
      ConfirmSummon = function() MockState.confirmedSummon = MockState.confirmedSummon + 1 end,
      GetSummonConfirmTimeLeft = function() return MockState.summonTimeLeft end,
      GetSummonConfirmSummoner = function() return MockState.summonSummoner end,
    }
    function ConfirmSummon() C_SummonInfo.ConfirmSummon() end

    function StaticPopup_FindVisible(which) return MockState.popups[which] end
    function StaticPopup_Hide(which) MockState.hiddenPopups[#MockState.hiddenPopups + 1] = which end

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
      MockState.joinedAttempts[#MockState.joinedAttempts + 1] = name
      if MockState.refusedChannels[name] then
        return
      end
      if not MockState.channels[name] then
        local nextId = 10
        while MockState.channelById[nextId] do nextId = nextId + 1 end
        MockState.channels[name] = nextId
        MockState.channelById[nextId] = name
      end
    end
    function JoinChannelByName(name) JoinTemporaryChannel(name) end
    function LeaveChannelByName(name)
      local id = MockState.channels[name]
      if id then
        MockState.channels[name] = nil
        MockState.channelById[id] = nil
      end
    end

    function SendChatMessage(msg, chatType, lang, chanId)
      MockState.sentChat[#MockState.sentChat + 1] = {
        msg = msg, chatType = chatType, chanId = chanId
      }
    end
    function ChatFrame_OpenChat(text)
      MockState.chatOpened[#MockState.chatOpened + 1] = text
    end
    function ChatFrame_SendTell(target)
      MockState.tellsOpened[#MockState.tellsOpened + 1] = target
    end
    function ReloadUI()
      MockState.reloaded = MockState.reloaded + 1
    end
    function Logout()
      MockState.loggedOut = MockState.loggedOut + 1
    end

    DEFAULT_CHAT_FRAME = {
      AddMessage = function(_, line)
        MockState.prints[#MockState.prints + 1] = tostring(line)
      end
    }

    local function NewMockTexture()
      local t = {
        _texture = nil,
        _shown = true,
        _alpha = 1,
        _color = nil,
        _vertexColor = nil,
      }
      function t:SetTexture(path, ...) self._texture = path; MockState.textures[#MockState.textures + 1] = path end
      function t:SetColorTexture(...) self._color = { ... } end
      function t:SetVertexColor(...) self._vertexColor = { ... } end
      function t:SetBlendMode(m) self._blend = m end
      function t:SetHorizTile() end
      function t:SetVertTile() end
      function t:SetTexCoord(...) self._texCoord = { ... } end
      function t:SetAlpha(a) self._alpha = a end
      function t:SetSize(w, h) self._w, self._h = w, h end
      function t:SetWidth(w) self._w = w end
      function t:GetWidth() return self._w or 0 end
      function t:GetHeight() return self._h or 0 end
      function t:SetHeight(h) self._h = h end
      function t:SetPoint(...) end
      function t:ClearAllPoints() end
      function t:Show() self._shown = true end
      function t:Hide() self._shown = false end
      function t:IsShown() return self._shown end
      return t
    end

    function setglobal(k, v) _G[k] = v end

    local function FireHooks(w, ev, ...)
      local list = w._hooksList and w._hooksList[ev]
      if list then
        for i = 1, #list do list[i](w, ...) end
      end
    end

    local function NewMockWidget(wtype, name, parent)
      local w = {
        _type = wtype,
        _name = name,
        _parent = parent,
        _shown = true,
        _attrs = {},
        _scripts = {},
        _hooks = {},
        _hooksList = {},
        _text = "",
        _backdrop = nil,
        _alpha = 1,
        _focused = false,
        _level = 1,
        _w = 0,
        _h = 0,
      }
      function w:SetSize(a, b) self._w, self._h = a, b end
      function w:SetWidth(a) self._w = a end
      function w:SetHeight(b) self._h = b end
      function w:GetWidth() return self._w end
      function w:GetHeight() return self._h end
      function w:GetLeft() return self._left or 100 end
      function w:GetRight() return self._right or (100 + self._w) end
      function w:GetTop() return self._top or 500 end
      function w:GetBottom() return self._bottom or (500 - self._h) end
      function w:SetPoint(...) self._lastPoint = { ... } end
      function w:SetScale(s) self._scale = s end
      function w:GetScale() return self._scale or 1 end
      function w:SetAllPoints(...) end
      function w:ClearAllPoints() end
      function w:SetFrameStrata(s) self._strata = s end
      function w:SetFrameLevel(l) self._level = l end
      function w:GetFrameLevel() return self._level end
      function w:SetMovable(b) end
      function w:SetClampedToScreen(b) self._clamped = b and true or false end
      function w:EnableMouse(b) end
      function w:EnableMouseWheel(b) self._mouseWheel = b end
      function w:SetClipsChildren(b) self._clipsChildren = b end
      function w:SetEnabled(b) self._enabled = b and true or false end
      function w:IsEnabled() return self._enabled ~= false end
      function w:SetMotionScriptsWhileDisabled(b) self._motionWhileDisabled = b and true or false end
      function w:RegisterForDrag(...) end
      function w:RegisterForClicks(...) end
      function w:RegisterEvent(e) end
      function w:SetScript(k, fn)
        self._scripts[k] = fn
        self._hooks[k] = nil
        self._hooksList[k] = nil
      end
      function w:GetScript(k) return self._scripts[k] end
      function w:HookScript(k, fn)
        self._hooks[k] = fn
        self._hooksList[k] = self._hooksList[k] or {}
        self._hooksList[k][#self._hooksList[k] + 1] = fn
      end
      function w:SetAttribute(k, v) self._attrs[k] = v end
      function w:GetAttribute(k) return self._attrs[k] end
      function w:SetBackdrop(bd) MockState.setBackdropCalls = MockState.setBackdropCalls + 1; self._backdrop = bd end
      function w:SetBackdropColor(...) end
      function w:SetBackdropBorderColor(...) end
      function w:SetAlpha(a) self._alpha = a end
      function w:GetAlpha() return self._alpha end
      function w:SetText(t) self._text = tostring(t or "") end
      function w:GetText() return self._text end
      function w:SetAutoFocus(b) end
      function w:SetFontObject(f) end
      function w:SetTextColor(...) self._textColor = { ... } end
      function w:SetTextInsets(...) end
      function w:SetWordWrap(b) self._wordWrap = b end
      function w:SetJustifyH(h) self._justifyH = h end
      function w:HasFocus() return self._focused end
      function w:SetFocus() self._focused = true end
      function w:ClearFocus()
        local was = self._focused
        self._focused = false
        if was and self._scripts["OnEditFocusLost"] then self._scripts["OnEditFocusLost"](self) end
      end
      function w:Show()
        local was = self._shown
        self._shown = true
        if not was then
          if self._scripts["OnShow"] then self._scripts["OnShow"](self) end
          FireHooks(self, "OnShow")
        end
      end
      function w:Hide()
        local was = self._shown
        self._shown = false
        if was then
          if self._scripts["OnHide"] then self._scripts["OnHide"](self) end
          FireHooks(self, "OnHide")
        end
      end
      function w:IsShown() return self._shown end
      function w:StartMoving() end
      function w:StopMovingOrSizing() end
      function w:GetCenter() return 100, 100 end
      function w:GetEffectiveScale() return 1 end
      function w:CreateFontString() return NewMockWidget("FontString", nil, self) end
      function w:CreateTexture() return NewMockTexture() end
      if name then
        _G[name] = w
        MockState.frames[name] = w
      end
      return w
    end

    UIParent = NewMockWidget("Frame", "UIParent")
    Minimap = NewMockWidget("Frame", "Minimap")
    GameTooltip = NewMockWidget("GameTooltip", "GameTooltip")
    GameTooltip._lines = {}
    function GameTooltip:SetOwner() self._lines = {} end
    function GameTooltip:AddLine(txt) self._lines[#self._lines + 1] = tostring(txt or "") end

    function CreateFrame(wtype, name, parent, template)
      local w = NewMockWidget(wtype, name, parent)
      w._template = template
      return w
    end

    SlashCmdList = {}
    OpenSummonDB = nil

    ${initOverridesLua}
  `;

  const rc = lauxlib.luaL_dostring(L, to_luastring(mockBootstrap));
  if (rc !== lua.LUA_OK) {
    throw new Error("Mock bootstrap failed: " + to_jsstring(lua.lua_tostring(L, -1)));
  }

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

function evalLuaJson(L, expr, label) {
  const wrapped = `
    local function __esc(s)
      return tostring(s):gsub("\\\\", "\\\\\\\\"):gsub('"', '\\\\"'):gsub("\\n", "\\\\n"):gsub("\\r", "")
    end
    local function __enc(v)
      local tv = type(v)
      if tv == "nil" then return "null"
      elseif tv == "boolean" then return v and "true" or "false"
      elseif tv == "number" then return tostring(v)
      elseif tv == "string" then return '"' .. __esc(v) .. '"'
      elseif tv == "table" then
        local isArr = (#v > 0)
        if isArr then
          local parts = {}
          for i = 1, #v do parts[i] = __enc(v[i]) end
          return "[" .. table.concat(parts, ",") .. "]"
        else
          local parts = {}
          for k, val in pairs(v) do
            parts[#parts + 1] = '"' .. __esc(k) .. '":' .. __enc(val)
          end
          return "{" .. table.concat(parts, ",") .. "}"
        end
      end
      return "null"
    end
    __JSON_OUT = __enc(${expr})
  `;
  runLua(L, wrapped, label);
  lua.lua_getglobal(L, to_luastring("__JSON_OUT"));
  const jsonStr = to_jsstring(lua.lua_tostring(L, -1));
  lua.lua_pop(L, 1);
  return JSON.parse(jsonStr);
}

const suites = [
  {
    name: "1. Zero-VIP Fairness, StateRank, seats==nil vs 0 & Chat Tie-Demotion",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- Driver A: expensive (10g), forged f[25], f[34], and Q f[3]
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
        assert(list[1].name == "Fair Lock", "Cheaper driver MUST beat flagged expensive driver")
        assert(OS.db.stats.ignoredVigFlags == 1, "Expected 1 ignored flag")
        assert(OS.db.stats.ignoredVigProofs == 1, "Expected 1 ignored proof")

        -- StateRank: open free (1) < open queued (2) < open seats==0 (3) < busy (4) < paused (5)
        assert(OS.FairSort.StateRank("open", 0, nil) == 1, "seats==nil must remain rank 1")
        assert(OS.FairSort.StateRank("open", 1, nil) == 2, "queued open must be rank 2")
        assert(OS.FairSort.StateRank("open", 0, 0) == 3, "open seats==0 must be rank 3")
        assert(OS.FairSort.StateRank("busy", 0, 2) == 4, "busy must be rank 4")
        assert(OS.FairSort.StateRank("paused", 0, 2) == 5, "paused must be rank 5")

        -- Equal-tie ordering: structured [OS]/[W] beats readOnly [Chat], seats==nil beats seats==0
        local ranked = OS.FairSort.Sort({
          { key = "chatguy", name = "ChatGuy", dest = "Orgrimmar", state = "open", price = 50000, queue = 0, readOnly = true, seats = nil },
          { key = "fullguy", name = "FullGuy", dest = "Orgrimmar", state = "open", price = 50000, queue = 0, readOnly = false, seats = 0 },
          { key = "openguy", name = "OpenGuy", dest = "Orgrimmar", state = "open", price = 50000, queue = 0, readOnly = false, seats = nil },
        }, { hour = 10, dest = "Orgrimmar" })
        assert(ranked[1].key == "openguy", "Structured open(nil) must rank 1")
        assert(ranked[2].key == "chatguy", "Structured rank 1 [Chat] still beats seats==0 rank 3")
        assert(ranked[3].key == "fullguy", "open(seats==0) must rank 3")

        -- Hourly TieHash rotation & letDown 24h TTL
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
        assert(distinct >= 2, "TieHash must rotate leaders across hours")

        local ldActive = OS.FairSort.Sort(equal, { hour = 1, epoch = 100000, dest = "Orgrimmar", letDown = { alpha = 99000 } })
        assert(ldActive[#ldActive].key == "alpha", "Active epoch letDown must sort last")
        local ldExpired = OS.FairSort.Sort(equal, { hour = 1, epoch = 200000, dest = "Orgrimmar", letDown = { alpha = 10000 } })
        local ldBase = OS.FairSort.Sort(equal, { hour = 1, epoch = 200000, dest = "Orgrimmar" })
        assert(ldExpired[1].key == ldBase[1].key, "Expired >24h letDown must not penalize")
      `,
        "Zero-VIP Fairness"
      );
    },
  },
  {
    name: "2. Cross-Network Dedupe, Faction/Self Rejection & Identity",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- Identity helpers preserve hyphenated names & realms, strip own realm only
        assert(OS.CleanName("Jean-Luc-EU-PvE") == "Jean-Luc", "Must strip own hyphenated realm only")
        assert(OS.CleanName("Jean-Luc-OtherRealm") == "Jean-Luc-OtherRealm", "Must keep foreign realm")
        assert(OS.Key("Two Word-EU-PvE") == "two word", "Canonical same-realm key mismatch")

        -- Reject self-driver, nil faction, and mismatched faction
        assert(OS.AdapterHost.ReportDriver("native", { name = "Test Warlock", dest = "Gadgetzan", price = 50000, faction = "H" }) == false)
        assert(OS.AdapterHost.ReportDriver("native", { name = "No Faction", dest = "Gadgetzan", price = 50000 }) == false)
        assert(OS.AdapterHost.ReportDriver("native", { name = "Ally Lock", dest = "Gadgetzan", price = 50000, faction = "A" }) == false)

        -- Cross-network merge (exact timestamp tie: native price wins over wuber, seats==nil preserved)
        OS.AdapterHost.ReportDriver("chat", { name = "Shared Warlock-EU-PvE", dest = "Gadgetzan", price = 80000, state = "open", faction = "H", readOnly = true, ts = 1000 })
        OS.AdapterHost.ReportDriver("wuber", { name = "Shared Warlock", dest = "Gadgetzan", price = 75000, state = "open", faction = "H", queue = 1, readOnly = false, ts = 1000 })
        OS.AdapterHost.ReportDriver("native", { name = "Shared Warlock", dest = "Gadgetzan", price = 70000, state = "open", faction = "H", queue = 0, readOnly = false, ts = 1000 })

        local list = OS.AdapterHost.GetDrivers("Gadgetzan")
        assert(#list == 1, "Expected 1 merged driver, got " .. #list)
        assert(list[1].price == 70000, "Structured native sighting must win exact tie, got " .. list[1].price)
        assert(list[1].seats == nil, "Merged seats==nil must remain nil")
        assert(not list[1].readOnly, "Merged row should not be readOnly when structured sightings exist")
        assert(#list[1].sources == 3, "Expected 3 merged sources")
      `,
        "Cross-Network Dedupe & Identity"
      );
    },
  },
  {
    name: "3. Wuber World Map Pin Beacon, f[17] Anti-Spoof, Overflow Walk & Q Jitter",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        OS.db.driver.ruleset = "US-HC" -- code "J"; MockState.guid serverId = 4454 => realmClaim "J4454"
        local longNote = string.rep("A", 45)
        OS.Driver.Open("Riverglades", 100000, 3, longNote)

        local foundWuber = nil
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "WUBER" and m.msg:sub(1, 4) == "D~1~" then
            foundWuber = m.msg
          end
        end
        assert(foundWuber ~= nil, "Expected outbound WUBER D beacon")
        assert(#foundWuber <= 250, "WUBER beacon exceeded 250 bytes: " .. #foundWuber)
        local p = OS.Split(foundWuber, "~")
        -- parts[3] = f[1], so f[k] is p[k+2]
        assert(p[3] == "Riverglades", "f[1] dest mismatch")
        assert(p[4] == "1454", "f[2] mapID mismatch: " .. tostring(p[4]))
        assert(p[5] == "452", "f[3] rounded x mismatch: " .. tostring(p[5]))
        assert(p[6] == "638", "f[4] rounded y mismatch: " .. tostring(p[6]))
        assert(tonumber(p[7]) >= 5000, "f[5] price must be >= 5000")
        assert(p[12] == "H", "f[10] faction mismatch")
        assert(p[16] == "", "f[14] must be blank before hearing peers")
        assert(p[18] == "1", "f[16] must be 1")
        assert(p[19] == "", "f[17] summoner must be blank when self summons")
        assert(p[27] == "" or p[27] == nil, "f[25] must be blank")
        assert(p[31] == "J", "f[29] rulesetCode mismatch: " .. tostring(p[31]))
        assert(p[34] == "J4454", "f[32] realmClaim mismatch: " .. tostring(p[34]))
        assert(p[36] == "" or p[36] == nil, "f[34] must be blank")

        -- Price < 5000c (including 0 = Ask) MUST skip Wuber D while keeping Native D
        MockState.sentAddon = {}
        OS.Driver.Open("Riverglades", 2000, 3, "Cheap")
        local wuberSent, nativeSent = false, false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 4) == "D~1~" then wuberSent = true end
          if MockState.sentAddon[i].prefix == "OPENSUM" and MockState.sentAddon[i].msg:sub(1, 4) == "D~1~" then nativeSent = true end
        end
        assert(not wuberSent, "Must skip WUBER D when price < 5000c")
        assert(nativeSent, "Must still send OPENSUM D when price < 5000c")

        -- f[17] anti-spoof + GUILD/PARTY channel rejection
        local fSpoof = {}
        for i = 1, 35 do fSpoof[i] = "" end
        fSpoof[1] = "Kargath"
        fSpoof[5] = "50000"
        fSpoof[7] = "open"
        fSpoof[10] = "H"
        fSpoof[17] = "Victim Lock"
        fSpoof[33] = "999"
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fSpoof, "~"), "GUILD", "Evil Guy")
        assert(#OS.AdapterHost.GetDrivers("Kargath") == 0, "Must reject GUILD D beacon")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fSpoof, "~"), "CHANNEL", "Real Sender")
        local kList = OS.AdapterHost.GetDrivers("Kargath")
        assert(#kList == 1 and kList[1].name == "Real Sender", "Must bind D to sender, NOT f[17]")
        assert(kList[1].wuberHour == nil, "Must never leak f[33] wuberHour into sighting")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "X~1~Kargath", "CHANNEL", "Real Sender")
        assert(#OS.AdapterHost.GetDrivers("Kargath") == 0, "Sender-bound X must remove Real Sender")

        -- Q quiet (15s) + jitter (0.5..3.0s)
        OS.Driver.Open("Riverglades", 100000, 3)
        MockState.sentAddon = {}
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Some Rider")
        MockState.time = MockState.time + 5
        OS.RunTickers()
        local qRepliesEarly = 0
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 4) == "Q~1~" then qRepliesEarly = qRepliesEarly + 1 end
        end
        assert(qRepliesEarly == 0, "Q must respect 15s quiet window")
        MockState.time = MockState.time + 16
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Some Rider")
        MockState.time = MockState.time + 4
        OS.RunTickers()
        local dReplyAfterQuiet = 0
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 4) == "D~1~" then dReplyAfterQuiet = dReplyAfterQuiet + 1 end
        end
        assert(dReplyAfterQuiet >= 1, "Q after quiet window must reply after jitter")

        -- Outbound portal -> waiting
        local events = {}
        OS.On("RIDE_EVENT", function(e) events[#events + 1] = e end)
        MockState.sentAddon = {}
        local wuber = OS.AdapterHost.Get("wuber")
        wuber:SendStage("Rider One", "AbCdEf", "portal", "Test Warlock", { "Alt Clicker" })
        local sentS = MockState.sentAddon[#MockState.sentAddon].msg
        assert(sentS:find("~waiting~", 1, true), "Outbound portal must encode as waiting: " .. sentS)
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "S~1~AbCdEf~waiting~Payee Lock~Crew One", "WHISPER", "Some Driver")
        assert(events[#events].stage == "portal" and events[#events].payee == "Payee Lock", "Inbound S waiting/payee parse failed")

        -- Overflow channel walk on WRONG_PASSWORD (4s gap)
        OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", "8. WuberRideH", "", "", 0, 8, "WuberRideH")
        assert(MockState.channels["WuberRideH"] == nil, "WuberRideH must be left on WRONG_PASSWORD")
        assert(wuber:Stats().walkIndex == 2, "Walk index should advance to slot 2")
        MockState.time = MockState.time + 5
        OS.RunTickers()
        assert(wuber:Stats().channel == "WuberLiftH", "Must walk to WuberLiftH after 4s gap, got " .. wuber:Stats().channel)
        local round2 = wuber.PrimaryChannels(2)
        assert(round2[1] == "WuberRideH2" and #round2 == 12, "Round 2 channel naming mismatch")
      `,
        "Wuber World Map Pin & Wire"
      );
    },
  },
  {
    name: "4. PublicChat Mage-Portal Exclusion, Money Formats, BUY Priority & 900s Cooldown",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        local chat = OS.AdapterHost.Get("chat")
        -- Mage portal / taxi exclusions
        assert(chat.ParseLine("WTS port to Orgrimmar 2g", "Mage Guy") == nil, "Must ignore 'port'")
        assert(chat.ParseLine("WTS portal to Stormwind", "Mage Guy") == nil, "Must ignore 'portal'")
        assert(chat.ParseLine("Need taxi to Kargath", "Guy") == nil, "Must ignore 'taxi'")
        assert(chat.ParseLine("WTS summon to Orgrimmar in 5s fast!", "Speed Lock") ~= nil)

        -- Money parsing & duration ignoring
        assert(chat.ExtractPrice("wts summon to kargath 1g 50s") == 15000, "1g 50s failed")
        assert(chat.ExtractPrice("wts summon to kargath 100s") == 10000, "100s failed")
        assert(chat.ExtractPrice("wts summon to kargath 1,5g") == 15000, "1,5g failed")
        assert(chat.ExtractPrice("wts summon to kargath 1,000g") == 10000000, "1,000g failed")
        assert(chat.ExtractPrice("wts summon to kargath in 5s") == 0, "in 5s duration must not parse as 5s price")

        -- BUY priority over "123"/"inv" when combined with "need"/"wtb"/"lf"
        local pBuy = chat.ParseLine("need summon to Kargath 123 inv", "Need Rider")
        assert(pBuy and pBuy.kind == "demand", "need+123+inv must parse as demand")

        -- Whisper ignored, Channel parsed with seats==nil and demand deduped by senderKey
        OS.FireWowEvent("CHAT_MSG_WHISPER", "WTS summon to Kargath 10g", "Whisper Lock")
        assert(#OS.AdapterHost.GetDrivers("Kargath") == 0, "Must never parse CHAT_MSG_WHISPER")

        OS.FireWowEvent("CHAT_MSG_CHANNEL", "WTS summon to Kargath 1g 50s", "Chat Lock-EU-PvE", "", "4. Services")
        local cDrivers = OS.AdapterHost.GetDrivers("Kargath")
        assert(#cDrivers == 1 and cDrivers[1].seats == nil and cDrivers[1].price == 15000, "Chat driver must have seats==nil and 1g 50s")

        OS.FireWowEvent("CHAT_MSG_CHANNEL", "WTB summon to Riverglades", "Rider One", "", "4. Services")
        OS.FireWowEvent("CHAT_MSG_CHANNEL", "LF summon to Riverglades 123", "Rider One", "", "4. Services")
        local gaps = OS.Rider.DemandGaps()
        assert(#gaps == 1 and gaps[1].demand == 1, "Same senderKey demand must dedupe to 1, got " .. tostring(gaps[1] and gaps[1].demand))

        -- 900s /Services cooldown & strict Services base-name check
        MockState.channels["GuildServices"] = 9
        MockState.channelById[9] = "GuildServices"
        local okGS, errGS = chat.PostServicesAd("WTS Summon", 9)
        assert(not okGS and errGS == "services_only", "Must refuse GuildServices channel")

        local okSvc = chat.PostServicesAd("WTS Summon to {dest} - {price}")
        assert(okSvc, "First /Services post must succeed")
        assert(#MockState.sentChat == 1 and MockState.sentChat[1].chanId == 4)
        local okCD, errCD, rem = chat.PostServicesAd("WTS Summon to {dest}")
        assert(not okCD and errCD == "cooldown" and rem > 800, "Second post inside 900s must fail with cooldown")
        MockState.epoch = MockState.epoch + 901
        local okAfter = chat.PostServicesAd("WTS Summon to {dest}")
        assert(okAfter, "Post after 900s cooldown must succeed")
      `,
        "PublicChat & /Services Cooldown"
      );
    },
  },
  {
    name: "5. Driver Auto-Pause, Dynamic Raid Seats, Crew Roster & Click Helpers",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        OS.Driver.Open("Orgrimmar", 100000, 3)
        local sh = OS.Driver.GetShift()
        assert(sh.mapID == 1454 and math.abs(sh.x - 0.452) < 0.001, "Shift must carry C_Map coords")
        assert(sh.seats == 4, "Solo auto seats must be 5 - 1 = 4, got " .. tostring(sh.seats))

        -- Raid mode seats (up to 39/40, no 4-seat clamp)
        MockState.inRaid = true
        MockState.inGroup = true
        MockState.groupMembers = {
          { unit = "raid1", name = "Test Warlock", connected = true },
          { unit = "raid2", name = "Clicker A", connected = true },
          { unit = "raid3", name = "Clicker B", connected = false },
        }
        OS.Driver.AddCrew("Clicker A")
        OS.Driver.AddCrew("Clicker B")
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        assert(OS.Driver.GetShift().seats == 36, "Raid auto seats must be 40 - 4 = 36, got " .. tostring(OS.Driver.GetShift().seats))
        assert(OS.Driver.CrewOnlineCount() == 1, "Only Clicker A is connected, got " .. OS.Driver.CrewOnlineCount())

        -- manualPause must NOT be overwritten by combat/shards; encounter reason captured
        OS.Driver.Pause("manual", true)
        MockState.restricted[1] = true -- Encounter
        OS.Driver.EvaluateAutoPause()
        assert(OS.Driver.pauseReason == "manual", "Manual pause reason must survive transient encounter")
        assert(OS.Driver.autoPausedReason == "encounter", "Expected encounter autoPausedReason")
        MockState.restricted[1] = false
        OS.Driver.Resume()
        assert(OS.Driver.state == "open")

        -- Instance, taxi, AFK, and BAG_UPDATE_DELAYED auto-pause
        MockState.inInstance = true
        OS.Driver.EvaluateAutoPause()
        assert(OS.Driver.state == "paused" and OS.Driver.pauseReason == "instance")
        MockState.inInstance = false
        MockState.onTaxi = true
        OS.Driver.EvaluateAutoPause()
        assert(OS.Driver.pauseReason == "taxi")
        MockState.onTaxi = false
        MockState.afk = true
        OS.FireWowEvent("PLAYER_FLAGS_CHANGED", "player")
        assert(OS.Driver.pauseReason == "afk")
        MockState.afk = false
        MockState.shards = 0
        OS.FireWowEvent("BAG_UPDATE_DELAYED")
        assert(OS.Driver.pauseReason == "shards")
        MockState.shards = 5
        OS.FireWowEvent("BAG_UPDATE_DELAYED")
        assert(OS.Driver.state == "open")

        -- Solo-safe OnInviteClicked, KickRider, OpenTradeWith, OnSummonClicked cast confirm, Close
        MockState.inRaid = false
        MockState.inGroup = false
        MockState.groupMembers = {}
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~ReqOne~Orgrimmar~100000~0~0~0.2.0", "WHISPER", "Rider One")
        assert(#OS.Driver.queue == 1)
        assert(OS.Driver.OnInviteClicked("ReqOne") == true, "Solo invite must succeed")
        assert(OS.Driver.queue[1].stage == "invited")
        assert(MockState.invited[#MockState.invited] == "Rider One")

        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Rider One", connected = true } }
        assert(OS.Driver.FindUnitToken("Rider One") == "party1")
        assert(OS.Driver.OpenTradeWith("ReqOne") == true)
        assert(MockState.initiatedTrade[#MockState.initiatedTrade] == "party1")

        local _, pRes = OS.Driver.OnSummonClicked("ReqOne")
        assert(pRes == "pending_cast")
        OS.FireWowEvent("UNIT_SPELLCAST_START", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "summoning")
        OS.FireWowEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "portal")

        assert(OS.Driver.KickRider("ReqOne") == true)
        assert(MockState.uninvited[#MockState.uninvited] == "Rider One")
        assert(#OS.Driver.queue == 0, "KickRider must remove kicked rider from queue")

        OS.Driver.Close()
        assert(#OS.Driver.queue == 0, "Driver.Close must clear queue")
      `,
        "Driver Auto-Pause, Seats & Click Helpers"
      );
    },
  },
  {
    name: "6. v1->v2 DB Migration, Blocklist Silent Drop, Rider Safety & Places Fixes",
    run() {
      const L = createLuaState(`
        OpenSummonDB = {
          version = "0.1.0",
          driver = { price = 0, adCooldown = 50, minShards = 1 },
          rider = {
            hidden = { ["shady guy"] = true },
            letDown = { ["flaky lock"] = true },
            favs = {},
          },
          ui = { activeTab = "fairness" },
        }
      `);
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- Migration ran BEFORE EnsureDB
        assert(OS.db.schemaVersion == 2, "Expected schemaVersion 2")
        assert(OS.db.ui.activeTab == "ride", "fairness tab must migrate to ride")
        assert(OS.db.blocklist["shady guy"] ~= nil and OS.db.blocklist["shady guy"].role == "driver", "hidden must migrate to blocklist")
        assert(next(OS.db.rider.hidden) == nil, "live rider.hidden must be cleared")
        assert(OS.db.rider._hiddenBackupV1["shady guy"] == true, "backup must preserve v1 hidden")
        assert(type(OS.db.rider.letDown["flaky lock"]) == "number", "boolean letDown must migrate to epoch")
        assert(OS.db.driver.adCooldown == 300, "adCooldown must clamp >= 300")

        -- Blocklist silent drop on Driver (zero replies!)
        OS.Driver.Open("Orgrimmar", 0, 3) -- 0 = Ask
        assert(OS.FormatMoney(0) == "Ask")
        OS.Block.Add("Blocked Rider", "rider", "spam")
        MockState.sentAddon = {}
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~BlkOne~Orgrimmar~0~0~0~0.2.0", "WHISPER", "Blocked Rider")
        assert(#OS.Driver.queue == 0, "Blocked rider must not enter queue")
        assert(#MockState.sentAddon == 0, "Blocked rider must get ZERO replies")
        assert(OS.db.stats.blockedDrops == 1, "Expected blockedDrops == 1")
        OS.Driver.Close()

        -- Rider hides blocked driver, QuickBook skips seats==0, crewKeys + trade overpay + UI_INFO_MESSAGE
        OS.AdapterHost.ReportDriver("native", { name = "Shady Guy", dest = "Orgrimmar", price = 50000, state = "open", faction = "H", seats = 2 })
        OS.AdapterHost.ReportDriver("native", { name = "Full Driver", dest = "Orgrimmar", price = 50000, state = "open", faction = "H", seats = 0 })
        OS.AdapterHost.ReportDriver("native", { name = "Good Driver", dest = "Orgrimmar", price = 80000, state = "open", faction = "H", seats = 2 })
        local visible = OS.AdapterHost.GetDrivers("Orgrimmar")
        assert(#visible == 2 and visible[1].name == "Good Driver" and visible[2].name == "Full Driver", "Blocked driver must be hidden and seats==0 ranked after open")

        local okQB, active = OS.Rider.QuickBook("Orgrimmar")
        assert(okQB and active.driver == "Good Driver", "QuickBook must skip seats==0 and pick Good Driver")

        -- S event with crewKeys + late N ignored once summoning + StaticPopup_FindVisible
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "S~1~" .. active.id .. "~summoning~Good Driver~Helper Alt", "WHISPER", "Spoofed Guy")
        assert(OS.Rider.active.stage == "queued", "Spoofed RIDE_EVENT sender must be ignored")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "S~1~" .. active.id .. "~summoning~Good Driver~Helper Alt", "WHISPER", "Good Driver")
        assert(OS.Rider.active.stage == "summoning" and OS.Rider.active.crewKeys["helper alt"] == true)
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "N~1~" .. active.id .. "~busy", "WHISPER", "Good Driver")
        assert(OS.Rider.active ~= nil, "Late N after summoning must be ignored")

        MockState.popups["PARTY_INVITE"] = {}
        OS.db.rider.autoAcceptInvite = false
        OS.FireWowEvent("PARTY_INVITE_REQUEST", "Helper Alt")
        assert(OS.Rider.pendingInviteFrom == "Helper Alt", "Crew alt invite must be recognized")
        assert(OS.Rider.AcceptPendingInvite() == true)
        assert(MockState.popups["PARTY_INVITE"].inviteAccepted == 1, "Must set dialog.inviteAccepted = 1")
        OS.db.rider.autoAcceptInvite = true

        -- Trade safety: overpay warning >=3x (skipped when price == 0) + ERR_TRADE_COMPLETE -> paid
        MockState.npcName = "Helper Alt"
        OS.FireWowEvent("TRADE_SHOW")
        MockState.playerTradeMoney = 240000 -- 3x 80000
        OS.FireWowEvent("TRADE_MONEY_CHANGED")
        local foundOverpay = false
        for i = 1, #MockState.prints do
          if MockState.prints[i]:find("3x or more", 1, true) then foundOverpay = true end
        end
        assert(foundOverpay, "Expected 3x overpay warning")
        OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
        assert(OS.Rider.active.stage == "paid", "Expected paid stage on ERR_TRADE_COMPLETE")

        -- Skip overpay warning when agreed price == 0
        OS.Rider.active.price = 0
        MockState.prints = {}
        OS.FireWowEvent("TRADE_SHOW")
        MockState.playerTradeMoney = 500000
        OS.FireWowEvent("TRADE_MONEY_CHANGED")
        for i = 1, #MockState.prints do
          assert(not MockState.prints[i]:find("3x or more", 1, true), "Must skip overpay warning when price == 0")
        end

        -- Places.lua fixes
        assert(OS.Places.Match("epl").key == "eastern plaguelands")
        assert(OS.Places.Match("aq40").key == "aq40" and OS.Places.Match("aq20").key == "aq20")
        assert(OS.Places.Match("dm") == nil and OS.Places.Match("dme").key == "dire maul")
        assert(OS.Places.ByKey("sepulcher").key == "the sepulcher")
      `,
        "DB Migration, Blocklist & Rider Safety"
      );
    },
  },
  {
    name: "7. Secret-Value Guards (Strings, Booleans, C_Map) & Outbox Throttle",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        local poison = "SECRET_TOKEN"
        local secretBool = true
        MockState.secretSet[poison] = true
        MockState.combat = poison
        MockState.dead = poison
        MockState.inInstance = poison
        MockState.onTaxi = poison
        MockState.afk = poison
        MockState.restricted[0] = poison
        MockState.mapID = poison

        assert(OS.InCombat() == false, "Secret InCombatLockdown must not read as true")
        assert(OS.IsRestricted() == false, "Secret restriction must not read as true")
        assert(OS.PlayerIsDead() == false)
        assert(OS.PlayerInInstance() == false)
        assert(OS.PlayerOnTaxi() == false)
        assert(OS.PlayerIsAFK() == false)
        local mid, mx, my = OS.Places.Coords()
        assert(mid == 0 and mx == 0 and my == 0, "Secret C_Map must safely return 0,0,0")

        -- Tainted chat/addon payloads must not throw
        OS.FireWowEvent("CHAT_MSG_CHANNEL", poison, "Normal Sender", "", "4. Services")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", poison, "CHANNEL", "Normal Sender")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", poison, "CHANNEL", "Normal Sender")

        -- Legacy SendAddonMessage throttle result 3/8 -> false, "throttle"
        MockState.sendAddonResult = 3
        local ok3, err3 = OS.SendAddonMsg("OPENSUM", "Q~1~", "CHANNEL", 7)
        assert(not ok3 and err3 == "throttle", "Result 3 must return throttle")
        MockState.sendAddonResult = 8
        local ok8, err8 = OS.SendAddonMsg("OPENSUM", "Q~1~", "CHANNEL", 7)
        assert(not ok8 and err8 == "throttle", "Result 8 must return throttle")
      `,
        "Secret-Value Safety"
      );
    },
  },
  {
    name: "8. UI, Theme.lua Media Mounts, OpenSummonCastButton & Slash Commands",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- Verify Theme.lua mounted all 7 Media/*.tga texture paths cleanly
        local expectedMedia = {
          "corner.tga", "rail_h.tga", "rail_v.tga", "surface.tga",
          "header_bg.tga", "summon_btn.tga", "logo64.tga",
        }
        for i = 1, #expectedMedia do
          local suffix = "Interface\\\\AddOns\\\\OpenSummon\\\\Media\\\\" .. expectedMedia[i]
          local found = false
          for j = 1, #MockState.textures do
            if MockState.textures[j] == suffix then found = true; break end
          end
          assert(found, "Theme.lua did not mount texture " .. suffix)
        end

        -- Fairness tab removed, 3 primary tabs + Blocklist + Settings
        assert(OS.MainWindow.tabs.fairness == nil, "Fairness tab must be removed")
        assert(OS.MainWindow.tabs.ride ~= nil and OS.MainWindow.tabs.drive ~= nil and OS.MainWindow.tabs.networks ~= nil)
        assert(OS.MainWindow.tabs.blocklist ~= nil and OS.MainWindow.tabs.settings ~= nil)

        -- OpenSummonCastButton: UIParent sibling, visible when open, NEVER SetAlpha(0), targeted macro <=255B, combat deferred
        local castBtn = MockState.frames["OpenSummonCastButton"]
        assert(castBtn ~= nil and castBtn._parent == UIParent, "CastButton must be UIParent sibling")
        assert(castBtn:GetAlpha() == 1, "CastButton must never use SetAlpha(0)")
        assert(not castBtn:IsShown(), "CastButton hidden when closed")

        MockState.mounted = true
        OS.Driver.Open("Orgrimmar", 100000, 3)
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~CastOn~Orgrimmar~100000~0~0~0.2.0", "WHISPER", "Target Rider")
        OS.Driver.OnInviteClicked("CastOn")
        assert(castBtn:IsShown(), "CastButton must show when shift is open")
        local macro = castBtn:GetAttribute("macrotext")
        assert(#macro <= 255, "Macro exceeded 255B: " .. #macro)
        assert(macro:find("/dismount", 1, true), "Expected /dismount when mounted")
        assert(macro:find("/targetexact Target Rider", 1, true), "Expected /targetexact in macro: " .. macro)
        assert(macro:find("/cast Ritual of Summoning", 1, true), "Expected /cast Ritual of Summoning")
        assert(macro:find("/p Summoning Target Rider", 1, true), "Expected /p callout in macro")

        -- PostClick ignores down==true, triggers OnSummonClicked on up
        castBtn._scripts["PostClick"](castBtn, "LeftButton", true)
        assert(OS.Driver.pendingSummonReqId == nil, "PostClick must ignore down==true")
        castBtn._scripts["PostClick"](castBtn, "LeftButton", false)
        assert(OS.Driver.pendingSummonReqId == "CastOn", "PostClick must arm pendingSummonReqId")

        -- Combat deferral on Close
        MockState.combat = true
        OS.Driver.Close()
        assert(castBtn:IsShown() and OS.MainWindow.castButtonDirty == true, "Must defer CastButton hide during combat")
        MockState.combat = false
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        assert(not castBtn:IsShown(), "Must hide CastButton after PLAYER_REGEN_ENABLED")

        -- /os fairness prints equality claim + FAIRNESS.md; /os minimap toggles persisted flag
        MockState.prints = {}
        SlashCmdList["OPENSUMMON"]("fairness")
        assert(MockState.prints[#MockState.prints]:find("FAIRNESS.md", 1, true), "/os fairness must mention FAIRNESS.md")
        SlashCmdList["OPENSUMMON"]("minimap")
        assert(OS.db.ui.showMinimap == false, "/os minimap must persist false")
        SlashCmdList["OPENSUMMON"]("minimap")
        assert(OS.db.ui.showMinimap == true, "/os minimap must toggle back true")
      `,
        "UI, Theme & CastButton"
      );
    },
  },
  {
    name: "9. 2-Client E2E Flow (Driver + Crew Alt + Rider)",
    run() {
      const driverL = createLuaState(`
        MockState.playerName = "Driver Lock"
        MockState.guid = "Player-4454-00001111"
        MockState.zone = "Orgrimmar"
        MockState.mapID = 1454
        MockState.mapX = 0.50
        MockState.mapY = 0.50
      `);
      const riderL = createLuaState(`
        MockState.playerName = "Eager Rider"
        MockState.guid = "Player-4454-00002222"
        MockState.zone = "Durotar"
        MockState.mapID = 1411
        MockState.mapX = 0.40
        MockState.mapY = 0.40
      `);

      runLua(driverL, `OpenSummon.FireWowEvent("ADDON_LOADED", "OpenSummon"); OpenSummon.FireWowEvent("PLAYER_LOGIN")`, "E2E Driver boot");
      runLua(riderL, `OpenSummon.FireWowEvent("ADDON_LOADED", "OpenSummon"); OpenSummon.FireWowEvent("PLAYER_LOGIN")`, "E2E Rider boot");

      function relayAddon(fromL, fromName, toL) {
        const msgs = evalLuaJson(fromL, "MockState.sentAddon", "read sentAddon");
        runLua(fromL, "MockState.sentAddon = {}", "clear sentAddon");
        for (const m of msgs) {
          const safeMsg = m.msg.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
          const safePrefix = m.prefix.replace(/"/g, '\\"');
          const safeChat = m.chatType.replace(/"/g, '\\"');
          runLua(
            toL,
            `OpenSummon.FireWowEvent("CHAT_MSG_ADDON", "${safePrefix}", "${safeMsg}", "${safeChat}", "${fromName}")`,
            `relay ${m.prefix}`
          );
        }
        return msgs;
      }

      // 1. Driver opens shift -> relays beacons to Rider -> Rider QuickBooks
      runLua(driverL, `OpenSummon.Driver.AddCrew("Click Helper"); OpenSummon.Driver.Open("Orgrimmar", 100000, 3)`, "Driver open");
      relayAddon(driverL, "Driver Lock", riderL);

      const okBook = evalLuaJson(riderL, `select(1, OpenSummon.Rider.QuickBook("Orgrimmar"))`, "Rider QuickBook");
      assert.equal(okBook, true, "Rider QuickBook should succeed");
      relayAddon(riderL, "Eager Rider", driverL);

      // 2. Driver accepts & invites -> Rider receives S(crewKeys) & PARTY_INVITE_REQUEST from crew alt
      runLua(driverL, `
        local id = OpenSummon.Driver.queue[1].id
        assert(OpenSummon.Driver.OnInviteClicked(id) == true)
      `, "Driver invite");
      relayAddon(driverL, "Driver Lock", riderL);

      runLua(riderL, `
        assert(OpenSummon.Rider.active.stage == "invited")
        assert(OpenSummon.Rider.active.crewKeys["click helper"] == true)
        OpenSummon.db.rider.autoAcceptInvite = false
        OpenSummon.FireWowEvent("PARTY_INVITE_REQUEST", "Click Helper")
        assert(OpenSummon.Rider.AcceptPendingInvite() == true)
        OpenSummon.db.rider.autoAcceptInvite = true
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Driver Lock", connected = true } }
      `, "Rider accept crew invite");

      // 3. Driver clicks CastButton -> spellcast start + channel start (portal) -> Rider accepts summon (Y)
      runLua(driverL, `
        local castBtn = MockState.frames["OpenSummonCastButton"]
        castBtn._scripts["PostClick"](castBtn, "LeftButton", false)
        OpenSummon.FireWowEvent("UNIT_SPELLCAST_START", "player", "Ritual of Summoning", 698)
        OpenSummon.FireWowEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Ritual of Summoning", 698)
      `, "Driver cast summon");
      relayAddon(driverL, "Driver Lock", riderL);

      runLua(riderL, `
        assert(OpenSummon.Rider.active.stage == "portal", "Rider must see portal stage")
        OpenSummon.FireWowEvent("CONFIRM_SUMMON")
        assert(OpenSummon.Rider.AcceptPendingSummon() == true)
        -- Rider arrives in Orgrimmar
        MockState.zone = "Orgrimmar"
        OpenSummon.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(OpenSummon.Rider.active.stage == "arrived", "Rider must reach arrived stage")
      `, "Rider accept summon & arrive");
      relayAddon(riderL, "Eager Rider", driverL);

      // 4. Rider trades Crew Helper, completes payment -> Driver marks Done
      runLua(driverL, `assert(OpenSummon.Driver.queue[1].stage == "arrived")`, "Driver sees arrived");
      runLua(riderL, `
        MockState.npcName = "Click Helper"
        OpenSummon.FireWowEvent("TRADE_SHOW")
        MockState.playerTradeMoney = 100000
        OpenSummon.FireWowEvent("TRADE_MONEY_CHANGED")
        OpenSummon.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
        assert(OpenSummon.Rider.active.stage == "paid")
      `, "Rider pays crew");

      runLua(driverL, `
        local id = OpenSummon.Driver.queue[1].id
        assert(OpenSummon.Driver.MarkDone(id) == true)
        assert(#OpenSummon.Driver.queue == 0)
      `, "Driver MarkDone");
      relayAddon(driverL, "Driver Lock", riderL);

      runLua(riderL, `
        assert(OpenSummon.Rider.active ~= nil and OpenSummon.Rider.active.stage == "done", "Rider active must stay at done for rating")
        OpenSummon.Rider.EndRide()
        assert(OpenSummon.Rider.active == nil, "Rider active must clear on EndRide")
      `, "Rider done");
    },
  },
  {
    name: "10. OpenSummons Brand, Rog'mar Hubs, WuberRouteH 10s Echo-Walk & #201 Regressions",
    run() {
      // 10a. WuberBridge prefers already-joined WuberRouteH (slot 6) over empty WuberRideH (slot 1)
      const L1 = createLuaState(`
        MockState.channels["WuberRouteH"] = 11
        MockState.channelById[11] = "WuberRouteH"
      `);
      runLua(
        L1,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        local wuber = OS.AdapterHost.Get("wuber")
        assert(wuber.ActiveChannelName() == "WuberRouteH", "Must prefer joined WuberRouteH over WuberRideH, got " .. wuber.ActiveChannelName())
        assert(wuber.NeedsManualJoin() == false)

        -- Branding & Rog'mar / WoW Forever hubs
        assert(OS.DISPLAY_NAME == "OpenSummons", "Expected OpenSummons DISPLAY_NAME")
        assert(_G.SLASH_OPENSUMMON3 == "/opensummons", "Expected /opensummons slash alias")
        assert(OS.Places.Match("Rog'mar").name == "Rog'mar")
        assert(OS.Places.Match("Powderfuse Port").name == "Powderfuse Port")
        assert(OS.Places.Match("Farholde Keep").name == "Farholde Keep")
        assert(OS.Places.Match("Tidegear Coast").name == "Tidegear Coast")
        assert(OS.Places.Match("Krol'dok Stronghold").name == "Krol'dok Stronghold")
        OS.MainWindow.Create()
        assert(OS.MainWindow.frame._osHeader.title:GetText():find("OpenSummons", 1, true), "Header must show OpenSummons")

        -- #201 Driver ResolveEntry regression: explicit stale reqId must NOT hit Driver.queue[1]
        OS.Driver.Open("Rog'mar", 100000, 3)
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~OtherA~Rog'mar~100000~0~0~0.2.0", "WHISPER", "Other Rider")
        assert(#OS.Driver.queue == 1)
        local okInv, errInv = OS.Driver.OnInviteClicked("GoneId")
        assert(not okInv and errInv == "no_entry", "Stale reqId must return no_entry")
        local okKick, errKick = OS.Driver.KickRider("GoneId")
        assert(not okKick and errKick == "no_entry")
        local okTrd, errTrd = OS.Driver.OpenTradeWith("GoneId")
        assert(not okTrd and errTrd == "no_entry")
        local okSum, errSum = OS.Driver.OnSummonClicked("GoneId")
        assert(not okSum and errSum == "no_entry")

        -- #201 Rider C cancel & S~failed regression
        OS.AdapterHost.ReportDriver("native", { name = "Fair Driver", dest = "Rog'mar", price = 50000, state = "open", faction = "H" })
        local okB, act = OS.Rider.BookDriver({ name = "Fair Driver", dest = "Rog'mar", price = 50000, state = "open", adapterId = "native" })
        assert(okB and act)
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "S~1~" .. act.id .. "~failed", "WHISPER", "Fair Driver")
        assert(OS.Rider.active and OS.Rider.active.stage == "failed", "S~failed must update stage to failed")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "C~1~" .. act.id, "WHISPER", "Fair Driver")
        assert(OS.Rider.active == nil, "Driver C cancel must clear Rider.active")
      `,
        "WuberRouteH preference, Rog'mar & #201 regressions"
      );

      // 10b. 10s silent-slot walk + 4s gap + live-channel lock & persistence in wuberLiveChannel
      const L2 = createLuaState();
      runLua(
        L2,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        local wuber = OS.AdapterHost.Get("wuber")
        assert(wuber.ActiveChannelName() == "WuberRideH", "Starts on WuberRideH")

        -- 10s of silence on WuberRideH leaves WuberRideH and walks after 4s to WuberLiftH
        MockState.time = MockState.time + 11
        OS.RunTickers()
        assert(MockState.channels["WuberRideH"] == nil, "Silent WuberRideH must be left via LeaveChannelByName")
        MockState.time = MockState.time + 5
        OS.RunTickers()
        assert(wuber.ActiveChannelName() == "WuberLiftH", "Must walk to WuberLiftH after 4s, got " .. wuber.ActiveChannelName())

        -- Receiving WUBER Q/D channel traffic locks WuberLiftH and persists wuberLiveChannel
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Peer Lock")
        local saved = OS.db.stats.wuberLiveChannel["EU-PvE|H"]
        assert(type(saved) == "table" and saved.name == "WuberLiftH", "Must persist locked channel in wuberLiveChannel")

        -- Additional 20s does NOT walk off locked live channel
        MockState.time = MockState.time + 20
        OS.RunTickers()
        assert(wuber.ActiveChannelName() == "WuberLiftH", "Locked channel must not walk away")
      `,
        "10s silent-slot walk & wuberLiveChannel persistence"
      );

      // 10c. Async JoinTemporaryChannel + YOU_JOINED fires Q probe once (no double-ping)
      const L3 = createLuaState(`
        MockState.channels["WuberRideH"] = nil
        MockState.channelById[8] = nil
      `);
      runLua(
        L3,
        `
        local OS = OpenSummon
        -- Override JoinTemporaryChannel to behave asynchronously like live WoW 1.60.1
        function JoinTemporaryChannel(name)
          MockState.joinedAttempts[#MockState.joinedAttempts + 1] = name
        end
        function JoinChannelByName(name) JoinTemporaryChannel(name) end

        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        assert(#MockState.sentAddon == 0 or true) -- WuberRideH join returned 0 synchronously
        local qBefore = 0
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 4) == "Q~1~" then qBefore = qBefore + 1 end
        end
        assert(qBefore == 0, "No WUBER Q before async YOU_JOINED")

        -- Server delivers YOU_JOINED 100ms later
        MockState.channels["WuberRideH"] = 8
        MockState.channelById[8] = "WuberRideH"
        OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "8. WuberRideH", "", "", 0, 8, "WuberRideH")
        local qAfter = 0
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 4) == "Q~1~" then qAfter = qAfter + 1 end
        end
        assert(qAfter == 1, "Async YOU_JOINED must send exactly 1 WUBER Q probe, got " .. qAfter)
        OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_CHANGED", "", "", "8. WuberRideH", "", "", 0, 8, "WuberRideH")
        local qAfter2 = 0
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 4) == "Q~1~" then qAfter2 = qAfter2 + 1 end
        end
        assert(qAfter2 == 1, "YOU_CHANGED on same slot must not double-ping Q")
      `,
        "Async YOU_JOINED Q probe"
      );
    },
  },
  {
    name: "11. 1-Button Ride/Drive Flows, Whisper-Back, Mini-HUD, Ratings & Inward Corners",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- Theme geometry: single-piece 512x32/32x512 rails covering 452x512 spans
        local art = OS.UITheme.SKIN_ART
        assert(art.railH[3] * art.railH[4] >= 452, "railH must span 452px unbroken")
        assert(art.railV[3] * art.railV[4] >= 512, "railV must span 512px unbroken")

        -- DemandGaps ignores stale unknown 2-char watch "th"
        OS.db.rider.watched["th"] = true
        local gaps = OS.Rider.DemandGaps()
        for i = 1, #gaps do
          assert(gaps[i].key ~= "th", "DemandGaps must ignore unknown 'th' watch")
        end

        -- Driver 1-button full lifecycle: Available -> whisper keyword -> auto-invite -> join -> summon -> trade -> paid -> thanks
        OS.Driver.Open("Riverglades", 40000, 3)
        local castBtn = MockState.frames["OpenSummonCastButton"]
        local miniHud = MockState.frames["OpenSummonMiniHud"]
        assert(castBtn ~= nil and castBtn:IsShown(), "CastButton must show when Available")
        assert(miniHud ~= nil and miniHud:IsShown(), "MiniHud must show when main window is closed & Available")
        assert(OS.Driver.NextButtonPlan(OS.MainWindow.BuildSummonMacro).title:find("Available", 1, true))

        -- Whisper keyword enqueues and auto-invites
        OS.FireWowEvent("CHAT_MSG_WHISPER", "hey summon please", "Whisper Rider")
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].stage == "invited", "Whisper keyword must enqueue & auto-invite")
        assert(MockState.invited[#MockState.invited] == "Whisper Rider")

        -- Rider joins group -> plan switches straight to Summon
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Whisper Rider", connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        local pJoin = OS.Driver.NextButtonPlan(OS.MainWindow.BuildSummonMacro)
        assert(pJoin.mode == "summon" and pJoin.title == "Summon: Whisper Rider", "Joined rider must switch button to Summon")

        -- Summon cast -> portal -> arrived -> trade -> paid -> thanks
        castBtn._scripts["PostClick"](castBtn, "LeftButton", false)
        OS.FireWowEvent("UNIT_SPELLCAST_START", "player", "Ritual of Summoning", 698)
        OS.FireWowEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Ritual of Summoning", 698)
        OS.Driver.queue[1].stage = "arrived"
        local pArr = OS.Driver.NextButtonPlan(OS.MainWindow.BuildSummonMacro)
        assert(pArr.sub:find("Rider will trade you", 1, true), "Arrived stage must tell driver rider will trade")

        MockState.npcName = "Whisper Rider"
        OS.FireWowEvent("TRADE_SHOW")
        MockState.targetTradeMoney = 40000
        OS.FireWowEvent("TRADE_MONEY_CHANGED")
        local pTrd = OS.Driver.NextButtonPlan(OS.MainWindow.BuildSummonMacro)
        assert(pTrd.title:find("is trading", 1, true) and pTrd.sub:find("4g", 1, true))

        OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
        local pPaid = OS.Driver.NextButtonPlan(OS.MainWindow.BuildSummonMacro)
        assert(pPaid.mode == "thanks" and pPaid.title:find("Thank Whisper Rider", 1, true))
        assert(pPaid.macro:find("/w WhisperRider", 1, true), "Thanks macro must compact slash target for /w")

        local beforeSum = OS.db.history.summons or 0
        castBtn._scripts["PostClick"](castBtn, "LeftButton", false)
        assert(#OS.Driver.queue == 0 and OS.db.history.summons == beforeSum + 1, "Thanks click must finish & count summon")

        -- Whisper-back opt-in + rate limit (1x/player/hr, >=8s gap, never in combat)
        local chat = OS.AdapterHost.Get("chat")
        chat.ResetWhisperBackLimits()
        MockState.sentChat = {}
        OS.db.driver.whisperBack = false
        assert(chat.TryWhisperBack("Ask One", "Riverglades", "riverglades") == false, "Must not whisper back when OFF")
        OS.db.driver.whisperBack = true
        assert(chat.TryWhisperBack("Ask One", "Riverglades", "riverglades") == true, "First whisper back must send")
        assert(#MockState.sentChat == 1 and MockState.sentChat[1].chatType == "WHISPER")
        local okDup, errDup = chat.TryWhisperBack("Ask One", "Riverglades", "riverglades")
        assert(not okDup and errDup == "player_cd", "Must enforce 1hr per-player cooldown")
        local okGap, errGap = chat.TryWhisperBack("Ask Two", "Riverglades", "riverglades")
        assert(not okGap and errGap == "gap", "Must enforce 8s global gap")
        MockState.epoch = MockState.epoch + 10
        MockState.combat = true
        local okCbt, errCbt = chat.TryWhisperBack("Ask Two", "Riverglades", "riverglades")
        assert(not okCbt and errCbt == "combat", "Must refuse whisper back in combat")
        MockState.combat = false

        -- Rider 1-button lifecycle + local 5-star rating + T~ compat packet (Zero-VIP unaffected)
        OS.Driver.Close()
        MockState.inGroup = false
        MockState.groupMembers = {}
        assert(not castBtn:IsShown() and not miniHud:IsShown(), "Closing shift must hide CastButton & MiniHud")
        OS.AdapterHost.ReportDriver("native", {
          name = "Fair Lock", dest = "Riverglades", price = 40000, state = "open", seats = 3, queue = 0, faction = "H"
        })
        local idlePlan = OS.Rider.NextButtonPlan(nil)
        assert(idlePlan.kind == "quickride_menu" and idlePlan.title == "Quick Ride Summons" and idlePlan.sub == "Select bookings with fair drivers")
        local qbOk, qbErr = OS.Rider.QuickBook("Riverglades")
        assert(qbOk == true, "QuickBook failed: " .. tostring(qbErr))
        assert(OS.Rider.NextButtonPlan(nil).kind == "wait")
        MockState.popups["PARTY_INVITE"] = {}
        OS.db.rider.autoAcceptInvite = false
        OS.FireWowEvent("PARTY_INVITE_REQUEST", "Fair Lock")
        assert(OS.Rider.NextButtonPlan(nil).kind == "invite")
        OS.Rider.AcceptPendingInvite()
        OS.db.rider.autoAcceptInvite = true
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Fair Lock", connected = true } }
        OS.FireWowEvent("CONFIRM_SUMMON")
        assert(OS.Rider.NextButtonPlan(nil).kind == "summon")
        OS.Rider.AcceptPendingSummon()
        MockState.zone = "Riverglades"
        OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(OS.Rider.NextButtonPlan(nil).kind == "trade")

        MockState.npcName = "Fair Lock"
        OS.FireWowEvent("TRADE_SHOW")
        MockState.playerTradeMoney = 40000
        OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
        assert(OS.Rider.active.stage == "paid")
        assert(OS.Rider.NextButtonPlan(nil).kind == "thanks")
        assert(OS.db.history.rides == 1, "Paid ride must increment local history.rides")

        MockState.sentAddon = {}
        assert(OS.Rider.RateActive(5) == true)
        assert(OS.db.history.ratings["fair lock"].sum == 5 and OS.db.history.ratings["fair lock"].count == 1)
        local sawT = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].msg:sub(1, 4) == "T~1~" then sawT = true end
        end
        assert(sawT, "RateActive must send T~ compat packet")

        MockState.sentChat = {}
        assert(OS.Rider.ThankAndLeave() == true)
        assert(#MockState.sentChat == 1 and MockState.sentChat[1].chatType == "WHISPER", "ThankAndLeave must whisper thanks")
        assert(OS.Rider.active == nil, "ThankAndLeave must finish active ride")
      `,
        "1-Button Ride/Drive, Whisper-Back, Mini-HUD & Ratings"
      );
    },
  },
  {
    name: "12. Reachability, Whisper-Q, WuberBridge f26/RPPvP/TTL, WorldMapPins & Audit Regressions",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- 1. Core/Init: OS.Num inf, ParseMoney negative, Outbox Open->Close->Open order
        assert(OS.Num(math.huge, 7) == 7, "OS.Num must reject math.huge")
        assert(OS.Num(-math.huge, 9) == 9, "OS.Num must reject -math.huge")
        assert(OS.ParseMoney("-5g") == 0, "ParseMoney must reject negative")
        MockState.combat = true
        OS.ChannelOutbox.Reset()
        OS.ChannelOutbox.Enqueue("OPENSUM", "D", "D~1~Org~open", "CHANNEL", 7)
        OS.ChannelOutbox.Enqueue("OPENSUM", "X", "X~1~Org", "CHANNEL", 7)
        OS.ChannelOutbox.Enqueue("OPENSUM", "D", "D~1~Org~reopen", "CHANNEL", 7)
        MockState.combat = false
        MockState.sentAddon = {}
        OS.ChannelOutbox.Drain()
        assert(#MockState.sentAddon == 1 and MockState.sentAddon[1].msg == "D~1~Org~reopen", "Combat Open->Close->Open must send final D only")

        -- 2. Core/Places: aliased zones, Forever hubs, Stockade, key Match
        assert(OS.Places.InZone("Zul'Farrak", "Tanaris") == true, "ZF must be in Tanaris")
        assert(OS.Places.GoesTo("Zul'Farrak", "Tanaris") == true, "ZF must go to Tanaris")
        assert(OS.Places.InZone("The Drowned City", "Stranglethorn Vale") == true, "Drowned City in STV")
        assert(OS.Places.InZone("The Hall of Thanes", "Ironforge") == true, "Hall of Thanes in Ironforge")
        assert(OS.Places.Match("Stormwind Stockade").key == "stockade", "Stormwind Stockade must match stockade")
        assert(OS.Places.Match("lf summon aq20").key == "aq20", "Match must check p.key aq20")
        assert(OS.Places.Match("lf summon aq40").key == "aq40", "Match must check p.key aq40")
        assert(OS.Places.Match("Iron Forge").key == "ironforge", "Ironforge alias check")

        -- 3. Core/FairSort: TieHash hourly permutation & Merge order-invariance
        local h1 = OS.FairSort.TieHash("alice", "orgrimmar", 100)
        local h2 = OS.FairSort.TieHash("alice", "orgrimmar", 101)
        local b1 = OS.FairSort.TieHash("bobbi", "orgrimmar", 100)
        local b2 = OS.FairSort.TieHash("bobbi", "orgrimmar", 101)
        assert(h1 ~= h2 and (h2 - h1) ~= (b2 - b1), "TieHash must mix hour non-linearly")
        local m1 = OS.FairSort.Merge({
          native = { x = { adapterId = "native", key = "d1", name = "D1", price = nil, ts = 100, readOnly = false } },
          wuber  = { x = { adapterId = "wuber",  key = "d1", name = "D1", price = 50000, ts = 100, readOnly = false } },
        })
        assert(m1[1].price == 50000 and m1[1]._hadPrice == nil, "Merge must inherit price when winner omitted price")
        local m2 = OS.FairSort.Merge({
          native = { x = { adapterId = "native", key = "d2", name = "D2", price = 0, ts = 105, readOnly = false } },
          wuber  = { x = { adapterId = "wuber",  key = "d2", name = "D2", price = 50000, ts = 100, readOnly = false } },
        })
        assert(m2[1].price == 0, "Merge must NOT clobber newer explicit price=0")

        -- 4. Core/Blocklist: cross-role merge & crew protection
        OS.db.driver.crew = { "MyClicker" }
        local okCrew, errCrew = OS.Block.Add("MyClicker", "rider", "", "queue_row")
        assert(not okCrew and errCrew == "crew", "Block must protect active crew")
        assert(OS.Block.Add("Griefer One", "rider", "", "queue_row"))
        assert(OS.Block.Add("Griefer One", "driver", "", "ride_row"))
        assert(OS.Block.IsBlocked("Griefer One", "rider") and OS.Block.IsBlocked("Griefer One", "driver"), "Cross-role block must merge to both")

        -- 5. AdapterHost: no native fallback for whisper/chat, anonTs expiry, 660s Wuber TTL
        assert(OS.AdapterHost.SendStage("whisper", "SomeGuy", "AbCdEf", "invited") == false, "Must not fall back to native for whisper")
        assert(OS.AdapterHost.SendDecline("chat", "SomeGuy", "AbCdEf", "busy") == false, "Must not fall back to native for chat")
        OS.AdapterHost.ClearSightings()
        MockState.time = 1000
        OS.AdapterHost.ReportDemand("Orgrimmar", "anon test", "")
        MockState.time = 1200
        OS.AdapterHost.ReportDemand("Orgrimmar", "named test", "NamedOne")
        MockState.time = 1350
        local dem = OS.AdapterHost.GetDemand()
        assert(#dem == 1 and dem[1].count == 1, "Expired anon demand must prune leaving count=1")
        OS.AdapterHost.ReportDriver("wuber", { name = "Wub Keep", dest = "Orgrimmar", price = 50000, state = "open", faction = "H", ts = MockState.time })
        MockState.time = MockState.time + 500
        local keptWub = OS.AdapterHost.GetDrivers("Orgrimmar", true, 0)
        assert(#keptWub == 1, "Wuber driver must survive 500s (< 660s TTL)")

        -- 6. PublicChat: non-Services channel no whisper-back; Trade (Services) allowed; Buying+inv = demand
        local chat = OS.AdapterHost.Get("chat")
        chat.ResetWhisperBackLimits()
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        OS.db.driver.whisperBack = true
        MockState.sentChat = {}
        chat.HandleChatEvent("CHAT_MSG_CHANNEL", "WTB summon to Orgrimmar", "TradeAsker", "", "2. Trade - Durotar", "", "", "", "", "Trade")
        assert(#MockState.sentChat == 0, "Trade channel must NEVER trigger whisper-back")
        chat.HandleChatEvent("CHAT_MSG_CHANNEL", "WTB summon to Orgrimmar", "SvcAsker", "", "5. Trade (Services) - Durotar", "", "", "", "", "Trade (Services)")
        assert(#MockState.sentChat == 1, "Trade (Services) must trigger whisper-back")
        local pBuy = chat.ParseLine("Buying summon to Org, inv", "BuyerX")
        assert(pBuy and pBuy.kind == "demand", "Buying+inv must classify as demand")

        -- 7. WuberBridge: EU-RPPvP code, epoch-seeded f[26], WuberNet non-lock, whisper-Q reply & ReachFacts
        local wb = OS.AdapterHost.Get("wuber")
        assert(wb.RulesetCode("EU-RPPvP") == "D" and wb.RulesetCode("US-RPPvP") == "I", "RP-PvP ruleset codes must map to D/I")
        OS.db.stats.wuberOrderLast = 0
        MockState.epoch = 1798580000
        local bf1 = wb.BuildBeaconFields({ dest = "Orgrimmar", price = 50000, state = "open", ruleset = "EU-PvE", faction = "H" })
        local bf2 = wb.BuildBeaconFields({ dest = "Orgrimmar", price = 50000, state = "open", ruleset = "EU-PvE", faction = "H" })
        assert(tonumber(bf1[26]) > 100 and tonumber(bf2[26]) == tonumber(bf1[26]) + 1, "f[26] must be epoch-seeded and monotonic")
        assert(bf1[17] == "", "f[17] summoner must stay blank by default")
        MockState.sentAddon = {}
        wb.HandleMessage("Q~1~", "WHISPER", "WubRider")
        local gotWhisD = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].chatType == "WHISPER" and MockState.sentAddon[i].msg:sub(1, 4) == "D~1~" then gotWhisD = true end
        end
        assert(gotWhisD, "WuberBridge must reply with whispered D on incoming whispered Q")
        wb.HandleMessage("Q~1~", "CHANNEL", "SomePeer", "WuberNet")
        assert(wb.ReachFacts().locked == false, "WuberNet peer Q must NOT lock live channel")

        -- 8. ReachabilityStatus & cross-shift reset
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        assert(OS.Driver.lastRiderAskAt == 0, "Open must reset lastRiderAskAt")
        OS.Driver.Open("Orgrimmar", 1000, 3, "")
        local rsLow = OS.Driver.ReachabilityStatus()
        assert(rsLow.level == "bad" and rsLow.summary == "Price < 50s", "Price < 50s must flag bad")
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        wb.HandleMessage("D~1~Orgrimmar~1454~452~638~50000~summon~open~1~3~H~0.2.0~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Test Warlock", "WuberRideH")
        wb.HandleMessage("D~1~Everlook~1452~610~380~50000~summon~open~1~3~H~0.2.0~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Peer Warlock", "WuberRideH")
        assert(OS.Driver.ReachabilityStatus().level == "ok", "Own echo + peer proof on active Wuber channel must turn Visible")

        -- 9. Driver: thanks macro 255B /uninvite preserved, underpay guard, recentCompleted T~ rating, EvaluateAutoPause resume
        OS.db.driver.thanksText = string.rep("A", 200)
        MockState.inGroup = true
        MockState.isLeader = true
        MockState.groupMembers = { { unit = "party1", name = "VeryLongName-Twisting Nether", connected = true } }
        OS.Driver.ScanRoster()
        OS.Driver.queue = { { id = "AbCdEf", rider = "VeryLongName", rawRider = "VeryLongName-Twisting Nether", key = "verylongname-twisting nether", adapterId = "native", price = 50000, stage = "paid", status = "accepted" } }
        local tPlan = OS.Driver.NextButtonPlan(nil)
        assert(#tPlan.macro <= 255 and tPlan.macro:find("/uninvite VeryLongName%-TwistingNether"), "Thanks macro must keep intact /uninvite <= 255B")
        OS.Driver.MarkDone("AbCdEf")
        OS.Emit("RIDE_EVENT", { kind = "T", id = "AbCdEf", from = "VeryLongName-Twisting Nether", stars = 5 })
        assert(OS.db.history.ratings["rx:verylongname-twisting nether"].count == 1, "Late T~ rating after MarkDone must record")
        OS.Driver.queue = { { id = "ShRtTr", rider = "Cheap Rider", rawRider = "Cheap Rider", key = "cheap rider", adapterId = "native", price = 50000, stage = "arrived", status = "accepted" } }
        MockState.npcName = "Cheap Rider"
        OS.FireWowEvent("TRADE_SHOW")
        MockState.targetTradeMoney = 100
        OS.FireWowEvent("TRADE_MONEY_CHANGED")
        OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
        assert(OS.Driver.queue[1].stage == "arrived", "Underpayment must NOT auto-mark paid")
        assert(OS.Driver.MarkPaid("ShRtTr") and OS.Driver.queue[1].stage == "paid", "Manual MarkPaid must advance crew/short trade")
        OS.db.driver.autoPause = true
        MockState.shards = 0
        OS.Driver.EvaluateAutoPause()
        assert(OS.Driver.state == "paused", "0 shards must auto-pause")
        OS.db.driver.autoPause = false
        OS.Driver.EvaluateAutoPause()
        assert(OS.Driver.state == "open", "Turning autoPause OFF while auto-paused must resume")
        MockState.shards = 10

        -- 10. Rider: pay-before-arrive non-regression, S~done retention, single-rate + trip stars backfill, combat ThankAndLeave
        OS.Driver.Close()
        MockState.inGroup = false
        MockState.groupMembers = {}
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Safe Driver", dest = "Orgrimmar", price = 50000, state = "open", seats = 3, faction = "H" })
        OS.Rider.BookDriver(OS.AdapterHost.GetDrivers("Orgrimmar")[1])
        local rid = OS.Rider.active.id
        OS.Emit("RIDE_EVENT", { kind = "S", id = rid, from = "Safe Driver", stage = "summon_accepted" })
        MockState.npcName = "Safe Driver"
        OS.FireWowEvent("TRADE_SHOW")
        OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
        assert(OS.Rider.active.stage == "paid")
        MockState.zone = "Orgrimmar"
        OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(OS.Rider.active.stage == "paid", "CheckArrival must never regress paid->arrived")
        OS.Emit("RIDE_EVENT", { kind = "S", id = rid, from = "Safe Driver", stage = "done" })
        assert(OS.Rider.active ~= nil and OS.Rider.active.stage == "done", "S~done must keep active ride for rating")
        assert(OS.Rider.RateActive(4) == true and OS.Rider.RateActive(5) == false, "RateActive must allow rating once only")
        local foundTrip = nil
        for i = 1, #OS.db.history.trips do if OS.db.history.trips[i].id == rid then foundTrip = OS.db.history.trips[i] end end
        assert(foundTrip and foundTrip.stars == 4, "RateActive must backfill history.trips.stars")
        MockState.combat = true
        MockState.inGroup = true
        local okTL, errTL = OS.Rider.ThankAndLeave()
        assert(not okTL and errTL == "restricted" and OS.Rider.active ~= nil, "ThankAndLeave must preserve active ride in combat")
        MockState.combat = false
        MockState.inGroup = false
        assert(OS.Rider.ThankAndLeave() == true and OS.Rider.active == nil)

        -- 11. WorldMapPins: bounds/NaN/secret safety & open-driver cluster minPrice
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Bad Coord", dest = "Orgrimmar", mapID = 1454, x = -0.2, y = 0.5, price = 10000, state = "open", faction = "H" })
        OS.AdapterHost.ReportDriver("native", { name = "Paused Cheap", dest = "Orgrimmar", mapID = 1454, x = 0.45, y = 0.64, price = 5000, state = "paused", faction = "H" })
        OS.AdapterHost.ReportDriver("native", { name = "Open Real", dest = "Orgrimmar", mapID = 1454, x = 0.452, y = 0.642, price = 20000, state = "open", seats = 3, faction = "H" })
        local pins = OS.WorldMapPins.ComputePins(1454)
        assert(#pins == 1 and pins[1].minPrice == 20000 and pins[1].count == 2, "WorldMapPins must drop negative coords and compute minPrice from open drivers")
        OS.WorldMapPins.HideAll()
      `,
        "Suite 12 Reachability, WuberBridge, WorldMapPins & Audit Regressions"
      );
    },
  },
  {
    name: "13. 4-Tier Golden Quick Ride Pool, Quick Book Locations & Mini-Azeroth Clustering",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- 1. 4-tier pricing helper (2g -> 1.5g -> 1g -> 50s)
        local FS = OS.FairSort
        assert(FS.QuickRidePrice(0) == nil, "0 drivers -> nil")
        assert(FS.QuickRidePrice(1) == 20000 and FS.QuickRidePrice(2) == 20000, "1-2 -> 2g")
        assert(FS.QuickRidePrice(3) == 15000 and FS.QuickRidePrice(5) == 15000, "3-5 -> 1g 50s")
        assert(FS.QuickRidePrice(6) == 10000 and FS.QuickRidePrice(9) == 10000, "6-9 -> 1g")
        assert(FS.QuickRidePrice(10) == 5000 and FS.QuickRidePrice(25) == 5000, "10+ -> 50s")

        -- 2. Level 20+ Warlock opt-in gate
        MockState.playerClass = "MAGE"; MockState.playerLevel = 60
        assert(OS.IsQuickRideEligible() == false, "Mage must not be QR eligible")
        local okM, errM = OS.Driver.SetAcceptQuickRides(true)
        assert(not okM and errM == "not_eligible", "Mage cannot opt into Quick Rides")
        MockState.playerClass = "WARLOCK"; MockState.playerLevel = 19
        assert(OS.IsQuickRideEligible() == false, "Lvl 19 Warlock must not be QR eligible")
        MockState.playerLevel = 60
        assert(OS.IsQuickRideEligible() == true and OS.Driver.SetAcceptQuickRides(true) == true)

        -- 3. Native wire rejects lvl 1/19 alt Quick Ride flags and accepts lvl 20+
        OS.AdapterHost.ClearSightings()
        local na = OS.AdapterHost.Get("native")
        na.HandleMessage("D~1~Orgrimmar~1454~452~638~40000~open~3~0~H~0.2.0~hi~~EU-PvE~1~WL:19", "CHANNEL", "Fake Alt")
        na.HandleMessage("D~1~Orgrimmar~1454~452~638~40000~open~3~0~H~0.2.0~hi~~EU-PvE~1~WL:20", "CHANNEL", "Legit Lock")
        local listOrg = OS.AdapterHost.GetDrivers("Orgrimmar", true, 0)
        assert(#listOrg == 2)
        for i = 1, #listOrg do
          if listOrg[i].key == "fake alt" then assert(listOrg[i].quickRide == false, "WL:19 must NOT count in QR pool") end
          if listOrg[i].key == "legit lock" then assert(listOrg[i].quickRide == true, "WL:20 MUST count in QR pool") end
        end

        -- 4. Driver rejects Quick Ride when opted out or bogus price, and 5s Accept -> Auto-Invite flow
        OS.MainWindow.Create()
        OS.Driver.Open("Orgrimmar", 40000, 3, "")
        OS.Driver.SetAcceptQuickRides(false)
        MockState.sentAddon = {}
        OS.Emit("RIDE_REQUEST", { id = "QrOffA", rider = "Buy A", rawRider = "Buy A", adapterId = "native", dest = "Orgrimmar", price = 20000, isQuickRide = true })
        assert(#OS.Driver.queue == 0, "Opted-out driver must decline Quick Ride")
        OS.Driver.SetAcceptQuickRides(true)
        OS.Emit("RIDE_REQUEST", { id = "QrBadP", rider = "Buy B", rawRider = "Buy B", adapterId = "native", dest = "Orgrimmar", price = 1234, isQuickRide = true })
        assert(#OS.Driver.queue == 0, "Driver must reject non-tier Quick Ride price")

        -- 4a. Quick Ride Auto-Invite gate & disabled hover tooltip
        assert(OS.Driver.SetAutoInvite(false) == true)
        assert(OS.db.driver.acceptQuickRides == false, "SetAutoInvite(false) must turn Quick Ride OFF")
        local okAiOff, errAiOff = OS.Driver.SetAcceptQuickRides(true)
        assert(not okAiOff and errAiOff == "auto_invite_off", "SetAcceptQuickRides(true) while autoInvite==false must return false, auto_invite_off")
        OS.MainWindow.RefreshDrive()
        OS.MainWindow.SyncCastButton()
        local dp13 = OS.MainWindow.panels.drive
        local mh13 = OS.MainWindow.miniHud
        assert(dp13.qrOptInBtn:IsEnabled() == false and dp13.qrOptInBtn._motionWhileDisabled == true, "Drive QR button must be disabled with SetMotionScriptsWhileDisabled(true)")
        assert(mh13.qrBtn:IsEnabled() == false and mh13.qrBtn._motionWhileDisabled == true, "MiniHUD QR button must be disabled with SetMotionScriptsWhileDisabled(true)")
        dp13.qrOptInBtn._scripts["OnEnter"](dp13.qrOptInBtn)
        assert(GameTooltip._lines[2] == "Auto-invite must be enabled", "Drive QR disabled hover tooltip mismatch: " .. tostring(GameTooltip._lines[2]))
        mh13.qrBtn._scripts["OnEnter"](mh13.qrBtn)
        assert(GameTooltip._lines[2] == "Auto-invite must be enabled", "MiniHUD QR disabled hover tooltip mismatch: " .. tostring(GameTooltip._lines[2]))
        assert(OS.Driver.SetAutoInvite(true) == true and OS.Driver.SetAcceptQuickRides(true) == true)

        -- 4b. Live GetShift().quickRide drops (combat + holdInCombat, AFK, seats==0, non-leader, queue>0, autoInvite==false) & deduplicated broadcast
        assert(OS.Driver.GetShift().quickRide == true, "Open eligible QR driver with empty queue must advertise quickRide=true")
        local bcastCalls, lastBcastQr = 0, nil
        local origBcast = OS.AdapterHost.BroadcastShift
        OS.AdapterHost.BroadcastShift = function(sh)
          bcastCalls = bcastCalls + 1
          lastBcastQr = sh and sh.quickRide
          return origBcast(sh)
        end
        OS.db.driver.holdInCombat = true
        MockState.combat = true
        OS.FireWowEvent("PLAYER_REGEN_DISABLED")
        assert(OS.Driver.state == "open" and OS.Driver.GetShift().quickRide == false, "holdInCombat combat must keep shift open but drop quickRide=false")
        assert(bcastCalls == 1 and lastBcastQr == false, "Combat availability drop must trigger BroadcastShift once with quickRide=false, got " .. bcastCalls)
        OS.FireWowEvent("PLAYER_REGEN_DISABLED")
        assert(bcastCalls == 1, "Repeated PLAYER_REGEN_DISABLED with unchanged availability must NOT re-broadcast")
        MockState.combat = false
        bcastCalls = 0
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        assert(OS.Driver.GetShift().quickRide == true and bcastCalls >= 1 and lastBcastQr == true, "Leaving combat must restore quickRide=true and broadcast")
        local postCombatCalls = bcastCalls
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        assert(bcastCalls == postCombatCalls, "Repeated PLAYER_REGEN_ENABLED must NOT spam broadcast")
        OS.db.driver.holdInCombat = false

        local prevAutoPause = OS.db.driver.autoPause
        OS.db.driver.autoPause = false
        MockState.time = MockState.time + 5
        MockState.sentAddon = {}
        bcastCalls = 0
        MockState.afk = true
        OS.FireWowEvent("PLAYER_FLAGS_CHANGED", "player")
        assert(OS.Driver.GetShift().quickRide == false and bcastCalls == 1 and lastBcastQr == false and #MockState.sentAddon > 0, "AFK must drop quickRide=false and broadcast immediately")
        OS.FireWowEvent("PLAYER_FLAGS_CHANGED", "player")
        assert(bcastCalls == 1, "Repeated AFK event must NOT spam broadcast")
        MockState.afk = false
        OS.FireWowEvent("PLAYER_FLAGS_CHANGED", "player")
        assert(OS.Driver.GetShift().quickRide == true and bcastCalls == 2 and lastBcastQr == true, "Clearing AFK must restore quickRide=true")
        OS.db.driver.autoPause = prevAutoPause
        OS.AdapterHost.BroadcastShift = origBcast

        OS.Driver.SetSeatsMode("manual")
        OS.Driver.SetSeats(0)
        assert(OS.Driver.GetShift().quickRide == false, "seats==0 must drop quickRide=false")
        OS.Driver.SetSeatsMode("auto")
        assert(OS.Driver.GetShift().quickRide == true, "Restoring seats>0 must restore quickRide=true")

        MockState.inGroup = true; MockState.isLeader = false; MockState.isAssist = false
        assert(OS.Driver.GetShift().quickRide == false, "Non-leader/non-assist must drop quickRide=false")
        MockState.inGroup = false; MockState.isLeader = true
        assert(OS.Driver.GetShift().quickRide == true)

        -- 4c. 5s Quick Ride Accept -> Auto-Invite (NO auto-invite before click; live countdown; golden CastButton only on Accept; busy safety net; 5s timeout)
        MockState.invited = {}
        MockState.sentAddon = {}
        OS.Emit("RIDE_REQUEST", { id = "QrGood", rider = "Buy C", rawRider = "Buy C", adapterId = "native", dest = "Orgrimmar", price = 15000, isQuickRide = true })
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].isQuickRide == true and OS.Driver.queue[1].price == 15000, "Opted-in driver must enqueue valid QR tier locked at 1g50s")
        assert(OS.Driver.queue[1].stage == "queued" and #MockState.invited == 0, "Quick Ride MUST NOT auto-invite before Driver clicks Accept")
        assert(OS.Driver.GetShift().quickRide == false and OS.Driver.HasPendingQuickRide() == true, "Active QR queue must drop quickRide=false and flag HasPendingQuickRide")
        local castBtn13 = MockState.frames["OpenSummonCastButton"]
        assert(castBtn13._osAccent == "gold" and castBtn13.text:GetText():find("Accept Quick Ride: Buy C %(5s%)", 1), "Golden CastButton must show 5s countdown: " .. tostring(castBtn13.text:GetText()))
        assert(mh13.stepBar.accent == "purple", "Driver MiniHUD StepBar must remain purple (not gold) during Quick Ride")
        MockState.time = MockState.time + 2
        OS.RunTickers()
        assert(castBtn13.text:GetText():find("%(3s%)", 1), "1s ticker must update countdown to 3s: " .. tostring(castBtn13.text:GetText()))

        -- Simultaneous/busy Quick Ride safety net sends N~busy without disabling QR
        MockState.sentAddon = {}
        OS.Emit("RIDE_REQUEST", { id = "QrBusy", rider = "Buy D", rawRider = "Buy D", adapterId = "native", dest = "Orgrimmar", price = 15000, isQuickRide = true })
        assert(#OS.Driver.queue == 1, "Second QR while queue>0 must not enqueue")
        local sawBusyDecline = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].msg == "N~1~QrBusy~busy" then sawBusyDecline = true end
        end
        assert(sawBusyDecline and OS.db.driver.acceptQuickRides == true, "Busy QR safety net must send N~busy without turning QR off")

        -- Clicking golden CastButton accepts & auto-invites, and flips CastButton back to purple
        castBtn13._scripts["PostClick"](castBtn13, "LeftButton", false)
        assert(OS.Driver.queue[1].stage == "invited" and MockState.invited[#MockState.invited] == "Buy C", "Clicking Accept must invite rider")
        assert(castBtn13._osAccent == "purple" and castBtn13._osSummonAsset == OS.UITheme.ASSETS.summon_btn, "CastButton must flip back to purple immediately after Accept")
        OS.Driver.MarkDone("QrGood")

        -- 5s unaccepted timeout declines "timeout", turns QR OFF, and keeps normal shift OPEN
        MockState.sentAddon = {}
        OS.Emit("RIDE_REQUEST", { id = "QrDrop", rider = "Buy E", rawRider = "Buy E", adapterId = "native", dest = "Orgrimmar", price = 15000, isQuickRide = true })
        assert(#OS.Driver.queue == 1 and OS.Driver.HasPendingQuickRide() == true)
        MockState.time = MockState.time + 5.2
        OS.RunTickers()
        local sawTimeoutDecline = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].msg == "N~1~QrDrop~timeout" then sawTimeoutDecline = true end
        end
        assert(#OS.Driver.queue == 0 and sawTimeoutDecline, "5s unaccepted QR must remove entry and send N~timeout")
        assert(OS.db.driver.acceptQuickRides == false and OS.Driver.state == "open", "5s timeout must turn QR OFF while keeping normal shift OPEN")
        OS.Driver.Close()

        -- 5. GetQuickBookLocations: Golden QR tier on top, Blue Normal fallback ("No QR"), Wuber excluded from QR pool
        OS.AdapterHost.ClearSightings()
        for i = 1, 3 do
          na.HandleMessage("D~1~Orgrimmar~1454~452~638~30000~open~3~0~H~0.2.0~~~EU-PvE~1~WL:60", "CHANNEL", "OrgLock" .. i)
        end
        OS.AdapterHost.ReportDriver("wuber", { name = "WubOnly", dest = "Everlook", price = 15000, state = "open", seats = 3, faction = "H", quickRide = true, driverClass = "WARLOCK", driverLevel = 60 })
        local locs, meta = OS.Rider.GetQuickBookLocations({})
        assert(#locs == 2 and meta.qrLocations == 1, "Expected 1 QR hub (Org) + 1 normal hub (Everlook)")
        assert(locs[1].key == "orgrimmar" and locs[1].qrAvailable == true and locs[1].qrPrice == 15000, "3 lvl 60 WL -> 1g 50s Golden QR")
        assert(locs[2].key == "everlook" and locs[2].qrAvailable == false and locs[2].canBookNormal == true, "Wuber-only hub must show No QR / Blue Normal")

        -- 6. QuickRideLocation TOCTOU abort, Fisher-Yates shuffle (max 5 tries), 6s backup timeout (no 8s resend, zero letDown), & timer disarm
        local okStale, errStale, newP = OS.Rider.QuickRideLocation("orgrimmar", 10000)
        assert(not okStale and errStale == "price_changed" and newP == 15000, "Must abort if QR price rose above clicked")
        local okQr = OS.Rider.QuickRideLocation("orgrimmar", 15000)
        assert(okQr == true and OS.Rider.active.isQuickRide == true and OS.Rider.active.price == 15000, "QR must lock 1g 50s")
        OS.Rider.Cancel()
        local okNoQr, errNoQr = OS.Rider.QuickRideLocation("everlook", 20000)
        assert(not okNoQr and errNoQr == "no_quickride", "Must return no_quickride for normal-only hub")

        -- Seed 6 QR drivers at Orgrimmar (tier 6-9 = 1g = 10000c), verify <=5 tries, 6s timeout, no resend, zero letDown writes, cache not mutated
        OS.AdapterHost.ClearSightings()
        OS.db.rider.letDown = {}
        for i = 1, 6 do
          na.HandleMessage("D~1~Orgrimmar~1454~452~638~30000~open~3~0~H~0.2.0~~~EU-PvE~1~WL:60", "CHANNEL", "PoolLock" .. i)
        end
        local locsBefore = OS.Rider.GetQuickBookLocations({})
        local snapBefore = {}
        for i = 1, #locsBefore[1].qrDrivers do snapBefore[i] = locsBefore[1].qrDrivers[i].key end

        MockState.sentAddon = {}
        assert(OS.Rider.QuickRideLocation("orgrimmar", 10000) == true)
        -- Verify cached qrDrivers order was NOT mutated in place by Fisher-Yates shuffle
        for i = 1, #snapBefore do
          assert(locsBefore[1].qrDrivers[i].key == snapBefore[i], "QuickRideLocation must copy pool before Fisher-Yates shuffle")
        end
        -- Walk through all 5 sequential tries via 6s timeouts (no resend at 5s, stops after 5th try)
        local triedDrivers = { [OS.Rider.active.driverKey] = true }
        local tryCount = 1
        local prevId = OS.Rider.active.id
        MockState.time = MockState.time + 5.0
        OS.RunTickers()
        assert(OS.Rider.active and OS.Rider.active.id == prevId and OS.Rider.active.resent ~= true, "QR must NOT resend or timeout before 6s")
        for step = 2, 5 do
          MockState.time = MockState.time + (step == 2 and 1.2 or 6.2)
          OS.RunTickers()
          assert(OS.Rider.active ~= nil, "Expected QR fallback try #" .. step)
          assert(not triedDrivers[OS.Rider.active.driverKey], "Fallback must try a distinct driver on try #" .. step)
          triedDrivers[OS.Rider.active.driverKey] = true
          tryCount = tryCount + 1
        end
        assert(tryCount == 5, "QR must try up to 5 drivers")
        MockState.time = MockState.time + 6.2
        OS.RunTickers()
        assert(OS.Rider.active == nil, "QR must stop after 5 tries (never 6th)")
        assert(next(OS.db.rider.letDown) == nil, "QR timeouts must write ZERO letDown penalties")

        -- ENG-01: P cancels resendTimer ONLY, keeping 6s Quick Ride timeout armed (falls over to next candidate); S and PARTY_INVITE_REQUEST disarm timeout
        assert(OS.Rider.QuickRideLocation("orgrimmar", 10000) == true)
        local actP = OS.Rider.active
        OS.Emit("RIDE_EVENT", { kind = "P", id = actP.id, from = actP.driver, pos = 1, eta = 15 })
        MockState.time = MockState.time + 8.0
        OS.RunTickers()
        assert(OS.Rider.active ~= nil and OS.Rider.active.id ~= actP.id and OS.Rider.active.driverKey ~= actP.driverKey,
          "ENG-01: P event must keep 6s QR timeout armed and fail over to next candidate")
        OS.Rider.Cancel()

        -- ENG-01 normal ride: P cancels 5s resendTimer while keeping 40s timeout armed
        assert(OS.Rider.BookDriver({ name = "NormP Lock", dest = "Orgrimmar", price = 10000, state = "open", adapterId = "native" }) == true)
        local normP = OS.Rider.active
        OS.Emit("RIDE_EVENT", { kind = "P", id = normP.id, from = normP.driver, pos = 1, eta = 20 })
        MockState.time = MockState.time + 6.0
        OS.RunTickers()
        assert(OS.Rider.active and OS.Rider.active.id == normP.id and OS.Rider.active.resent ~= true,
          "ENG-01: P event on normal ride must cancel 5s resendTimer")
        MockState.time = MockState.time + 36.0
        OS.RunTickers()
        assert(OS.Rider.active == nil, "ENG-01: P event on normal ride must keep 40s timeout armed")

        assert(OS.Rider.QuickRideLocation("orgrimmar", 10000) == true)
        local actS = OS.Rider.active
        OS.Emit("RIDE_EVENT", { kind = "S", id = actS.id, from = actS.driver, stage = "invited" })
        MockState.time = MockState.time + 8.0
        OS.RunTickers()
        assert(OS.Rider.active and OS.Rider.active.id == actS.id, "S event must disarm 6s QR timeout")
        OS.Rider.Cancel()

        assert(OS.Rider.QuickRideLocation("orgrimmar", 10000) == true)
        local actInv = OS.Rider.active
        MockState.popups["PARTY_INVITE"] = {}
        OS.FireWowEvent("PARTY_INVITE_REQUEST", actInv.driver)
        assert(OS.Rider.active.status == "accepted", "PARTY_INVITE_REQUEST must promote status to accepted")
        MockState.time = MockState.time + 8.0
        OS.RunTickers()
        assert(OS.Rider.active and OS.Rider.active.id == actInv.id, "PARTY_INVITE_REQUEST must disarm 6s QR timeout")
        OS.Rider.Cancel()

        -- ENG-20: Dungeon/raid CheckArrival (Burning Steppes <-> Molten Core)
        local prevZone, prevSub = MockState.zone, MockState.subZone
        MockState.zone, MockState.subZone = "Mulgore", ""
        OS.AdapterHost.ReportDriver("native", { name = "MC RaidLock", dest = "Molten Core", price = 20000, state = "open", seats = 3, faction = "H" })
        assert(OS.Rider.BookDriver({ name = "MC RaidLock", dest = "Molten Core", price = 20000, state = "open", adapterId = "native" }) == true)
        local mcId = OS.Rider.active.id
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "A~1~" .. mcId .. "~20000~10", "WHISPER", "MC RaidLock")
        OS.FireWowEvent("CONFIRM_SUMMON")
        OS.Rider.AcceptPendingSummon()
        assert(OS.Rider.active.stage == "summon_accepted")
        MockState.sentAddon = {}
        MockState.zone, MockState.subZone = "Burning Steppes", ""
        OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(OS.Rider.active.stage == "arrived" and OS.Rider.active.arrivalSent == true,
          "ENG-20: Landing in Burning Steppes must trigger Molten Core arrival")
        local landedSent = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "OPENSUM" and MockState.sentAddon[i].msg == ("L~1~" .. mcId) then landedSent = true; break end
        end
        assert(landedSent, "ENG-20: Molten Core arrival in Burning Steppes must send L~1~<id>")
        OS.Rider.Cancel()
        MockState.zone, MockState.subZone = prevZone, prevSub

        -- ENG-21: Quick Ride shuffle puts letDown-penalized drivers strictly AFTER clean drivers
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Clean QR", dest = "Orgrimmar", price = 10000, state = "open", seats = 2, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        OS.AdapterHost.ReportDriver("native", { name = "Flaky QR", dest = "Orgrimmar", price = 10000, state = "open", seats = 2, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        OS.db.rider.letDown[OS.Key("Flaky QR")] = OS.Epoch()
        for trial = 1, 8 do
          assert(OS.Rider.QuickRideLocation("orgrimmar", 20000) == true)
          assert(OS.Rider.active.driver == "Clean QR", "ENG-21: Clean QR driver must always precede letDown driver (trial " .. trial .. ")")
          if trial == 8 then
            local cleanId = OS.Rider.active.id
            OS.Emit("RIDE_EVENT", { kind = "N", id = cleanId, from = "Clean QR", reason = "busy" })
            assert(OS.Rider.active ~= nil and OS.Rider.active.driver == "Flaky QR", "ENG-21: Penalized QR driver must still serve as fallback")
          end
          OS.Rider.Cancel()
        end
        OS.db.rider.letDown = {}

        -- 7. Places.MiniMapPos covers all 106 catalog entries (0 missing!)
        local allP = OS.Places.All()
        assert(#allP >= 100)
        for i = 1, #allP do
          local ax, ay, ct = OS.Places.MiniMapPos(allP[i])
          assert(ax and ax >= 0 and ax <= 1 and ay and ay >= 0 and ay <= 1 and ct, "Missing MiniMapPos for " .. allP[i].key)
        end
        assert(OS.Places.MiniMapPos("completely unknown zzz") == nil, "Unknown string must return nil coords")

        -- 8. QuickBookMenu.ComputeClusters: BRM merges into 1 cluster, Org & Ratchet stay separate
        local function MockLoc(k, n)
          local ax, ay, ct = OS.Places.MiniMapPos(k)
          return { key = k, name = n, ax = ax, ay = ay, continent = ct, displayPrice = 15000, freeCount = 1 }
        end
        local cl, unm = OS.QuickBookMenu.ComputeClusters({
          MockLoc("blackrock spire", "Blackrock Spire"),
          MockLoc("blackrock depths", "Blackrock Depths"),
          MockLoc("molten core", "Molten Core"),
          MockLoc("thorium point", "Thorium Point"),
          MockLoc("flame crest", "Flame Crest"),
          MockLoc("orgrimmar", "Orgrimmar"),
          MockLoc("ratchet", "Ratchet"),
          { key = "customx", name = "CustomX", ax = nil, ay = nil, displayPrice = 0, freeCount = 0 },
        }, 462, 231)
        assert(#unm == 1 and unm[1].key == "customx", "Unmapped must route to unmapped list")
        assert(#cl == 3, "Expected 3 clusters (BRM + Org + Ratchet), got " .. #cl)

        -- 9. Ride tab 3-mode UI & WorldMapPins reset
        OS.MainWindow.Create()
        OS.MainWindow.SetRideMode("qb_list")
        assert(OS.MainWindow.rideMode == "qb_list" and OS.QuickBookMenu.listWrap:IsShown())
        OS.MainWindow.SetRideMode("qb_map")
        assert(OS.MainWindow.rideMode == "qb_map" and OS.QuickBookMenu.mapWrap:IsShown())
        OS.MainWindow.OpenDriversFiltered("Orgrimmar")
        assert(OS.MainWindow.rideMode == "drivers" and not OS.QuickBookMenu.listWrap:IsShown() and not OS.QuickBookMenu.mapWrap:IsShown())
      `,
        "Suite 13 4-Tier Golden Quick Ride Pool, Quick Book & Mini-Azeroth"
      );
    },
  },
  {
    name: "14. Drive Setup Redesign, Sole Mini HUD, Queue Drawer, Combat Lock & Auto Crew Sync",
    run() {
      const L = createLuaState();
      runLua(
        L,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        OS.MainWindow.Create()

        local dp = OS.MainWindow.panels.drive
        local sp = OS.MainWindow.panels.settings
        local mh = OS.MainWindow.miniHud
        local dr = mh.queueDrawer
        local castBtn = MockState.frames["OpenSummonCastButton"]

        -- 1. Pure Drive setup form: zero duplicate live/bloat controls, Seats moved to Settings
        assert(dp.startServiceBtn ~= nil and dp.currentLocBtn ~= nil and dp.wbSetupBtn ~= nil and dp.qrOptInBtn ~= nil)
        assert(dp.openBtn == nil and dp.pauseBtn == nil and dp.closeBtn == nil, "Drive must NOT have Available/Pause/Unavailable")
        assert(dp.seatsBox == nil and dp.seatsModeBtn == nil and dp.postAdBtn == nil and dp.queueRows == nil and dp.summonBayHint == nil)
        assert(dp.crewRows[1].togBtn == nil, "Crew rows must NOT have manual Tog button")
        assert(sp.seatsModeBtn ~= nil and sp.seatsBox ~= nil, "Seats Mode + Manual box must live in Settings")
        assert(OS.Driver.ToggleMyWindow == nil, "Dead ToggleMyWindow must be removed")

        -- 2. Current Location fills destination from WoW zone/subzone (and ignores empty zone)
        MockState.zone = "Riverglades"
        MockState.subZone = ""
        dp.currentLocBtn._scripts["OnClick"](dp.currentLocBtn)
        assert(dp.destBox:GetText() == "Riverglades" and OS.db.driver.dest == "Riverglades", "Current Location must set Riverglades")
        MockState.zone = ""
        dp.currentLocBtn._scripts["OnClick"](dp.currentLocBtn)
        assert(dp.destBox:GetText() == "Riverglades", "Empty zone must NOT overwrite existing Destination")

        -- 3. Invalid non-numeric price refused without opening free shift
        dp.priceBox:SetText("abc")
        dp.startServiceBtn._scripts["OnClick"](dp.startServiceBtn)
        assert(OS.Driver.state == "closed", "Invalid price must block Start Summon Service")

        -- 4. Start Summon Service hides Main Window & opens ONLY Mini HUD + CastButton (queue drawer hidden at 0)
        OS.MainWindow.ShowTab("drive")
        assert(OS.MainWindow.frame:IsShown() and dp.startServiceBtn.text:GetText() == "Start Summon Service")
        dp.priceBox:SetText("1g 50s")
        dp.noteBox:SetText("Fast lock")
        dp.startServiceBtn._scripts["OnClick"](dp.startServiceBtn)
        assert(OS.Driver.state == "open" and OS.db.driver.price == 15000)
        assert(not OS.MainWindow.frame:IsShown(), "Main frame must close on Start Summon Service")
        assert(mh:IsShown() and castBtn:IsShown(), "Mini HUD & CastButton must show")
        assert(not dr:IsShown(), "Queue drawer must stay hidden at 0 riders")

        -- 5. Setup during active shift keeps Mini HUD visible and switches CTA to Return to Mini HUD
        mh.setupBtn._scripts["OnClick"](mh.setupBtn)
        assert(OS.MainWindow.frame:IsShown() and OS.MainWindow.activeTab == "drive")
        assert(dp.startServiceBtn.text:GetText() == "Return to Mini HUD")
        assert(mh:IsShown() and castBtn:IsShown(), "Mini HUD + CastButton must remain visible while Setup is open")
        dp.noteBox:SetText("Updated note")
        dp.startServiceBtn._scripts["OnClick"](dp.startServiceBtn)
        assert(not OS.MainWindow.frame:IsShown() and OS.db.driver.note == "Updated note")

        -- 6. Auto Crew Sync: Friends online -> Guild online -> In Group -> DC'd offline (no fallthrough) + 20-char name
        MockState.friends["clickeralphalongname"] = { name = "Clickeralphalongname", connected = true }
        MockState.inGuild = true
        MockState.guildMembers = { { name = "Guildhelper-EU-PvE", online = true } }
        assert(OS.Driver.AddCrew("Clickeralphalongname") == true)
        assert(OS.Driver.AddCrew("Guildhelper") == true)
        assert(OS.Driver.AddCrew("Offlinealt") == true)
        -- BUG-CREW6-05: Duplicate check runs BEFORE cap of 3
        local dupOk, dupErr = OS.Driver.AddCrew("Clickeralphalongname")
        assert(not dupOk and dupErr == "duplicate", "BUG-CREW6-05: Duplicate crew at cap must return 'duplicate', got " .. tostring(dupErr))
        local capOk, capErr = OS.Driver.AddCrew("Fourthclicker")
        assert(not capOk and capErr == "max", "BUG-CREW6-05: New 4th crew must return 'max', got " .. tostring(capErr))
        local cl1 = OS.Driver.CrewList()
        assert(cl1[1].status == "online" and cl1[2].status == "online" and cl1[3].status == "offline", "Expected online/online/offline")
        OS.MainWindow.RefreshDrive()
        assert(dp.crewRows[1].text:GetText() == "Clickeralphalongname", "20-char name must NOT truncate to 10 chars")
        assert(dp.crewRows[1].statusBadge:GetText():find("Online", 1, true))

        -- Party join moves Clicker 1 to "group"; disconnect stays strictly "offline" even while on Friends list
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Clickeralphalongname", connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        assert(OS.Driver.CrewList()[1].status == "group", "Connected group member must be 'group'")
        MockState.groupMembers[1].connected = false
        OS.FireWowEvent("UNIT_CONNECTION", "party1", false)
        assert(OS.Driver.CrewList()[1].status == "offline", "DC'd group member must be 'offline' (no Friends fallthrough)")
        MockState.inGroup = false
        MockState.groupMembers = {}
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")

        -- 7. Queue drawer shows on 1+ riders, supports 4+ via scroll, keeps Done/Trade/Kick/Block
        local qIds = { "QRowAA", "QRowBB", "QRowCC", "QRowDD" }
        for i = 1, 4 do
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~" .. qIds[i] .. "~Riverglades~15000~0~0~0.2.0", "WHISPER", "Rider" .. i)
        end
        assert(dr:IsShown() and dr.rows[1]:IsShown() and dr.rows[3]:IsShown(), "Drawer must show 3 visible rows")
        assert(dr.moreLabel:IsShown() and dr.moreLabel:GetText():find("1-3 of 4", 1, true))
        dr._scripts["OnMouseWheel"](dr, -1)
        assert(OS.MainWindow.queueScrollOffset == 1 and dr.rows[3].reqId == "QRowDD", "Scroll wheel must reach rider #4")
        assert(dr.rows[1].btn1.text:GetText() == "Done" and dr.rows[1].btn2.text:GetText() == "Trade" and dr.rows[1].btn3.text:GetText() == "Kick")

        -- 8. Combat lockdown keeps non-secure Mini HUD/Queue Drawer live, uses overlay, re-syncs cleanly after combat
        MockState.combat = true
        OS.FireWowEvent("PLAYER_REGEN_DISABLED")
        assert(castBtn.combatLabel:IsShown(), "Combat overlay must show during combat")
        assert(OS.MainWindow.castButtonDirty == true, "Combat must flag castButtonDirty")
        MockState.shards = 2
        OS.Emit("DRIVER_CHANGED")
        assert(mh.shardsText:GetText():find("2 Shards", 1, true), "Mini HUD shards must still update during combat")
        MockState.combat = false
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        assert(not castBtn.combatLabel:IsShown() and OS.MainWindow.castButtonDirty == false, "Exit combat must clear overlay & resync")

        -- 9. Stop Service clears forceMiniHud and hides Mini HUD, Queue Drawer, and CastButton
        mh.stopBtn._scripts["OnClick"](mh.stopBtn)
        assert(OS.Driver.state == "closed" and OS.MainWindow.forceMiniHud == false)
        assert(not mh:IsShown() and not dr:IsShown() and not castBtn:IsShown(), "Stop Service must hide Mini HUD, Drawer, and CastButton")

        -- 10. BUG-CREW5-01: Combat exit drops stale paused beacons and sends only open
        OS.ChannelOutbox.Reset()
        OS.Driver.Open("Riverglades", 15000, 3, "")
        MockState.time = MockState.time + 5
        OS.ChannelOutbox.Reset()
        MockState.sentAddon = {}
        MockState.combat = true
        OS.FireWowEvent("PLAYER_REGEN_DISABLED")
        assert(OS.Driver.state == "paused" and OS.Driver.pauseReason == "combat", "BUG-CREW5-01: Entering combat must auto-pause")
        assert(#MockState.sentAddon == 0, "BUG-CREW5-01: Restricted combat must hold beacons in outbox")
        MockState.sentAddon = {}
        MockState.combat = false
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        assert(OS.Driver.state == "open", "BUG-CREW5-01: Exiting combat must resume open")
        local sawPausedExit, sawOpenExit = false, false
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i].msg or ""
          if m:find("~paused~", 1, true) then sawPausedExit = true end
          if m:find("~open~", 1, true) then sawOpenExit = true end
        end
        assert(not sawPausedExit and sawOpenExit, "BUG-CREW5-01: Combat exit must drain 0 stale paused beacons and broadcast open")
        OS.Driver.Close()

        -- 11. BUG-CREW6-02: QueueDrawer Block sends N~1~<id>~blocked before deleting row
        OS.db.driver.autoInvite = false
        OS.Driver.Open("Riverglades", 15000, 3, "")
        MockState.sentAddon = {}
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~BlkReg~Riverglades~15000~~0.2.6~", "WHISPER", "Block Target")
        assert(dr:IsShown() and dr.rows[1]:IsShown() and dr.rows[1].btn3.text:GetText() == "Block", "BUG-CREW6-02: Expected Block button on queued row")
        dr.rows[1].btn3._scripts["OnClick"](dr.rows[1].btn3)
        assert(#OS.Driver.queue == 0 and OS.Block.IsBlocked("Block Target", "rider"), "BUG-CREW6-02: QueueDrawer Block must remove and block rider")
        local sentBlockedN = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "OPENSUM" and MockState.sentAddon[i].msg == "N~1~BlkReg~blocked" then sentBlockedN = true; break end
        end
        assert(sentBlockedN, "BUG-CREW6-02: QueueDrawer Block must send N~1~BlkReg~blocked before deleting queue entry")
        OS.Block.Remove("Block Target")
        OS.Driver.Close()
        OS.db.driver.autoInvite = true
      `,
        "Suite 14 Drive Setup Redesign, Mini HUD, Queue Drawer & Auto Crew Sync"
      );
    },
  },
  {
    name: "15. Wuber Discovery, Ride Bounty, Official 947 Map, Connection Health, Test Mode & StepBar",
    run() {
      // 15a. Wuber discovery: no self-echo Q lock, WuberHelperData.made freshness, f[27] slot hop, K~ gossip & W~ bounty
      const L1 = createLuaState(`
        OpenSummonDB = {
          schemaVersion = 2,
          stats = {
            wuberLiveChannel = {
              ["EU-PvE|H"] = { name = "WuberRideH", slot = 1, ts = 1735400000 },
            },
          },
        }
        WuberHelperData = {
          channels = {
            ["EU-PvE"] = {
              Horde = {
                live = { channel = "WuberRouteH", made = 1735500000 },
                drivers = { "Seeded Lock" },
              },
            },
          },
        }
      `);
      runLua(
        L1,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        local wb = OS.AdapterHost.Get("wuber")
        assert(wb.ActiveChannelName() == "WuberRouteH", "Fresher WuberHelperData.made must beat stale saved WuberRideH, got " .. tostring(wb.ActiveChannelName()))
        assert(wb.ReachFacts().locked == false, "Startup without peer traffic must stay unlocked")

        -- Self-echo Q/D on CHANNEL must update lastOwnEchoAt without locking channel
        wb.HandleMessage("Q~1~1~~~~~~2.9.31", "CHANNEL", "Test Warlock", "WuberRouteH")
        assert(wb.ReachFacts().locked == false, "Self-echo Q must NEVER lock channel")
        assert(wb.ReachFacts().lastOwnEchoAt > 0, "Self-echo Q must record lastOwnEchoAt")

        -- K~ gossip queues valid fresh targets (<10m), drops >=10m and self, sends whispered Q without listing unconfirmed driver
        MockState.sentAddon = {}
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "K~1~GossipLock:2~StaleGossip:12~Test Warlock:1", "WHISPER", "Peer Source")
        assert(#OS.AdapterHost.GetDrivers() == 0, "Unconfirmed K~ gossip target must NOT list as driver before answering D")
        wb:WhisperDiscoveryRound(true)
        MockState.time = MockState.time + 2
        OS.RunTickers()
        local sawGossipQ, sawStaleQ, sawSelfQ = false, false, false
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "WUBER" and m.chatType == "WHISPER" and m.msg:sub(1, 4) == "Q~1~" then
            if m.target == "GossipLock" then sawGossipQ = true end
            if m.target == "StaleGossip" then sawStaleQ = true end
            if m.target == "Test Warlock" then sawSelfQ = true end
          end
        end
        assert(sawGossipQ and not sawStaleQ and not sawSelfQ, "K~ gossip must whisper Q only to fresh non-self targets")

        -- W~ bounty RX (valid same-faction, cross-faction dropped, copper==0 cancel) & TX
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "W~1~Everlook~20000~A~25", "CHANNEL", "Ally Rider")
        assert(#OS.AdapterHost.GetDemand() == 0, "Cross-faction W~ bounty must be dropped")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "W~1~Everlook~20000~H~25", "CHANNEL", "Bounty Rider")
        local dem = OS.AdapterHost.GetDemand()
        assert(#dem == 1 and dem[1].key == "everlook" and dem[1].maxCopper == 20000 and dem[1].bountyCount == 1, "Inbound W~ bounty must populate demand")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "W~1~Everlook~0~H~1", "WHISPER", "Bounty Rider")
        assert(#OS.AdapterHost.GetDemand() == 0, "Inbound W~ with copper=0 must cancel demand")

        -- Seed a known Wuber driver, then TX bounty via BroadcastBounty
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~Kargath~1427~500~500~50000~summon~open~1~3~H~2.9.31~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Known Wub")
        MockState.sentAddon = {}
        local okTx = wb:BroadcastBounty("Kargath", 15000, 20)
        assert(okTx == true)
        local sawChanW, sawWhispW = false, false
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "WUBER" and m.msg == "W~1~Kargath~15000~H~20" then
            if m.chatType == "CHANNEL" then sawChanW = true
            elseif m.chatType == "WHISPER" and m.target == "Known Wub" then sawWhispW = true end
          end
        end
        assert(sawChanW and sawWhispW, "BroadcastBounty must send W~ on channel and whisper known drivers")
      `,
        "15a Wuber discovery, K~ gossip & W~ bounty"
      );

      // 15b. f[27] slot hop to WuberRouteH (slot 6) on fresh client starting on WuberRideH
      const L2 = createLuaState();
      runLua(
        L2,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        local wb = OS.AdapterHost.Get("wuber")
        assert(wb.ActiveChannelName() == "WuberRideH" and wb.ReachFacts().locked == false)

        local f = {}
        for i = 1, 35 do f[i] = "" end
        f[1] = "Orgrimmar"; f[5] = "50000"; f[7] = "open"; f[10] = "H"; f[11] = "2.9.31"; f[27] = "6"
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(f, "~"), "WHISPER", "Voice Driver")
        assert(wb.ActiveChannelName() == "WuberRouteH" and wb.ReachFacts().locked == true, "f[27]=6 must hop to WuberRouteH and lock")
      `,
        "15b Wuber f[27] slot hop"
      );

      // 15c. Ride Request bounty lifecycle + auto-cancel + UI + Official 947 Map + ConnectionHealth/RunFix + TestMode + StepBar
      const L3 = createLuaState();
      runLua(
        L3,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        OS.MainWindow.Create()

        -- 1. Ride Request bounty: RequestRideBounty / GetRideBounty / CancelRideBounty / auto-cancel
        MockState.sentAddon = {}
        local okB, bObj = OS.Rider.RequestRideBounty("Everlook", 25000)
        assert(okB and bObj.place == "Everlook" and bObj.copper == 25000)
        assert(OS.Rider.GetRideBounty().place == "Everlook")
        local sawBountyTx = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 13) == "W~1~Everlook~" then
            sawBountyTx = true
          end
        end
        assert(sawBountyTx, "RequestRideBounty must broadcast W~")

        -- Open driver serving requested hub auto-cancels bounty
        MockState.sentAddon = {}
        OS.AdapterHost.ReportDriver("native", { name = "Ever Lock", dest = "Everlook", price = 20000, state = "open", seats = 2, faction = "H" })
        MockState.time = MockState.time + 2
        OS.RunTickers()
        assert(OS.Rider.GetRideBounty() == nil, "Open driver for requested hub must auto-cancel bounty")
        local sawCancelTx = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg == "W~1~Everlook~0~H~1" then
            sawCancelTx = true
          end
        end
        assert(sawCancelTx, "Auto-cancel must emit W~ copper=0 cancel")

        -- Manual CancelRideBounty & auto-cancel on booking
        MockState.epoch = MockState.epoch + 65
        assert(OS.Rider.RequestRideBounty("Gadgetzan", 10000) == true)
        assert(OS.Rider.CancelRideBounty("cancel") == true and OS.Rider.GetRideBounty() == nil)
        MockState.epoch = MockState.epoch + 65
        OS.AdapterHost.ReportDriver("native", { name = "Tan Lock", dest = "Gadgetzan", price = 15000, state = "paused", faction = "H" })
        assert(OS.Rider.RequestRideBounty("Gadgetzan", 10000) == true)
        OS.AdapterHost.ReportDriver("native", { name = "Tan Book", dest = "Gadgetzan", price = 15000, state = "busy", faction = "H" })
        assert(OS.Rider.BookDriver({ name = "Tan Book", dest = "Gadgetzan", price = 15000, state = "busy", adapterId = "native" }) == true)
        assert(OS.Rider.GetRideBounty() == nil, "Booking a driver must auto-cancel active bounty")
        OS.Rider.Cancel()
        OS.AdapterHost.ClearSightings()

        -- 2. Official WoW Azeroth mapID = 947 tile loader + fallback + cropped UV projection
        local QBM = OS.QuickBookMenu
        assert(QBM.LoadOfficialMap() == false and QBM.usingOfficialMap == false, "Must fall back to mini_azeroth.tga when art layers unavailable")
        assert(QBM.fallbackMapTex:IsShown(), "Fallback texture must show when art layers missing")

        MockState.mapArtLayers = {
          [947] = { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } },
        }
        MockState.mapArtTextures = {
          [947] = { 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112 },
        }
        assert(QBM.LoadOfficialMap() == true and QBM.usingOfficialMap == true, "Must load official 947 art tiles")
        assert(not QBM.fallbackMapTex:IsShown(), "Fallback texture must hide when official map loaded")
        assert(#QBM.mapTiles == 12 and QBM.mapTiles[1]:IsShown(), "Expected 12 cropped map tiles")
        assert(QBM.canvas._clipsChildren == true, "Map canvas must set SetClipsChildren(true)")
        assert(QBM.mapTiles[1]._texCoord ~= nil, "Edge tiles must apply SetTexCoord crop")

        local cx, cy = QBM.ProjectToCroppedAzeroth(947, 0.50, 0.49)
        assert(math.abs(cx - 0.5) < 0.001 and math.abs(cy - 0.5) < 0.001, "947 direct crop projection mismatch")
        MockState.worldPosFn = function(mid, pos) return 1, { x = 100, y = 200 } end
        MockState.mapPosFn = function(cid, wpos, target)
          return target, { GetXY = function() return 0.50, 0.49 end }
        end
        local zx, zy = QBM.ProjectToCroppedAzeroth(1454, 0.45, 0.64)
        assert(math.abs(zx - 0.5) < 0.001 and math.abs(zy - 0.5) < 0.001, "Zone->947 world projection mismatch")
        assert(QBM.ProjectToCroppedAzeroth(1454, 0, 0) == nil, "0,0 must project nil")

        -- 3. Ride tab cleanup, 3-choice landing, top List|Map|Quick Ride bar, idle banner hidden
        local rp = OS.MainWindow.panels.ride
        assert(rp.maxPriceBox == nil and rp.openOnlyBtn == nil and rp.gapsLabel == nil, "Removed Ride bloat controls must stay nil")
        assert(rp.qbBtn == nil and rp.mapBtn == nil, "Top Quick Ride / Map buttons must be removed")
        assert(rp.banner.acceptInvBtn == nil and rp.banner.acceptSumBtn == nil and rp.banner.tradeBtn == nil and rp.banner.leaveBtn == nil)
        assert(QBM.topBar == nil, "Old QBM.topBar must be removed in favor of 3 full-width Ride buttons")
        OS.MainWindow.ShowTab("ride")
        assert(OS.MainWindow.rideMode == "choose", "Fresh login Ride tab must start on 3-choice landing")
        assert(rp.chooseWrap:IsShown() and not rp.banner:IsShown() and not rp.filterCard:IsShown() and not rp.rideActionBtn:IsShown())
        assert(rp.modeListBtn:IsShown() and rp.modeMapBtn:IsShown() and rp.modeQuickBtn:IsShown())
        rp.modeListBtn._scripts["OnClick"](rp.modeListBtn)
        assert(OS.MainWindow.rideMode == "drivers" and not rp.chooseWrap:IsShown() and not rp.banner:IsShown())
        assert(not rp.countLabel:GetText():find("Zero%-VIP sort"), "Must remove (Zero-VIP sort) suffix")
        assert(rp.pingBtn.text:GetText() == "Refresh", "Ping button must be renamed to Refresh")
        assert(rp.rideActionBtn.text:GetText() == "Quick Ride Summons", "Idle bottom CTA must say Quick Ride Summons")
        rp.rideActionBtn._scripts["OnClick"](rp.rideActionBtn)
        assert(OS.MainWindow.rideMode == "qb_list" and QBM.listWrap:IsShown(), "Clicking Quick Ride Summons must open Quick Ride list")
        -- Hover trap regression: hovering -> HideAll() -> SetRideMode("qb_list") must NOT leave screen blank
        QBM.hovering = true
        QBM.HideAll()
        assert(QBM.hovering == false and QBM.dirty == false, "HideAll must reset hovering and dirty")
        OS.MainWindow.SetRideMode("qb_list")
        assert(QBM.listWrap:IsShown(), "Returning to qb_list after HideAll must show listWrap")
        rp.modeMapBtn._scripts["OnClick"](rp.modeMapBtn)
        assert(OS.MainWindow.rideMode == "qb_map" and QBM.mapWrap:IsShown())
        -- Mini-Map pin combined OnEnter/OnLeave keeps hover animation
        QBM.pins[1]._scripts["OnEnter"](QBM.pins[1])
        assert(QBM.pins[1]._hoverGoal == 1, "Mini-Map pin OnEnter must trigger hover glow animation")
        QBM.pins[1]._scripts["OnLeave"](QBM.pins[1])
        assert(QBM.pins[1]._hoverGoal == 0, "Mini-Map pin OnLeave must reverse hover glow animation")
        rp.modeListBtn._scripts["OnClick"](rp.modeListBtn)
        assert(OS.MainWindow.rideMode == "drivers")

        -- 4. Header Connection icon (green/orange/red) + OpenSummonReachModal per-row Fix + RunFix
        local connBtn = OS.MainWindow.connBtn
        assert(connBtn ~= nil, "Header UI.connBtn must exist")
        -- Initially loading ("..") because no peers heard yet
        OS.MainWindow.RefreshConnectionBadge()
        assert(connBtn.text:GetText() == "..", "Expected '..' orange loading badge, got " .. connBtn.text:GetText())

        -- Disable both networks -> red "!" error badge + modal Fix button
        OS.AdapterHost.SetEnabled("native", false)
        OS.AdapterHost.SetEnabled("wuber", false)
        OS.MainWindow.RefreshConnectionBadge()
        assert(connBtn.text:GetText() == "!", "Disabled nets must show red '!' badge")
        OS.MainWindow.ToggleReachModal()
        local modal = OS.MainWindow.reachModal
        assert(modal ~= nil and modal:IsShown() and modal.rows[1].fixBtn:IsShown(), "Reach modal must show per-row Fix button")
        assert(OS.AdapterHost.RunFix({ kind = "enable_nets", target = "all" }) == true)
        assert(OS.AdapterHost.IsEnabled("native") and OS.AdapterHost.IsEnabled("wuber"), "RunFix enable_nets must enable both adapters")

        -- Leave Wuber channel -> join fix; low driver price -> price50s fix
        MockState.channels["WuberRideH"] = nil
        MockState.channelById[8] = nil
        assert(OS.AdapterHost.RunFix({ kind = "join", target = "WuberRideH" }) == true)
        assert(MockState.channels["WuberRideH"] ~= nil, "RunFix join must join WuberRideH")
        OS.Driver.Open("Orgrimmar", 1000, 3, "")
        local hLow = OS.AdapterHost.ConnectionHealth()
        assert(hLow.level == "error" and hLow.primaryFix.kind == "price50s", "Low price must surface price50s fix")
        assert(OS.AdapterHost.RunFix(hLow.primaryFix) == true and OS.Driver.GetShift().price == 5000, "RunFix price50s must raise price to 50s")
        OS.Driver.Close()

        -- Peer Wuber beacon locks Wuber channel + adds driver sighting -> green "OK" badge
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~Orgrimmar~1454~452~638~50000~summon~open~1~3~H~2.9.31~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Live Peer")
        OS.MainWindow.RefreshConnectionBadge()
        assert(connBtn.text:GetText() == "OK", "Live sighting must show green 'OK' badge, got " .. connBtn.text:GetText())
        modal:Hide()
        OS.AdapterHost.ClearSightings()

        -- 5. Test Mode: zero outbound traffic, synthetic drivers across 5 hubs, simulated rider & driver, clean wipe
        MockState.sentAddon, MockState.sentChat, MockState.joinedAttempts, MockState.invited, MockState.initiatedTrade = {}, {}, {}, {}, {}
        local sp = OS.MainWindow.panels.settings
        assert(sp.testModeBtn ~= nil, "Settings must include testModeBtn")
        sp.testModeBtn._scripts["OnClick"](sp.testModeBtn)
        assert(OS.IsTestMode() == true, "Clicking testModeBtn must enable Test Mode")
        assert(OS.MainWindow.testBadge:IsShown(), "Header [TEST] badge must show")
        local tmDrivers = OS.AdapterHost.GetDrivers("", true, 0)
        local tmHubs = {}
        for i = 1, #tmDrivers do tmHubs[tmDrivers[i].destKey or tmDrivers[i].dest] = true end
        local hubCount = 0
        for _ in pairs(tmHubs) do hubCount = hubCount + 1 end
        assert(#tmDrivers >= 6 and hubCount == 5, "Expected >=6 synthetic drivers across 5 hubs, got " .. #tmDrivers .. " across " .. hubCount)

        -- Zero outbound calls during Test Mode Ping, Bounty, Rider QuickRide, Driver Open/Invite/Trade
        OS.AdapterHost.PingAll(true)
        assert(OS.Rider.RequestRideBounty("Everlook", 20000) == true)
        OS.Rider.CancelRideBounty("cancel")
        assert(OS.Rider.QuickRideLocation("orgrimmar", 15000) == true)
        assert(OS.Rider.active and OS.Rider.active._testMode == true)
        assert(OS.TestMode.SimulateAccept() == true and OS.Rider.active.stage == "ingroup")
        assert(OS.TestMode.SimulateSummon() == true and OS.Rider.active.stage == "summon_accepted")
        assert(OS.TestMode.SimulateTrade() == true and OS.Rider.active.stage == "paid")

        OS.Driver.Open("Orgrimmar", 15000, 3, "")
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1]._testMode == true, "Test Mode Driver.Open must seed synthetic Test Rider")
        local tmReqId = OS.Driver.queue[1].id
        assert(OS.Driver.OnInviteClicked(tmReqId) == true)
        assert(#MockState.sentAddon == 0 and #MockState.sentChat == 0 and #MockState.joinedAttempts == 0 and #MockState.invited == 0 and #MockState.initiatedTrade == 0,
          "Test Mode MUST produce ZERO outbound addon/chat/join/invite/trade calls")
        OS.Driver.Close()

        sp.testModeBtn._scripts["OnClick"](sp.testModeBtn)
        assert(OS.IsTestMode() == false, "Clicking testModeBtn again must disable Test Mode")
        assert(not OS.MainWindow.testBadge:IsShown(), "Header [TEST] badge must hide on disable")
        assert(#OS.AdapterHost.GetDrivers("", true, 0) == 0, "Disabling Test Mode must wipe synthetic drivers")
        assert(OS.Rider.active == nil, "Disabling Test Mode must wipe synthetic active ride")

        -- 6. OS.StepBar: Rider 5-step + Driver 5-step progression + b.stepBar + mh.stepBar
        local SB = OS.StepBar
        local rs2, _ = SB.RiderStep({ stage = "ingroup", price = 50000 })
        local rs3, _ = SB.RiderStep({ stage = "summon_accepted", price = 50000 })
        local rs4, _ = SB.RiderStep({ stage = "arrived", price = 50000 })
        local rs5Free, capFree = SB.RiderStep({ stage = "arrived", price = 0 })
        assert(rs2 == 2 and rs3 == 3 and rs4 == 4 and rs5Free == 5 and capFree:find("Free ride", 1, true), "RiderStep mapping mismatch")

        local ds2, _ = SB.DriverStep({ id = "AaBbCc", stage = "invited", price = 50000 }, nil)
        local ds3, _ = SB.DriverStep({ id = "AaBbCc", stage = "joined", price = 50000 }, nil)
        local ds4, _ = SB.DriverStep({ id = "AaBbCc", stage = "arrived", price = 50000 }, { open = true, reqId = "AaBbCc" })
        local ds5Free, _ = SB.DriverStep({ id = "AaBbCc", stage = "arrived", price = 0 }, nil)
        assert(ds2 == 2 and ds3 == 3 and ds4 == 4 and ds5Free == 5, "DriverStep mapping mismatch")

        -- Mounted b.stepBar & mh.stepBar (182px MiniHud, 452px Settings)
        OS.AdapterHost.ReportDriver("native", { name = "Step Lock", dest = "Orgrimmar", price = 50000, state = "open", seats = 2, faction = "H" })
        OS.Rider.BookDriver({ name = "Step Lock", dest = "Orgrimmar", price = 50000, state = "open", adapterId = "native" })
        OS.MainWindow.ShowTab("ride")
        assert(rp.banner.stepBar ~= nil and rp.banner.stepBar:IsShown() and rp.banner.stepBar.currentStep == 1, "b.stepBar must render active ride step")
        OS.Rider.Cancel()

        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~SbTest~Orgrimmar~50000~0~0~0.2.0", "WHISPER", "Step Rider")
        local mh = OS.MainWindow.miniHud
        assert(mh:GetWidth() == 416 and mh:GetHeight() == 214 and mh.stepBar ~= nil and mh.stepBar:IsShown(), "MiniHud must be 416x214 with mh.stepBar")
        assert(MockState.frames["OpenSummonCastButton"]:GetWidth() == 416 and MockState.frames["OpenSummonCastButton"]:GetHeight() == 66, "CastButton must be 416x66")
        assert(mh.stepBar.currentStep >= 1, "mh.stepBar must reflect active queue step")
        OS.Driver.Close()

        assert(sp.testModeBtn ~= nil, "Settings must include testModeBtn")

        -- 7. Wave 2 fixes + WorldMapPins offset/OpenMapAPI/no-seats-badge/glow + Big CTA glow hover (NO square rim)
        assert(rp.rideActionBtn._osGlowReady == true and rp.rideActionBtn._osHoverRim == nil, "Quick Ride Summons must glow with NO square outer rim")
        assert(OS.MainWindow.panels.drive.startServiceBtn._osGlowReady == true and OS.MainWindow.panels.drive.startServiceBtn._osHoverRim == nil, "Start Summon Service must glow with NO square outer rim")
        assert(MockState.frames["OpenSummonCastButton"]._osGlowReady == true and MockState.frames["OpenSummonCastButton"]._osHoverRim == nil, "Mini HUD 1-button must glow with NO square outer rim")

        -- Driver.AcceptById auto-invites when pending; Rider auto-accepts authorized PARTY_INVITE_REQUEST
        OS.db.driver.autoInvite = false
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        MockState.invited = {}
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~AccInv~Orgrimmar~50000~0~0~0.2.0", "WHISPER", "Auto Rider")
        assert(OS.Driver.queue[1] and OS.Driver.queue[1].status == "pending")
        assert(OS.Driver.AcceptById("AccInv") == true)
        assert(OS.Driver.queue[1].stage == "invited" and MockState.invited[#MockState.invited] == "Auto Rider", "Manual AcceptById must auto-invite")
        OS.Driver.Close()
        OS.db.driver.autoInvite = true

        OS.AdapterHost.ReportDriver("native", { name = "Auto Lock", dest = "Orgrimmar", price = 50000, state = "open", seats = 2, faction = "H" })
        assert(OS.Rider.BookDriver({ name = "Auto Lock", dest = "Orgrimmar", price = 50000, state = "open", adapterId = "native" }) == true)
        MockState.popups["PARTY_INVITE"] = {}
        OS.FireWowEvent("PARTY_INVITE_REQUEST", "Random Guy")
        assert(MockState.popups["PARTY_INVITE"].inviteAccepted == nil, "Unauthorized invite must NOT auto-accept")
        OS.FireWowEvent("PARTY_INVITE_REQUEST", "Auto Lock")
        assert(MockState.popups["PARTY_INVITE"].inviteAccepted == 1 and OS.Rider.pendingInviteFrom == nil and OS.Rider.active.stage == "invited",
          "Authorized driver invite must auto-accept")
        OS.Rider.Cancel()

        -- TestMode emits TESTMODE_CHANGED, wipes activeByChar & _testMode bounty, zeroes CastButton macrotext
        local tmEvents = 0
        OS.On("TESTMODE_CHANGED", function() tmEvents = tmEvents + 1 end)
        OS.TestMode.SetEnabled(true)
        assert(tmEvents == 1, "TestMode.SetEnabled(true) must emit TESTMODE_CHANGED")
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        assert(MockState.frames["OpenSummonCastButton"]:GetAttribute("macrotext") == "", "CastButton macrotext must stay empty in Test Mode")
        OS.Driver.Close()
        OS.Rider.RequestRideBounty("Everlook", 10000)
        assert(OS.db.rider.bounty and OS.db.rider.bounty._testMode == true, "Test Mode bounty must carry _testMode tag")
        OS.Rider.active = nil
        OS.db.rider.activeByChar = { ["alt-eu-pve"] = { driver = "Testlock Alpha", _testMode = true } }
        OS.TestMode.SetEnabled(false)
        assert(tmEvents == 2, "TestMode.SetEnabled(false) must emit TESTMODE_CHANGED")
        assert(OS.db.rider.activeByChar["alt-eu-pve"] == nil, "activeByChar synthetic rides must wipe even when Rider.active is nil")
        assert(OS.db.rider.bounty == nil, "Test Mode bounty must wipe on OFF")

        -- RunFix enable_nets blocked during combat
        MockState.combat = true
        local okEn, errEn = OS.AdapterHost.RunFix({ kind = "enable_nets", target = "all" })
        assert(not okEn and errEn == "combat", "RunFix enable_nets must block in combat")
        MockState.combat = false

        -- WorldMapPins: no seats badge, /pinScale SetPoint math, OpenMapAPI stitched support, glow hover
        local fakeChild = CreateFrame("Frame", nil, UIParent)
        fakeChild:SetSize(1000, 500)
        fakeChild:SetScale(0.5)
        WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
        WorldMapFrame.ScrollContainer = { Child = fakeChild }
        WorldMapFrame.GetMapID = function() return 1454 end
        WorldMapFrame:Show()
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Pin Lock", dest = "Orgrimmar", mapID = 1454, x = 0.5, y = 0.4, price = 30000, state = "open", seats = 7, faction = "H" })
        OS.WorldMapPins.Refresh()
        local p1 = OS.WorldMapPins.pins[1]
        assert(p1 ~= nil and p1:IsShown(), "WorldMapPin 1 must show")
        assert(p1.badgeBg == nil and p1.badgeText == nil, "Seats number badge must be removed")
        -- canvasScale = 0.5 => pinScale = 2 => offset (0.5*1000)/2 = 250, -(0.4*500)/2 = -100
        assert(p1._lastPoint[4] == 250 and p1._lastPoint[5] == -100, "Pin coords must divide by pinScale, got " .. tostring(p1._lastPoint[4]) .. "," .. tostring(p1._lastPoint[5]))
        assert(p1.glow ~= nil and p1.priceShadow ~= nil and p1.priceSpec ~= nil, "Prettier price pill & glow halo must exist")
        p1._scripts["OnEnter"](p1)
        assert(p1._hoverGoal == 1, "Pin hover OnEnter must animate glow & grow")
        p1._scripts["OnUpdate"](p1, 0.2)
        assert(p1._hoverLevel == 1 and p1.icon:GetWidth() > 26, "Pin icon must grow slightly on hover")
        p1._scripts["OnLeave"](p1)
        assert(p1._hoverGoal == 0, "Pin hover OnLeave must reverse animation")
        -- OpenMapAPI stitched projection
        OpenMapAPI = {
          IsStitched = function() return true end,
          WorldFromMap = function(mid, x, y) return 0.3, 0.6 end,
          MapFromWorld = function(smid, u, v) return 0.25, 0.5 end,
          ArtTopLevel = function() return 400 end,
        }
        OS.WorldMapPins.Refresh()
        assert(p1._lastPoint[4] == 125 and p1._lastPoint[5] == -125, "Stitched OpenMapAPI projection must apply")
        assert(p1:GetFrameLevel() >= 410, "OpenMapAPI ArtTopLevel must raise pin frame level")
        OpenMapAPI = nil
        -- Inline World Map Pin Popover (Golden Quick Ride & Normal + Request Summon + Browse)
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Qr Pin Lock", dest = "Orgrimmar", mapID = 1454, x = 0.5, y = 0.4, price = 40000, state = "open", seats = 2, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        OS.WorldMapPins.Refresh()
        if OS.MainWindow.frame then OS.MainWindow.frame:Hide() end
        local qp1 = OS.WorldMapPins.pins[1]
        qp1._scripts["OnClick"](qp1)
        local pop = OS.WorldMapPins.popover
        assert(OS.UITheme.ASSETS.corner_gold and OS.UITheme.ASSETS.rail_h_gold and OS.UITheme.ASSETS.rail_v_gold and OS.UITheme.ASSETS.summon_btn_gold, "Theme.ASSETS must register all 4 gold textures")
        assert(pop ~= nil and pop:IsShown() and not OS.MainWindow.frame:IsShown(), "Pin click must open inline popover without hijacking MainWindow")
        assert(pop._osChrome ~= nil and pop.topAccent == nil, "Popover must use rune chrome with no flat topAccent")
        assert(pop._osChrome._accent == "gold" and pop.reqBtn._osSummonAsset == OS.UITheme.ASSETS.summon_btn_gold, "Quick Ride pin must switch popover chrome and summon button to gold assets")
        assert(pop.offer.isQuick == true and pop.reqBtn.text:GetText() == "Request Summon", "Quick Ride pin must show Golden Request Summon popover")
        local function assertNoLvl20Leak(txt, where)
          local s = tostring(txt or "")
          local lo = s:lower()
          assert(not s:find("20%+") and not lo:find("lvl 20", 1, true) and not lo:find("level 20", 1, true) and not s:find("%f[%a]WL%f[%A]") and not lo:find("golden", 1, true), "Foreground lvl 20+/WL/Golden leak in " .. where .. ": " .. s)
        end
        assertNoLvl20Leak(pop.badgeTxt:GetText(), "WorldMapPopover.badgeTxt")
        assertNoLvl20Leak(pop.reqBtn.sub and pop.reqBtn.sub:GetText(), "WorldMapPopover.reqBtn.sub")
        assert(pop.reqBtn._osAnimStyle == "apple_spring" and pop.reqBtn._osAttention == true, "Popover Request Summon must use spring + attention cue")
        -- Check QuickBook strip, Ride plan subtext, and ineligible Drive/MiniHud button labels
        OS.MainWindow.selectedLocationKey = "orgrimmar"
        OS.MainWindow.SetRideMode("qb_map")
        assertNoLvl20Leak(QBM.strip.line2:GetText(), "QBM.strip.line2 (single)")
        assertNoLvl20Leak(OS.MainWindow.lastRidePlan and OS.MainWindow.lastRidePlan.sub, "MainWindow.lastRidePlan.sub")
        OS.AdapterHost.ReportDriver("native", { name = "Cluster Lock", dest = "Ratchet", mapID = 1413, x = 0.63, y = 0.37, price = 40000, state = "open", seats = 2, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        QBM.Refresh("qb_map", "", 0, true)
        assertNoLvl20Leak(QBM.strip.line2:GetText(), "QBM.strip.line2 (cluster)")
        local prevCls, prevLvl = MockState.playerClass, MockState.playerLevel
        MockState.playerClass = "MAGE"; MockState.playerLevel = 60
        OS.MainWindow.RefreshDrive()
        OS.MainWindow.SyncCastButton()
        assertNoLvl20Leak(OS.MainWindow.panels.drive.qrOptInBtn.text:GetText(), "drive.qrOptInBtn")
        if OS.MainWindow.miniHud and OS.MainWindow.miniHud.qrBtn then
          assertNoLvl20Leak(OS.MainWindow.miniHud.qrBtn.text:GetText(), "miniHud.qrBtn")
        end
        MockState.playerClass, MockState.playerLevel = prevCls, prevLvl
        OS.MainWindow.RefreshDrive()
        OS.MainWindow.SyncCastButton()
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Qr Pin Lock", dest = "Orgrimmar", mapID = 1454, x = 0.5, y = 0.4, price = 40000, state = "open", seats = 2, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        OS.WorldMapPins.Refresh()
        OS.MainWindow.SetRideMode("drivers")
        OS.MainWindow.frame:Hide()
        OS.WorldMapPins.HidePopover()
        qp1 = OS.WorldMapPins.pins[1]
        qp1._scripts["OnClick"](qp1)
        assert(pop:IsShown(), "Popover must re-open for browseBtn assertion")
        pop.browseBtn._scripts["OnClick"](pop.browseBtn)
        assert(not pop:IsShown() and OS.MainWindow.frame:IsShown() and OS.MainWindow.rideMode == "drivers", "Browse must hide popover and open filtered Ride List")
        assert(rp.filterBox:GetText() == "Orgrimmar", "Browse must pre-fill destination filter")
        rp.filterBox:SetText("")
        OS.MainWindow.frame:Hide()
        qp1._scripts["OnClick"](qp1)
        pop.reqBtn._scripts["OnClick"](pop.reqBtn)
        assert(not pop:IsShown() and OS.Rider.active ~= nil and OS.Rider.active.isQuickRide == true and OS.MainWindow.riderHud:IsShown(), "Request Summon must book Quick Ride and show RiderHud")
        OS.Rider.Cancel()

        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Norm Pin Lock", dest = "Orgrimmar", mapID = 1454, x = 0.5, y = 0.4, price = 30000, state = "open", seats = 2, queue = 0, quickRide = false, faction = "H" })
        OS.WorldMapPins.Refresh()
        qp1._scripts["OnClick"](qp1)
        assert(pop:IsShown() and pop.offer.isQuick == false and pop.reqBtn.text:GetText() == "Request Summon")
        assert(pop._osChrome._accent == "purple" and pop.reqBtn._osSummonAsset == OS.UITheme.ASSETS.summon_btn, "Normal pin must switch popover chrome and summon button to purple assets")
        pop.reqBtn._scripts["OnClick"](pop.reqBtn)
        assert(not pop:IsShown() and OS.Rider.active ~= nil and OS.Rider.active.isQuickRide == false and OS.MainWindow.riderHud:IsShown())
        OS.Rider.Cancel()
        OS.WorldMapPins.HideAll()
        WorldMapFrame = nil

        -- 8. StepBar bespoke TGA assets, continent tag removal & OpenSummonRiderHud flow
        local T = OS.UITheme
        assert(T.ASSETS.step_track and T.ASSETS.step_fill and T.ASSETS.step_nodes, "Theme.ASSETS must register step_track/step_fill/step_nodes")

        -- Zero [Kal]/[EK]/[WF] continent tags in QuickBook list rows & map strip
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Org Tag", dest = "Orgrimmar", price = 50000, state = "open", seats = 2, faction = "H" })
        OS.MainWindow.SetRideMode("qb_list")
        local r1Txt = QBM.rows[1].nameTxt:GetText() or ""
        assert(not r1Txt:find("%[Kal%]") and not r1Txt:find("%[EK%]") and not r1Txt:find("%[WF%]"), "QuickBook row must NOT contain [Kal]/[EK]/[WF], got " .. r1Txt)
        OS.MainWindow.selectedLocationKey = "orgrimmar"
        OS.MainWindow.SetRideMode("qb_map")
        local s1Txt = QBM.strip.line1:GetText() or ""
        assert(not s1Txt:find("%[Kal%]") and not s1Txt:find("%[EK%]") and not s1Txt:find("%[WF%]"), "Map strip must NOT contain [Kal]/[EK]/[WF], got " .. s1Txt)

        -- Booking while MainWindow is open hides MainWindow and shows OpenSummonRiderHud
        OS.MainWindow.ShowTab("ride")
        assert(OS.MainWindow.frame:IsShown() and not OS.MainWindow.riderHud:IsShown())
        MockState.zone = "Mulgore"
        assert(OS.Rider.BookDriver({ name = "Org Tag", dest = "Orgrimmar", price = 50000, state = "open", adapterId = "native" }) == true)
        local rh = OS.MainWindow.riderHud
        assert(rh ~= nil and rh:IsShown() and not OS.MainWindow.frame:IsShown(), "Booking must hide MainWindow and show OpenSummonRiderHud")
        assert(rh:GetWidth() == 420 and rh:GetHeight() == 168 and rh.actionBtn:GetWidth() == 400 and rh.actionBtn:GetHeight() == 62, "RiderHud must be 420x168 with 400x62 CTA")
        assert(rh.actionBtn ~= nil and rh.actionBtn._osHoverRim == nil and rh.stepBar ~= nil and rh.stepBar._compact == false)
        assert(rh.actionBtn._osAttentionStyle == "apple_breathe_sheen" and rh.actionBtn._osAttention == false, "Waiting RiderHud CTA must NOT pulse attention")
        assert(rh.stepBar.trackLeft ~= nil and rh.stepBar.trackMid ~= nil and rh.stepBar.trackRight ~= nil and rh.stepBar.trackTip ~= nil)
        assert(rh.stepBar.currentStep == 1 and rh.cancelBtn:IsShown() and rh.stepBar.nodes[1].label:GetText() == "Requested")

        -- Verify 2x2 rune medallion atlas UVs (purple active, upcoming, done emerald, gold active) + black lit numbers
        local n1uv = rh.stepBar.nodes[1].art._texCoord
        local n2uv = rh.stepBar.nodes[2].art._texCoord
        assert(n1uv[1] == 0 and n1uv[2] == 0.5 and n1uv[3] == 0.5 and n1uv[4] == 1, "Step 1 purple active UV mismatch")
        assert(n2uv[1] == 0 and n2uv[2] == 0.5 and n2uv[3] == 0 and n2uv[4] == 0.5, "Step 2 upcoming UV mismatch")
        assert(rh.stepBar.nodes[1]:GetWidth() == 34 and rh.stepBar.nodes[2]:GetWidth() == 28, "Active node must be pillSize+6 (34/28)")
        local a1c = rh.stepBar.nodes[1].num._textColor
        assert(a1c and a1c[1] < 0.1 and a1c[2] < 0.1 and a1c[3] < 0.1, "Active lit gem number must be black")

        -- StepBar gold accent UV check
        rh.stepBar:SetState(3, OS.StepBar.RIDER_LABELS, "gold", nil)
        local g1uv = rh.stepBar.nodes[1].art._texCoord
        local g3uv = rh.stepBar.nodes[3].art._texCoord
        assert(g1uv[1] == 0.5 and g1uv[2] == 1 and g1uv[3] == 0 and g1uv[4] == 0.5, "Done node must use emerald UV")
        assert(g3uv[1] == 0.5 and g3uv[2] == 1 and g3uv[3] == 0.5 and g3uv[4] == 1, "Active gold node must use gold UV")
        local d1c = rh.stepBar.nodes[1].num._textColor
        assert(d1c and d1c[1] < 0.1 and d1c[2] < 0.1 and d1c[3] < 0.1, "Done lit gem number must be black")
        assert(rh.stepBar.trackTip:IsShown(), "trackTip spark must show while 0 < progress < 1")

        -- Re-open MainWindow hides RiderHud; closing restores RiderHud
        OS.MainWindow.ShowTab("ride")
        assert(OS.MainWindow.frame:IsShown() and not rh:IsShown(), "Opening MainWindow must hide RiderHud")
        OS.MainWindow.Toggle()
        assert(not OS.MainWindow.frame:IsShown() and rh:IsShown(), "Closing MainWindow must restore RiderHud")

        -- Step progression: 1 -> 2 (invite) -> 3 (summon) -> 4 (arrived, cancel hidden) -> 5 (paid) -> click Finish hides HUD
        MockState.popups["PARTY_INVITE"] = {}
        OS.FireWowEvent("PARTY_INVITE_REQUEST", "Org Tag")
        assert(rh.stepBar.currentStep == 2, "Auto-accepted invite must advance RiderHud to step 2")
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Org Tag", connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        OS.FireWowEvent("CONFIRM_SUMMON")
        assert(rh.stepBar.currentStep == 3 and rh.actionBtn._osAttention == true, "Summon popup must advance to step 3 and enable attention cue")
        rh.actionBtn._scripts["OnClick"](rh.actionBtn)
        MockState.zone = "Orgrimmar"
        OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(rh.stepBar.currentStep == 4 and not rh.cancelBtn:IsShown(), "Arrival must advance to step 4 and hide cancel X")
        MockState.npcName = "Org Tag"
        OS.FireWowEvent("TRADE_SHOW")
        MockState.playerTradeMoney = 50000
        OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
        assert(rh.stepBar.currentStep == 5 and not rh.stepBar.trackTip:IsShown(), "Paid ride must reach step 5 and hide trackTip")
        -- BUG-CREW6-04: Step 5 green hover glow applies immediately on frame 0 without waiting for OnUpdate
        local gc5 = rh.actionBtn._osHoverGlow and rh.actionBtn._osHoverGlow._vertexColor
        assert(gc5 and math.abs(gc5[1] - 0.204) <= 0.02 and math.abs(gc5[2] - 0.827) <= 0.02 and math.abs(gc5[3] - 0.600) <= 0.02,
          "BUG-CREW6-04: Step 5 must apply green glow synchronously before OnUpdate")
        rh.actionBtn._scripts["OnClick"](rh.actionBtn)
        assert(OS.Rider.active == nil and not rh:IsShown() and rh.actionBtn._osAttention == false, "Clicking Finish on RiderHud must clear ride, attention & hide HUD")

        -- 9. Unified Apple-HIG spring + click press + attention cue + Concept A cards + Ride/QuickBook scrollbars
        assert(T.ASSETS.card_list and T.ASSETS.card_map and T.ASSETS.card_quickride, "Theme.ASSETS must register Concept A card TGAs")
        local ccBtns = { rp.chooseWrap.btns.list, rp.chooseWrap.btns.map, rp.chooseWrap.btns.quick }
        local ccAssets = { T.ASSETS.card_list, T.ASSETS.card_map, T.ASSETS.card_quickride }
        local ccSizes = { { 396, 90 }, { 396, 90 }, { 464, 126 } }
        for i = 1, #ccBtns do
          local cb = ccBtns[i]
          assert(cb:GetWidth() == ccSizes[i][1] and cb:GetHeight() == ccSizes[i][2] and cb._osCardAsset == ccAssets[i], "Concept A card #" .. i .. " size/asset mismatch")
          assert(cb._osAnimStyle == "apple_spring" and cb._osGlowReady == true and cb._osHoverRim == nil, "Concept A card #" .. i .. " must use apple_spring with no rim")
          assert(cb._scripts["OnEnter"] ~= nil and cb._hooks["OnEnter"] ~= nil and cb._hooks["OnMouseDown"] ~= nil and cb._hooks["OnMouseUp"] ~= nil and cb._hooks["OnLeave"] ~= nil,
            "Concept A card #" .. i .. " must keep AttachTip and spring hooks")
        end
        assert(rp.chooseWrap.btns.quick:GetWidth() > rp.chooseWrap.btns.list:GetWidth() and rp.chooseWrap.btns.quick:GetHeight() > rp.chooseWrap.btns.list:GetHeight(),
          "Quick Ride hero card must be bigger than List and Map")
        rp.chooseWrap.btns.quick._hooks["OnMouseDown"](rp.chooseWrap.btns.quick)
        for _ = 1, 6 do if rp.chooseWrap.btns.quick._scripts["OnUpdate"] then rp.chooseWrap.btns.quick._scripts["OnUpdate"](rp.chooseWrap.btns.quick, 0.02) end end
        assert(rp.chooseWrap.btns.quick._osHoverLevel < 0, "Concept A Quick Ride press must dip inward")
        rp.chooseWrap.btns.quick._hooks["OnMouseUp"](rp.chooseWrap.btns.quick)
        rp.chooseWrap.btns.quick._scripts["OnClick"](rp.chooseWrap.btns.quick)
        assert(OS.MainWindow.rideMode == "qb_list", "Clicking Concept A Quick Ride card must switch to qb_list")

        assert(rp.pingBtn._osPressReady == true and rp.pingBtn._hooks["OnMouseDown"] ~= nil, "Regular buttons must have click press feedback")
        rp.pingBtn._hooks["OnMouseDown"](rp.pingBtn)
        assert(rp.pingBtn._osPressShade:IsShown() and not rp.pingBtn._osTopSpec:IsShown(), "Regular button MouseDown must show recessed press shade")
        rp.pingBtn._hooks["OnMouseUp"](rp.pingBtn)
        assert(not rp.pingBtn._osPressShade:IsShown() and rp.pingBtn._osTopSpec:IsShown(), "Regular button MouseUp must restore top specular highlight")
        local castBtn = MockState.frames["OpenSummonCastButton"]
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        assert(castBtn._osAttention == false, "Idle CastButton must NOT pulse attention")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~AttnRd~Orgrimmar~50000~0~0~0.2.0", "WHISPER", "Attn Rider")
        assert(castBtn._osAttention == true, "Queued/invited rider must trigger CastButton attention cue")
        MockState.combat = true
        OS.FireWowEvent("PLAYER_REGEN_DISABLED")
        assert(castBtn._osAttention == false, "Combat lock must stop CastButton attention cue")
        MockState.combat = false
        OS.Driver.Close()
        assert(castBtn._osAttention == false, "Closing shift must clear CastButton attention cue")

        local ctas = { rp.rideActionBtn, OS.MainWindow.panels.drive.startServiceBtn, castBtn, rh.actionBtn }
        for i = 1, #ctas do
          local b = ctas[i]
          assert(b._osAnimStyle == "apple_spring" and b._osAttentionStyle == "apple_breathe_sheen" and b._osGlowReady == true and b._osHoverRim == nil, "CTA #" .. i .. " must use apple_spring + apple_breathe_sheen with no rim")
          assert(b._scripts["OnEnter"] ~= nil and b._hooks["OnEnter"] ~= nil and b._hooks["OnMouseDown"] ~= nil and b._hooks["OnMouseUp"] ~= nil and b._hooks["OnLeave"] ~= nil,
            "CTA #" .. i .. " must keep both AttachTip and spring hooks")
        end
        local rb = rp.rideActionBtn
        rb._hooks["OnEnter"](rb)
        rb._scripts["OnUpdate"](rb, 0.05)
        assert(rb._osHoverLevel > 0.5, "Apple spring hover must pop quickly (>0.5 in 50ms), got " .. tostring(rb._osHoverLevel))
        rb._hooks["OnMouseDown"](rb)
        for _ = 1, 6 do if rb._scripts["OnUpdate"] then rb._scripts["OnUpdate"](rb, 0.02) end end
        assert(rb._osHoverLevel < 0, "Apple spring press must dip negative on MouseDown, got " .. tostring(rb._osHoverLevel))
        rb._hooks["OnMouseUp"](rb)
        rb._hooks["OnLeave"](rb)
        for _ = 1, 30 do if rb._scripts["OnUpdate"] then rb._scripts["OnUpdate"](rb, 0.016) end end
        assert(rb._osHoverLevel == 0, "Apple spring leave must settle cleanly to 0, got " .. tostring(rb._osHoverLevel))

        -- Ride Driver List scrollbar: hidden <=10 drivers (464px), shown >10 (452px) + scroll wheel
        OS.AdapterHost.ClearSightings()
        local hubs = { "Orgrimmar", "Undercity", "Thunder Bluff", "Everlook", "Gadgetzan", "Kargath", "Booty Bay", "Crossroads", "Ratchet", "Light's Hope Chapel", "Stratholme", "Scholomance", "Blackrock Spire", "Nighthaven" }
        for i = 1, 5 do
          OS.AdapterHost.ReportDriver("native", { name = "Few Lock" .. i, dest = hubs[i], price = 20000, state = "open", seats = 2, faction = "H" })
        end
        OS.MainWindow.SetRideMode("drivers")
        assert(rp.driverScroll ~= nil and not rp.driverScroll:IsShown(), "Driver scrollbar must hide at <=10 drivers")
        assert(rp.rows[1]:GetWidth() == 464, "Rows must be 464px wide without scrollbar")
        for i = 6, 14 do
          OS.AdapterHost.ReportDriver("native", { name = "Many Lock" .. i, dest = hubs[i], price = 20000, state = "open", seats = 2, faction = "H" })
        end
        OS.MainWindow.RefreshRide()
        assert(rp.driverScroll:IsShown() and rp.driverScroll.maxOffset == 4, "Driver scrollbar must show with maxOffset=4 for 14 drivers")
        assert(rp.rows[1]:GetWidth() == 452, "Rows must narrow to 452px when scrollbar is visible")
        assert(rp.moreLabel:GetText() == "Showing 1-10 of 14", "Expected Showing 1-10 of 14, got " .. tostring(rp.moreLabel:GetText()))
        rp.driverScroll._scripts["OnMouseWheel"](rp.driverScroll, -1)
        assert(OS.MainWindow.driverScrollOffset == 1 and rp.moreLabel:GetText() == "Showing 2-11 of 14", "Scrollbar wheel must shift offset to 1")

        -- Quick Ride Locations List scrollbar: shown when >7 hubs (14 hubs seeded above)
        OS.MainWindow.SetRideMode("qb_list")
        assert(QBM.listScroll ~= nil and QBM.listScroll:IsShown(), "QuickBook list scrollbar must show for >7 hubs")
        assert(QBM.rows[1]:GetWidth() == 452, "QuickBook rows must narrow to 452px when scrollbar is visible")

        -- 10. Gold-only UI rule & <20ms click perf regression gates (0 SetBackdrop on click, hovering=true click/scroll, projection & GetDrivers cache)
        assert(QBM.reqSubmitBtn._osVariant == "primary", "Bounty Request a Ride button must use primary (not gold)")

        -- Rider Quick Ride StepBar stays purple (never gold) in both RiderHud and MainWindow banner
        OS.AdapterHost.ReportDriver("native", { name = "QrPurp Lock", dest = "Orgrimmar", mapID = 1454, x = 0.45, y = 0.64, price = 20000, state = "open", seats = 3, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        assert(OS.Rider.QuickRideLocation("orgrimmar", 20000) == true)
        assert(rh:IsShown() and rh.stepBar.accent == "purple", "RiderHud StepBar must stay purple during active Quick Ride")
        OS.MainWindow.ShowTab("ride")
        assert(rp.banner:IsShown() and rp.banner.stepBar.accent == "purple", "MainWindow Ride banner StepBar must stay purple during active Quick Ride")
        OS.Rider.Cancel()

        -- QBM.hovering == true must NOT block user row click or mousewheel scroll, and SetBackdrop calls MUST stay 0!
        OS.MainWindow.SetRideMode("qb_list")
        assert(QBM.rows[1].loc ~= nil and QBM.rows[2].loc ~= nil and QBM.rows[3].loc ~= nil)
        QBM.hovering = true
        MockState.setBackdropCalls = 0
        QBM.rows[2]._scripts["OnClick"](QBM.rows[2], "LeftButton")
        assert(OS.MainWindow.selectedLocationKey == QBM.rows[2].loc.key, "QBM.hovering==true must still update selection immediately on row click")
        assert(MockState.setBackdropCalls == 0, "Repeated qb_list row click must make 0 SetBackdrop calls, got " .. MockState.setBackdropCalls)
        QBM.rows[3]._scripts["OnClick"](QBM.rows[3], "LeftButton")
        assert(OS.MainWindow.selectedLocationKey == QBM.rows[3].loc.key and MockState.setBackdropCalls == 0, "Second qb_list row click must update immediately with 0 SetBackdrop calls")
        QBM.listWrap._scripts["OnMouseWheel"](QBM.listWrap, -1)
        assert(OS.MainWindow.qbScrollOffset == 1 and MockState.setBackdropCalls == 0, "QBM.hovering==true must still scroll immediately on MouseWheel with 0 SetBackdrop calls")
        QBM.hovering = false

        -- qb_map pin clicks: 0 SetBackdrop calls + ProjectToCroppedAzeroth caches C_Map calls
        OS.MainWindow.SetRideMode("qb_map")
        assert(QBM.pins[1]:IsShown() and QBM.pins[2]:IsShown())
        MockState.setBackdropCalls = 0
        QBM.pins[1]._scripts["OnClick"](QBM.pins[1], "LeftButton")
        QBM.pins[2]._scripts["OnClick"](QBM.pins[2], "LeftButton")
        assert(OS.MainWindow.selectedLocationKey == QBM.pins[2].cluster.primary.key, "qb_map pin click must update selectedLocationKey")
        assert(MockState.setBackdropCalls == 0, "Repeated qb_map pin click must make 0 SetBackdrop calls, got " .. MockState.setBackdropCalls)

        QBM.InvalidateCache()
        local wposCalls = 0
        MockState.worldPosFn = function() wposCalls = wposCalls + 1; return 1, { x = 100, y = 200 } end
        local px1, py1 = QBM.ProjectToCroppedAzeroth(1454, 0.452, 0.638)
        local px2, py2 = QBM.ProjectToCroppedAzeroth(1454, 0.452, 0.638)
        assert(px1 == px2 and py1 == py2 and wposCalls == 1, "ProjectToCroppedAzeroth must cache repeated lookups, got wposCalls=" .. wposCalls)

        -- Drivers list row clicks: 0 SetBackdrop calls
        OS.MainWindow.SetRideMode("drivers")
        assert(rp.rows[1].driverKey ~= nil and rp.rows[2].driverKey ~= nil)
        MockState.setBackdropCalls = 0
        rp.rows[1]._scripts["OnClick"](rp.rows[1])
        rp.rows[2]._scripts["OnClick"](rp.rows[2])
        assert(OS.MainWindow.selectedDriverKey == rp.rows[2].driverKey and MockState.setBackdropCalls == 0, "Drivers row click must update selection with 0 SetBackdrop calls")

        -- AdapterHost.GetDrivers versioned cache: 0 redundant FairSort.Merge on repeated calls, fresh after ReportDriver
        local origMerge = OS.FairSort.Merge
        local mergeCalls = 0
        OS.FairSort.Merge = function(...) mergeCalls = mergeCalls + 1; return origMerge(...) end
        local v0 = OS.AdapterHost.GetDriversVersion()
        local l1 = OS.AdapterHost.GetDrivers("", false, 0)
        local l2 = OS.AdapterHost.GetDrivers("", false, 0)
        assert(l1 == l2 and mergeCalls == 0, "Repeated base GetDrivers with same version must hit cache with 0 Merge calls, got " .. mergeCalls)
        OS.AdapterHost.ReportDriver("native", { name = "Cache Bust Lock", dest = "Orgrimmar", price = 15000, state = "open", seats = 2, faction = "H" })
        assert(OS.AdapterHost.GetDriversVersion() > v0, "ReportDriver must bump GetDriversVersion")
        local l3 = OS.AdapterHost.GetDrivers("", false, 0)
        assert(mergeCalls == 1 and #l3 == #l1 + 1, "Cache must refresh cleanly after ReportDriver, got mergeCalls=" .. mergeCalls)
        OS.FairSort.Merge = origMerge

        QBM.HideAll()
        assert(not QBM.listScroll:IsShown(), "QBM.HideAll must hide listScroll")

        -- 11. Stage 3 regressions: BUG-CREW6-01 (combat dims Ride CTA), PROTO-01 (WuberBridge channel allowlist + WuberNet), PROTO-05 ("1e999"/math.huge rejected)
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "CombatRide Lock", dest = "Orgrimmar", mapID = 1454, x = 0.45, y = 0.64, price = 20000, state = "open", seats = 3, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        OS.MainWindow.ShowTab("ride")
        OS.MainWindow.selectedLocationKey = "orgrimmar"
        OS.MainWindow.SetRideMode("qb_list")
        assert(rp.rideActionBtn._osDimmed == false, "BUG-CREW6-01: Ride CTA must be undimmed out of combat")
        MockState.combat = true
        OS.FireWowEvent("PLAYER_REGEN_DISABLED")
        assert(rp.rideActionBtn._osDimmed == true, "BUG-CREW6-01: PLAYER_REGEN_DISABLED must dim open Ride CTA")
        MockState.combat = false
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        assert(rp.rideActionBtn._osDimmed == false, "BUG-CREW6-01: PLAYER_REGEN_ENABLED must un-dim open Ride CTA")
        OS.MainWindow.frame:Hide()

        -- PROTO-01: Foreign channel dropped on WuberBridge, WuberNet kept without locking
        OS.AdapterHost.ClearSightings()
        local wbAd = OS.AdapterHost.Get("wuber")
        local dropBefore = wbAd:Stats().dropped
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~Orgrimmar~1454~452~638~50000~summon~open~1~3~H~2.9.31~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Foreign Wub", nil, nil, nil, "4. Services")
        assert(#OS.AdapterHost.GetDrivers("Orgrimmar", true, 0) == 0 and wbAd:Stats().dropped == dropBefore + 1,
          "PROTO-01: WuberBridge must drop CHANNEL beacons from foreign channels")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~Orgrimmar~1454~452~638~50000~summon~open~1~3~H~2.9.31~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Legacy Wub", nil, nil, nil, "9. WuberNet")
        assert(#OS.AdapterHost.GetDrivers("Orgrimmar", true, 0) == 1 and wbAd.ActiveChannelName():lower() ~= "wubernet",
          "PROTO-01: WuberBridge must still accept WuberNet beacons without locking WuberNet")

        -- PROTO-05: Non-finite "1e999"/math.huge/NaN and uncapped bounties rejected
        assert(OS.OptNum("1e999") == nil and OS.OptNum("-1e999") == nil and OS.OptNum(math.huge) == nil and OS.OptNum(0 / 0) == nil,
          "PROTO-05: OS.OptNum must reject non-finite values")
        assert(OS.Num("1e999", 7) == 7 and OS.ParseMoney("1e999") == 0 and OS.ParseMoney("inf") == 0,
          "PROTO-05: OS.Num and OS.ParseMoney must reject infinity")
        OS.AdapterHost.ClearSightings()
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "D~1~Orgrimmar~~~~10000~open~1e999~0~H~0.2.6~~~EU-PvE~~", "CHANNEL", "Inf Seats", nil, nil, nil, "OpenSummonH")
        local infList = OS.AdapterHost.GetDrivers("Orgrimmar", true, 0)
        assert(#infList == 1 and infList[1].seats == nil, "PROTO-05: Wire seats='1e999' must parse as nil, not math.huge")
        local natAd = OS.AdapterHost.Get("native")
        local natDrop0 = natAd:Stats().dropped
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "W~1~Nighthaven~1e999~H~30", "CHANNEL", "Inf Bounty", nil, nil, nil, "OpenSummonH")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "W~1~Nighthaven~99999999~H~30", "CHANNEL", "Cap Bounty", nil, nil, nil, "OpenSummonH")
        assert(natAd:Stats().dropped == natDrop0 + 2, "PROTO-05: Non-finite and >50g OPENSUM W bounties must be dropped")
        local demList = OS.AdapterHost.GetDemand()
        for i = 1, #demList do
          assert(demList[i].key ~= "nighthaven", "PROTO-05: Rejected W bounties must not create demand entries")
        end
        OS.AdapterHost.ClearSightings()
      `,
        "15c Ride Bounty, Official 947 Map, ConnectionHealth/RunFix, Test Mode & StepBar"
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
