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

let activeStates = [];

function createLuaState(initOverridesLua = "") {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);

  const mockBootstrap = `
    __OS_TEST_ERRORS = {}
    local _unpack = table.unpack or unpack
    local function _pack(...) return { n = select("#", ...), ... } end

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
      affectingCombat = nil,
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
      declinedGroup = 0,
      confirmedSummon = 0,
      chatOpened = {},
      tellsOpened = {},
      soundsPlayed = {},
      flashedIcon = 0,
      popups = {},
      hiddenPopups = {},
      removedChannels = {},
      chatFilters = {},
      prints = {},
      joinedAttempts = {},
      refusedChannels = {},
      disabledChannels = {},
      channels = {
        ["OpenSummonH"] = 7,
        ["WuberRideH"] = 8,
        ["SummonersUnion"] = 6,
        ["Services"] = 4,
        ["Trade"] = 2,
        ["General"] = 1,
      },
      channelById = {
        [7] = "OpenSummonH",
        [8] = "WuberRideH",
        [6] = "SummonersUnion",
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
        AddOnMessageLockdown = 11,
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
    function GetServerTime() return MockState.epoch end
    function hooksecurefunc(tblOrName, nameOrFn, maybeFn)
      local tbl, key, fn
      if type(tblOrName) == "table" then
        tbl, key, fn = tblOrName, nameOrFn, maybeFn
      elseif type(tblOrName) == "string" then
        tbl, key, fn = _G, tblOrName, nameOrFn
      end
      if tbl and key and type(fn) == "function" and type(tbl[key]) == "function" then
        local orig = tbl[key]
        tbl[key] = function(...)
          local res = _pack(orig(...))
          fn(...)
          return _unpack(res, 1, res.n)
        end
      end
    end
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
    function UnitIsDeadOrGhost(u)
      if u == "player" or u == nil then return MockState.dead end
      for i = 1, #MockState.groupMembers do
        local m = MockState.groupMembers[i]
        if m.unit == u then return m.dead == true end
      end
      return false
    end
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
      if MockState.inRaid then return #MockState.groupMembers end
      if not MockState.inGroup then return 0 end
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
    function UnitAffectingCombat(u)
      if u == "player" then
        if MockState.affectingCombat ~= nil then return MockState.affectingCombat end
        return MockState.combat
      end
      return false
    end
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
      DeclineGroup = function()
        MockState.declinedGroup = (MockState.declinedGroup or 0) + 1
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
    function DeclineGroup() C_PartyInfo.DeclineGroup() end
    function LeaveParty() C_PartyInfo.LeaveParty() end

    C_SummonInfo = {
      ConfirmSummon = function() MockState.confirmedSummon = MockState.confirmedSummon + 1 end,
      GetSummonConfirmTimeLeft = function() return MockState.summonTimeLeft end,
      GetSummonConfirmSummoner = function() return MockState.summonSummoner end,
    }
    function ConfirmSummon() C_SummonInfo.ConfirmSummon() end

    function StaticPopup_FindVisible(which) return MockState.popups[which] end
    function StaticPopup_Hide(which) MockState.hiddenPopups[#MockState.hiddenPopups + 1] = which end

    function GetChannelList()
      local out = {}
      for id, nm in pairs(MockState.channelById) do
        out[#out + 1] = id
        out[#out + 1] = nm
        out[#out + 1] = MockState.disabledChannels[nm] == true
      end
      return _unpack(out)
    end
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
    NUM_CHAT_WINDOWS = 4
    ChatFrame1 = { _name = "ChatFrame1" }
    ChatFrame2 = { _name = "ChatFrame2" }
    function ChatFrame_RemoveChannel(cf, ch)
      MockState.removedChannels[#MockState.removedChannels + 1] = { frame = cf and cf._name or "", channel = ch }
    end
    function ChatFrame_AddMessageEventFilter(ev, fn)
      MockState.chatFilters[ev] = MockState.chatFilters[ev] or {}
      MockState.chatFilters[ev][#MockState.chatFilters[ev] + 1] = fn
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
      if w._scripts and w._scripts[ev] then return end
      local list = w._hooksList and w._hooksList[ev]
      if list then
        for i = 1, #list do list[i](w, ...) end
      end
    end

    local function AnchorXY(pt, l, b, r, t)
      pt = tostring(pt or "CENTER"):upper()
      local x = (l + r) * 0.5
      if pt:find("LEFT", 1, true) then x = l
      elseif pt:find("RIGHT", 1, true) then x = r end
      local y = (b + t) * 0.5
      if pt:find("TOP", 1, true) then y = t
      elseif pt:find("BOTTOM", 1, true) then y = b end
      return x, y
    end

    local function ComputeBounds(w, depth)
      if not w then return 0, 0, 1024, 768 end
      if w._left ~= nil or w._right ~= nil or w._top ~= nil or w._bottom ~= nil then
        local l = w._left or 100
        local t = w._top or 500
        local r = w._right or (l + (w._w or 0))
        local b = w._bottom or (t - (w._h or 0))
        return l, b, r, t
      end
      local pts = w._points
      if not pts or #pts == 0 or (depth or 0) > 8 then
        local l, t = 100, 500
        return l, t - (w._h or 0), l + (w._w or 0), t
      end
      local l, b, r, t
      local ww, wh = w._w or 0, w._h or 0
      for i = 1, #pts do
        local p = pts[i]
        local pt = tostring(p[1] or "CENTER"):upper()
        local rel = p[2]
        if type(rel) == "string" then rel = _G[rel] end
        if type(rel) ~= "table" or rel == w then rel = UIParent end
        local rl, rb, rr, rt = ComputeBounds(rel, (depth or 0) + 1)
        local rx, ry = AnchorXY(p[3] or pt, rl, rb, rr, rt)
        local ax = rx + (tonumber(p[4]) or 0)
        local ay = ry + (tonumber(p[5]) or 0)
        if pt:find("LEFT", 1, true) then
          l = ax
          if r == nil then r = ax + ww end
        elseif pt:find("RIGHT", 1, true) then
          r = ax
          if l == nil then l = ax - ww end
        else
          l = ax - ww * 0.5
          r = ax + ww * 0.5
        end
        if pt:find("TOP", 1, true) then
          t = ay
          if b == nil then b = ay - wh end
        elseif pt:find("BOTTOM", 1, true) then
          b = ay
          if t == nil then t = ay + wh end
        else
          b = ay - wh * 0.5
          t = ay + wh * 0.5
        end
      end
      return l or 100, b or (500 - wh), r or (100 + ww), t or 500
    end

    local function FireShowCascade(w)
      if w._scripts["OnShow"] then w._scripts["OnShow"](w) end
      FireHooks(w, "OnShow")
      for i = 1, #w._children do
        local c = w._children[i]
        if c._shown then FireShowCascade(c) end
      end
    end

    local function CollectShownChildren(w, out)
      for i = 1, #w._children do
        local c = w._children[i]
        if c._shown then
          out[#out + 1] = c
          CollectShownChildren(c, out)
        end
      end
    end

    local function FireSizeChanged(w, oldW, oldH)
      if w._w ~= oldW or w._h ~= oldH then
        if w._scripts["OnSizeChanged"] then w._scripts["OnSizeChanged"](w, w._w, w._h) end
        FireHooks(w, "OnSizeChanged", w._w, w._h)
      end
    end

    local function NewMockWidget(wtype, name, parent)
      local w = {
        _type = wtype,
        _name = name,
        _parent = parent,
        _children = {},
        _points = {},
        _shown = true,
        _attrs = {},
        _scripts = {},
        _hooks = {},
        _hooksList = {},
        _text = "",
        _backdrop = nil,
        _bgColor = nil,
        _alpha = 1,
        _focused = false,
        _level = 1,
        _w = 0,
        _h = 0,
      }
      if parent and parent._children then
        parent._children[#parent._children + 1] = w
      end
      function w:SetSize(a, b)
        local ow, oh = self._w, self._h
        self._w, self._h = a or 0, b or 0
        FireSizeChanged(self, ow, oh)
      end
      function w:SetWidth(a)
        local ow, oh = self._w, self._h
        self._w = a or 0
        FireSizeChanged(self, ow, oh)
      end
      function w:SetHeight(b)
        local ow, oh = self._w, self._h
        self._h = b or 0
        FireSizeChanged(self, ow, oh)
      end
      function w:GetWidth() return self._w end
      function w:GetHeight() return self._h end
      function w:GetLeft() local l = ComputeBounds(self); return l end
      function w:GetRight() local _, _, r = ComputeBounds(self); return r end
      function w:GetTop() local _, _, _, t = ComputeBounds(self); return t end
      function w:GetBottom() local _, b = ComputeBounds(self); return b end
      function w:SetPoint(a1, a2, a3, a4, a5)
        self._lastPoint = { a1, a2, a3, a4, a5 }
        local pt = a1 or "CENTER"
        local rel, relPt, x, y
        if type(a2) == "number" or a2 == nil then
          rel, relPt, x, y = self._parent or UIParent, pt, a2 or 0, a3 or 0
        elseif type(a3) == "number" or a3 == nil then
          rel, relPt, x, y = a2, pt, a3 or 0, a4 or 0
        else
          rel, relPt, x, y = a2, a3, a4 or 0, a5 or 0
        end
        local replaced = false
        for i = 1, #self._points do
          if self._points[i][1] == pt then
            self._points[i] = { pt, rel, relPt, x, y }
            replaced = true
            break
          end
        end
        if not replaced then
          self._points[#self._points + 1] = { pt, rel, relPt, x, y }
        end
      end
      function w:GetPoint(idx)
        local pt = self._points[idx or 1]
        if not pt then return nil end
        return pt[1], pt[2], pt[3], pt[4], pt[5]
      end
      function w:GetNumPoints() return #self._points end
      function w:SetScale(s) self._scale = s end
      function w:GetScale() return self._scale or 1 end
      function w:SetAllPoints(rel)
        local r = rel or self._parent or UIParent
        self._points = {
          { "TOPLEFT", r, "TOPLEFT", 0, 0 },
          { "BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0 },
        }
      end
      function w:ClearAllPoints()
        self._points = {}
        self._lastPoint = nil
      end
      function w:SetFrameStrata(s) self._strata = s end
      function w:GetFrameStrata() return self._strata or "MEDIUM" end
      function w:SetFrameLevel(l) self._level = l end
      function w:GetFrameLevel() return self._level end
      function w:SetMovable(b) end
      function w:SetClampedToScreen(b) self._clamped = b and true or false end
      function w:SetClampRectInsets(...) self._clampInsets = { ... } end
      function w:EnableMouse(b) end
      function w:EnableMouseWheel(b) self._mouseWheel = b end
      function w:SetClipsChildren(b) self._clipsChildren = b end
      function w:SetEnabled(b) self._enabled = b and true or false end
      function w:IsEnabled() return self._enabled ~= false end
      function w:IsProtected()
        return self._protected == true or (type(self._template) == "string" and self._template:find("Secure", 1, true) ~= nil) or false
      end
      function w:IsMouseOver() return self._mouseOver == true end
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
        local prev = self._scripts[k]
        if prev then
          self._scripts[k] = function(...)
            prev(...)
            return fn(...)
          end
        else
          self._scripts[k] = fn
        end
      end
      function w:SetAttribute(k, v) self._attrs[k] = v end
      function w:GetAttribute(k) return self._attrs[k] end
      function w:SetBackdrop(bd) MockState.setBackdropCalls = MockState.setBackdropCalls + 1; self._backdrop = bd end
      function w:SetBackdropColor(...) self._bgColor = { ... } end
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
        if was then
          if self._scripts["OnEditFocusLost"] then self._scripts["OnEditFocusLost"](self) end
          FireHooks(self, "OnEditFocusLost")
        end
      end
      function w:IsVisible()
        if not self._shown then return false end
        local p = self._parent
        while p do
          if not p._shown then return false end
          p = p._parent
        end
        return true
      end
      function w:Show()
        local wasVis = self:IsVisible()
        self._shown = true
        if not wasVis and self:IsVisible() then
          FireShowCascade(self)
        end
      end
      function w:Hide()
        local wasVis = self:IsVisible()
        local visChildren = wasVis and {} or nil
        if visChildren then CollectShownChildren(self, visChildren) end
        self._shown = false
        if wasVis then
          if self._scripts["OnHide"] then self._scripts["OnHide"](self) end
          FireHooks(self, "OnHide")
          for i = 1, #visChildren do
            local c = visChildren[i]
            if c._scripts["OnHide"] then c._scripts["OnHide"](c) end
            FireHooks(c, "OnHide")
          end
        end
      end
      function w:IsShown() return self._shown end
      function w:StartMoving() end
      function w:StopMovingOrSizing() end
      function w:GetCenter()
        local l, b, r, t = ComputeBounds(self)
        return (l + r) * 0.5, (b + t) * 0.5
      end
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
    UIParent._w, UIParent._h = 1024, 768
    UIParent._left, UIParent._bottom, UIParent._right, UIParent._top = 0, 0, 1024, 768
    Minimap = NewMockWidget("Frame", "Minimap")
    GameTooltip = NewMockWidget("GameTooltip", "GameTooltip")
    GameTooltip._lines = {}
    GameTooltip._owner = nil
    function GameTooltip:SetOwner(owner) self._owner = owner; self._lines = {} end
    function GameTooltip:IsOwned(owner) return self._owner == owner and self:IsShown() end
    function GameTooltip:AddLine(txt) self._lines[#self._lines + 1] = tostring(txt or "") end
    local _origTipHide = GameTooltip.Hide
    function GameTooltip:Hide() self._owner = nil; _origTipHide(self) end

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

  activeStates.push(L);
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

function checkAndReleaseStates(label) {
  for (let idx = 0; idx < activeStates.length; idx++) {
    const L = activeStates[idx];
    const errs = evalLuaJson(L, "_G.__OS_TEST_ERRORS", `${label} state #${idx + 1} __OS_TEST_ERRORS`);
    if (Array.isArray(errs) && errs.length > 0) {
      throw new Error(`${label} had ${errs.length} swallowed Lua error(s): ${errs.join(" | ")}`);
    }
    if (typeof lua.lua_close === "function") lua.lua_close(L);
  }
  activeStates = [];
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
        assert(tonumber(p[7]) >= 10000, "f[5] price must be >= 10000")
        assert(p[12] == "H", "f[10] faction mismatch")
        assert(p[16] == "", "f[14] must be blank before hearing peers")
        assert(p[18] == "1", "f[16] must be 1")
        assert(p[19] == "", "f[17] summoner must be blank when self summons")
        assert(p[27] == "" or p[27] == nil, "f[25] must be blank")
        assert(p[31] == "J", "f[29] rulesetCode mismatch: " .. tostring(p[31]))
        assert(p[34] == "J4454", "f[32] realmClaim mismatch: " .. tostring(p[34]))
        assert(p[36] == "" or p[36] == nil, "f[34] must be blank")

        -- Price < 10000c (including 0 = Ask and 5000c = 50s) MUST skip Wuber D while keeping Native D
        MockState.sentAddon = {}
        OS.Driver.Open("Riverglades", 5000, 3, "Cheap")
        local wuberSent, nativeSent = false, false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 4) == "D~1~" then wuberSent = true end
          if MockState.sentAddon[i].prefix == "OPENSUM" and MockState.sentAddon[i].msg:sub(1, 4) == "D~1~" then nativeSent = true end
        end
        assert(not wuberSent, "Must skip WUBER D when price < 10000c")
        assert(nativeSent, "Must still send OPENSUM D when price < 10000c")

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
        OS.ChannelOutbox.Reset()
        OS.Driver.Open("Riverglades", 100000, 3)
        MockState.sentAddon = {}
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Some Rider")
        MockState.time = MockState.time + 5
        OS.RunTickers()
        local dRepliesEarly = 0
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 4) == "D~1~" then dRepliesEarly = dRepliesEarly + 1 end
        end
        assert(dRepliesEarly == 0, "Q must respect 15s quiet window")
        MockState.sentAddon = {}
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
        assert(wuber:Stats().walkIndex == nil and wuber.PrimaryChannels == nil, "Deleted DC-41 walkIndex/PrimaryChannels must stay nil")
        MockState.time = MockState.time + 5
        OS.RunTickers()
        assert(wuber.ActiveChannelName() == "WuberLiftH" and wuber:Stats().channel == "WuberLiftH", "Must walk to WuberLiftH after 4s gap, got " .. tostring(wuber.ActiveChannelName()))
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

        local pWtb = chat.ParseLine("WTB summon to Riverglades", "Rider One")
        local pLf = chat.ParseLine("LF summon to Riverglades 123", "Rider One")
        assert(pWtb and pWtb.kind == "demand" and pLf and pLf.kind == "demand", "WTB/LF summon must parse as demand")
        assert(OS.AdapterHost.GetDemand == nil and OS.Rider.DemandGaps == nil, "Deleted DC-01 inbound demand APIs must stay nil")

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
        assert(OS.Driver.GetShift().seats == 37, "Raid auto seats must be 40 - 3 = 37, got " .. tostring(OS.Driver.GetShift().seats))
        local cl5, onlineCnt5 = OS.Driver.CrewList(), 0
        for i = 1, #cl5 do
          if cl5[i].status == "group" or cl5[i].status == "online" then onlineCnt5 = onlineCnt5 + 1 end
        end
        assert(onlineCnt5 == 1 and OS.Driver.CrewOnlineCount == nil, "Only Clicker A is connected, got " .. onlineCnt5)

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
        assert(OS.db.stats.blockedDrops == nil, "Deleted DC-44 blockedDrops stat must stay nil")
        OS.Driver.Close()

        -- Rider hides blocked driver, QuickBookLocation skips seats==0, crewKeys + trade overpay + UI_INFO_MESSAGE
        OS.AdapterHost.ReportDriver("native", { name = "Shady Guy", dest = "Orgrimmar", price = 50000, state = "open", faction = "H", seats = 2 })
        OS.AdapterHost.ReportDriver("native", { name = "Full Driver", dest = "Orgrimmar", price = 50000, state = "open", faction = "H", seats = 0 })
        OS.AdapterHost.ReportDriver("native", { name = "Good Driver", dest = "Orgrimmar", price = 80000, state = "open", faction = "H", seats = 2 })
        local visible = OS.AdapterHost.GetDrivers("Orgrimmar")
        assert(#visible == 2 and visible[1].name == "Good Driver" and visible[2].name == "Full Driver", "Blocked driver must be hidden and seats==0 ranked after open")

        assert(OS.Rider.QuickBook == nil, "Deleted DC-03 Rider.QuickBook must stay nil")
        local okQB, active = OS.Rider.QuickBookLocation("orgrimmar")
        assert(okQB and active.driver == "Good Driver", "QuickBookLocation must skip seats==0 and pick Good Driver")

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
        assert(OS.Rider.active.paid == true and OS.Rider.active.stage == "summoning", "B-26: Pre-summon trade must set paid=true without overwriting summoning stage")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "S~1~" .. active.id .. "~summon_accepted", "WHISPER", "Good Driver")
        assert(OS.Rider.active.stage == "paid", "B-26: Expected auto-promotion to paid stage on summon_accepted")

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

        -- Verify Native Classic WoW UI mounts logo64.tga & pin_drop.tga only
        local expectedMedia = { "logo64.tga" }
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
        if (!Array.isArray(msgs)) return [];
        for (const m of msgs) {
          const safeMsg = m.msg.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
          const safePrefix = m.prefix.replace(/"/g, '\\"');
          const safeChat = m.chatType.replace(/"/g, '\\"');
          const chanArg = safeChat === "CHANNEL" ? (m.prefix === "WUBER" ? '"WuberRideH"' : (m.prefix === "SUMUNION" ? '"SummonersUnion"' : '"OpenSummonH"')) : '""';
          runLua(
            toL,
            `OpenSummon.FireWowEvent("CHAT_MSG_ADDON", "${safePrefix}", "${safeMsg}", "${safeChat}", "${fromName}", nil, nil, nil, ${chanArg})`,
            `relay ${m.prefix}`
          );
        }
        return msgs;
      }

      // 1. Driver opens shift -> relays beacons to Rider -> Rider QuickBooks
      runLua(driverL, `OpenSummon.Driver.AddCrew("Click Helper"); OpenSummon.Driver.Open("Orgrimmar", 100000, 3)`, "Driver open");
      relayAddon(driverL, "Driver Lock", riderL);

      const okBook = evalLuaJson(riderL, `select(1, OpenSummon.Rider.QuickBookLocation("orgrimmar"))`, "Rider QuickBookLocation");
      assert.equal(okBook, true, "Rider QuickBookLocation should succeed");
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
      // 10a. WuberBridge prefers already-joined WuberRouteH (slot 6) over unjoined WuberRideH (slot 1)
      const L1 = createLuaState(`
        MockState.channels["WuberRideH"] = nil
        MockState.channelById[8] = nil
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

        -- Receiving lone WUBER Q must NOT lock; 2nd distinct peer Q (or verified peer D) locks WuberLiftH and persists wuberLiveChannel
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Peer Lock", nil, nil, nil, "WuberLiftH")
        assert(wuber.ReachFacts().locked == false, "Lone peer Q must NOT lock live channel")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Peer Lock Two", nil, nil, nil, "WuberLiftH")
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

        assert(OS.UITheme.IsClassic() == true and OS.UITheme.ASSETS.pin_drop ~= nil, "Native Classic WoW UI + pin_drop.tga must be active")

        assert(OS.db.rider.watched == nil and OS.Rider.DemandGaps == nil, "Deleted DC-01/DC-32b watched & DemandGaps must stay nil")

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
        assert(pPaid.macro:find("/w Whisper-Rider", 1, true), "Thanks macro must compact slash target for /w")

        local beforeSum = OS.db.history.summons or 0
        castBtn._scripts["PostClick"](castBtn, "LeftButton", false)
        assert(#OS.Driver.queue == 0 and OS.db.history.summons == beforeSum + 1, "Thanks click must finish & count summon")

        -- Whisper-back opt-in + rate limit (1x/player/hr, >=8s gap, never in combat)
        local chat = OS.AdapterHost.Get("chat")
        chat.ResetWhisperBackLimits()
        MockState.sentChat = {}
        OS.db.driver.whisperBack = false
        assert(chat.TryWhisperBack("Ask One", "riverglades") == false, "Must not whisper back when OFF")
        OS.db.driver.whisperBack = true
        assert(chat.TryWhisperBack("Ask One", "riverglades") == true, "First whisper back must send")
        assert(#MockState.sentChat == 1 and MockState.sentChat[1].chatType == "WHISPER")
        local okDup, errDup = chat.TryWhisperBack("Ask One", "riverglades")
        assert(not okDup and errDup == "player_cd", "Must enforce 1hr per-player cooldown")
        local okGap, errGap = chat.TryWhisperBack("Ask Two", "riverglades")
        assert(not okGap and errGap == "gap", "Must enforce 8s global gap")
        MockState.epoch = MockState.epoch + 10
        MockState.combat = true
        local okCbt, errCbt = chat.TryWhisperBack("Ask Two", "riverglades")
        assert(not okCbt and errCbt == "combat", "Must refuse whisper back in combat")
        MockState.combat = false

        -- Rider 1-button lifecycle + review/stars removed (Zero-VIP unaffected)
        OS.Driver.Close()
        MockState.inGroup = false
        MockState.groupMembers = {}
        assert(not castBtn:IsShown() and not miniHud:IsShown(), "Closing shift must hide CastButton & MiniHud")
        OS.AdapterHost.ReportDriver("native", {
          name = "Fair Lock", dest = "Riverglades", price = 40000, state = "open", seats = 3, queue = 0, faction = "H"
        })
        local idlePlan = OS.Rider.NextButtonPlan()
        assert(idlePlan.kind == "quickride_menu" and idlePlan.title == "Quick Ride Summons" and idlePlan.sub == "Select bookings with fair drivers")
        local qbOk, qbErr = OS.Rider.QuickBookLocation("riverglades")
        assert(qbOk == true, "QuickBookLocation failed: " .. tostring(qbErr))
        assert(OS.Rider.NextButtonPlan().kind == "wait")
        MockState.popups["PARTY_INVITE"] = {}
        OS.db.rider.autoAcceptInvite = false
        OS.FireWowEvent("PARTY_INVITE_REQUEST", "Fair Lock")
        assert(OS.Rider.NextButtonPlan().kind == "invite")
        OS.Rider.AcceptPendingInvite()
        OS.db.rider.autoAcceptInvite = true
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Fair Lock", connected = true } }
        OS.FireWowEvent("CONFIRM_SUMMON")
        assert(OS.Rider.NextButtonPlan().kind == "summon")
        OS.Rider.AcceptPendingSummon()
        MockState.zone = "Riverglades"
        OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(OS.Rider.NextButtonPlan().kind == "trade")

        MockState.npcName = "Fair Lock"
        OS.FireWowEvent("TRADE_SHOW")
        MockState.playerTradeMoney = 40000
        OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
        assert(OS.Rider.active.stage == "paid")
        assert(OS.Rider.NextButtonPlan().kind == "thanks")
        assert(OS.db.history.rides == 1, "Paid ride must increment local history.rides")

        -- Review/stars removed: RateActive, SendRating, banner.starBtns must be nil
        if not OS.MainWindow.frame then OS.MainWindow.Create() end
        local p = OS.MainWindow.panels.ride
        assert(OS.Rider.RateActive == nil and OS.AdapterHost.SendRating == nil, "RateActive and AdapterHost.SendRating must be removed")
        assert(OS.AdapterHost.Get("native").SendRating == nil and OS.AdapterHost.Get("wuber").SendRating == nil, "Adapter SendRating methods must be removed")
        assert(p and p.banner and p.banner.starBtns == nil, "Ride banner must not create starBtns")
        assert(OS.db.history.ratings == nil, "Deleted history.ratings must stay nil")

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
        assert(OS.Places.InZone == nil, "Deleted DC-21 Places.InZone must stay nil")
        assert(OS.Places.GoesTo("Zul'Farrak", "Tanaris") == true, "ZF must go to Tanaris")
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

        -- 5. AdapterHost: no native fallback for whisper/chat, 660s Wuber TTL
        assert(OS.AdapterHost.SendStage("whisper", "SomeGuy", "AbCdEf", "invited") == false, "Must not fall back to native for whisper")
        assert(OS.AdapterHost.SendDecline("chat", "SomeGuy", "AbCdEf", "busy") == false, "Must not fall back to native for chat")
        OS.AdapterHost.ClearSightings()
        MockState.time = 1350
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

        -- 7. WuberBridge: EU-RPPvP code, epoch-seeded f[26], X order in f[26] beating equal-ord D, Q cold-ask f[8], WuberNet non-lock, whisper-Q reply & ReachFacts
        local wb = OS.AdapterHost.Get("wuber")
        assert(wb.RulesetCode("EU-RPPvP") == "D" and wb.RulesetCode("US-RPPvP") == "I", "RP-PvP ruleset codes must map to D/I")
        OS.db.stats.wuberOrderLast = 0
        MockState.epoch = 1798580000
        local bf1 = wb.BuildBeaconFields({ dest = "Orgrimmar", price = 50000, state = "open", ruleset = "EU-PvE", faction = "H" })
        local bf2 = wb.BuildBeaconFields({ dest = "Orgrimmar", price = 50000, state = "open", ruleset = "EU-PvE", faction = "H" })
        assert(tonumber(bf1[26]) > 100 and tonumber(bf2[26]) == tonumber(bf1[26]) + 1, "f[26] must be epoch-seeded and monotonic")
        assert(bf1[17] == "", "f[17] summoner must stay blank by default")

        -- Outbound X puts monotonic order in f[26] (parts[28]), NOT f[2] (parts[4]), and inbound X beats D on equal ord
        OS.ChannelOutbox.Reset()
        MockState.sentAddon = {}
        wb:CloseShift({ dest = "Orgrimmar" })
        local xMsg = nil
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 4) == "X~1~" then xMsg = MockState.sentAddon[i].msg end
        end
        assert(xMsg ~= nil, "CloseShift must emit WUBER X~1~")
        local xp = OS.Split(xMsg, "~")
        assert(xp[3] == "Orgrimmar" and xp[4] == "" and tonumber(xp[28]) == tonumber(bf2[26]) + 1,
          "Outbound X must put monotonic order in f[26] (p[28]) with empty f[2], got p[4]=" .. tostring(xp[4]) .. " p[28]=" .. tostring(xp[28]))

        wb.HandleMessage("Q~1~", "CHANNEL", "SomePeer", "WuberNet")
        assert(wb.ReachFacts().locked == false, "WuberNet peer Q must NOT lock live channel")

        OS.AdapterHost.ClearSightings()
        local eqOrd = tostring(tonumber(xp[28]) + 5)
        local fEqD, fEqX = {}, {}
        for i = 1, 35 do fEqD[i] = "" end
        for i = 1, 26 do fEqX[i] = "" end
        fEqD[1] = "Orgrimmar"; fEqD[5] = "50000"; fEqD[7] = "open"; fEqD[10] = "H"; fEqD[26] = eqOrd
        fEqX[1] = "Orgrimmar"; fEqX[26] = eqOrd
        wb.HandleMessage("D~1~" .. table.concat(fEqD, "~"), "CHANNEL", "Tie Lock", "WuberRideH")
        assert(#OS.AdapterHost.GetDrivers("Orgrimmar", true, 0) == 1, "Initial D at eqOrd must register")
        wb.HandleMessage("X~1~" .. table.concat(fEqX, "~"), "CHANNEL", "Tie Lock", "WuberRideH")
        assert(#OS.AdapterHost.GetDrivers("Orgrimmar", true, 0) == 0, "X at equal f[26] ord must remove driver")
        wb.HandleMessage("D~1~" .. table.concat(fEqD, "~"), "CHANNEL", "Tie Lock", "WuberRideH")
        assert(#OS.AdapterHost.GetDrivers("Orgrimmar", true, 0) == 0, "Stale D at equal f[26] ord must NOT resurrect driver after X")

        -- Outbound channel Q includes 4-char cold-ask token in f[8] (p[10])
        OS.ChannelOutbox.Reset()
        MockState.sentAddon = {}
        wb:Ping()
        local qMsg = nil
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].chatType == "CHANNEL" and MockState.sentAddon[i].msg:sub(1, 4) == "Q~1~" then
            qMsg = MockState.sentAddon[i].msg
          end
        end
        assert(qMsg ~= nil, "Bridge:Ping must emit channel Q~1~")
        local qp = OS.Split(qMsg, "~")
        assert(qp[9] == OS.VERSION and type(qp[10]) == "string" and qp[10]:match("^[A-Za-z][A-Za-z][A-Za-z][A-Za-z]$") ~= nil,
          "Channel Q must include OS.VERSION in f[7] and 4-char cold-ask token in f[8], got " .. tostring(qMsg))

        MockState.sentAddon = {}
        wb.HandleMessage("Q~1~", "WHISPER", "WubRider")
        local gotWhisD = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].chatType == "WHISPER" and MockState.sentAddon[i].msg:sub(1, 4) == "D~1~" then gotWhisD = true end
        end
        assert(gotWhisD, "WuberBridge must reply with whispered D on incoming whispered Q")

        -- 8. ReachabilityStatus & cross-shift reset
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        assert(OS.Driver.lastRiderAskAt == 0, "Open must reset lastRiderAskAt")
        OS.Driver.Open("Orgrimmar", 5000, 3, "")
        local rsLow = OS.Driver.ReachabilityStatus()
        assert(rsLow.level == "bad" and rsLow.summary == "Price < 1g", "Price < 1g must flag bad")
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        wb.HandleMessage("D~1~Orgrimmar~1454~452~638~50000~summon~open~1~3~H~0.2.0~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Test Warlock", "WuberRideH")
        wb.HandleMessage("D~1~Everlook~1452~610~380~50000~summon~open~1~3~H~0.2.0~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Peer Warlock", "WuberRideH")
        assert(OS.Driver.ReachabilityStatus().level == "ok", "Own echo + peer proof on active Wuber channel must turn Visible")

        -- 9. Driver: thanks macro 255B /uninvite preserved, underpay guard, inbound T~ silently ignored, EvaluateAutoPause resume
        OS.db.driver.thanksText = string.rep("A", 200)
        MockState.inGroup = true
        MockState.isLeader = true
        MockState.groupMembers = { { unit = "party1", name = "VeryLongName-Twisting Nether", connected = true } }
        OS.Driver.ScanRoster()
        OS.Driver.queue = { { id = "AbCdEf", rider = "VeryLongName", rawRider = "VeryLongName-Twisting Nether", key = "verylongname-twisting nether", adapterId = "native", price = 50000, stage = "paid", status = "accepted" } }
        local tPlan = OS.Driver.NextButtonPlan(nil)
        assert(#tPlan.macro <= 255 and tPlan.macro:find("/uninvite VeryLongName%-TwistingNether"), "Thanks macro must keep intact /uninvite <= 255B")
        OS.Driver.MarkDone("AbCdEf")
        MockState.prints = {}
        local natT = OS.AdapterHost.Get("native")
        local natDropT0, wubDropT0, errCountT0 = natT:Stats().dropped, wb:Stats().dropped, #__OS_TEST_ERRORS
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "T~1~AbCdEf~5", "WHISPER", "VeryLongName-Twisting Nether")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "T~1~AbCdEf~5", "WHISPER", "VeryLongName-Twisting Nether")
        OS.Emit("RIDE_EVENT", { kind = "T", id = "AbCdEf", from = "VeryLongName-Twisting Nether", stars = 5 })
        assert(#MockState.prints == 0 and #__OS_TEST_ERRORS == errCountT0, "Inbound T~1~AbCdEf~5 must be silently ignored with 0 prints and 0 errors")
        assert(natT:Stats().dropped == natDropT0 and wb:Stats().dropped == wubDropT0, "Valid inbound T~1~AbCdEf~5 must not increment dropped")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "T~1~~5", "WHISPER", "VeryLongName-Twisting Nether")
        assert(natT:Stats().dropped == natDropT0 + 1, "Malformed T~1~~5 with empty reqId must remain dropped")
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

        -- 10. Rider: pay-before-arrive non-regression, S~done retention, ratings removed, combat ThankAndLeave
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
        MockState.playerTradeMoney = 50000
        OS.FireWowEvent("TRADE_MONEY_CHANGED")
        OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
        assert(OS.Rider.active.stage == "paid")
        MockState.zone = "Orgrimmar"
        OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(OS.Rider.active.stage == "paid", "CheckArrival must never regress paid->arrived")
        OS.Emit("RIDE_EVENT", { kind = "S", id = rid, from = "Safe Driver", stage = "done" })
        assert(OS.Rider.active ~= nil and OS.Rider.active.stage == "done", "S~done must keep active ride until Finish")
        assert(OS.Rider.RateActive == nil and OS.AdapterHost.SendRating == nil, "RateActive and AdapterHost.SendRating must be nil")
        assert(OS.db.history.trips == nil and OS.db.history.ratings == nil, "Deleted DC-11 history.trips/ratings must stay nil")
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

        -- 1. QR-DYN-FREE paid supply curve (2g -> 1g50s -> 1g -> 50s -> 40s -> 30s -> 20s -> 10s floor, NEVER 0) + median cap
        local FS = OS.FairSort
        assert(FS.QuickRidePrice(0) == nil, "0 drivers -> nil")
        assert(FS.QuickRidePrice(1) == 20000 and FS.QuickRidePrice(2) == 20000, "1-2 -> 2g")
        assert(FS.QuickRidePrice(3) == 15000 and FS.QuickRidePrice(5) == 15000, "3-5 -> 1g 50s")
        assert(FS.QuickRidePrice(6) == 10000 and FS.QuickRidePrice(9) == 10000, "6-9 -> 1g")
        assert(FS.QuickRidePrice(10) == 5000 and FS.QuickRidePrice(11) == 5000, "10-11 -> 50s")
        assert(FS.QuickRidePrice(12) == 4000 and FS.QuickRidePrice(13) == 4000, "12-13 -> 40s")
        assert(FS.QuickRidePrice(14) == 3000 and FS.QuickRidePrice(15) == 3000, "14-15 -> 30s")
        assert(FS.QuickRidePrice(16) == 2000 and FS.QuickRidePrice(17) == 2000, "16-17 -> 20s")
        assert(FS.QuickRidePrice(18) == 1000 and FS.QuickRidePrice(25) == 1000, "18+ -> 10s paid floor (never 0)")
        assert(FS.QuickRidePrice(2, { 10000, 10000 }) == 10000, "Median cap: 2 drivers at 1g -> 1g")
        assert(FS.QuickRidePrice(4, { 40000, 40000, 40000, 40000 }) == 15000, "Median cap: 4 cartel drivers at 4g -> 1g50s supply cap")
        assert(FS.QuickRidePrice(5, { 1000, 20000, 20000, 20000, 20000 }) == 15000, "Median cap: 1 troll at 10s cannot crash 4x 2g pool")
        assert(FS.QuickRidePrice(2, { 10500, 12500 }) == 11000, "Even-count median 11500 rounds down to 10s step (11000)")

        -- SortLocations: 0c Free QR (availTier==1) sorts ahead of paid QR; 0c Ask normal (availTier>1) stays behind priced normal
        local sortedHubs = {
          { key = "paid_qr", name = "PaidQR", availTier = 1, displayPrice = 1000, freeCount = 1, openBookableCount = 1 },
          { key = "free_qr", name = "FreeQR", availTier = 1, displayPrice = 0, freeCount = 1, openBookableCount = 1 },
          { key = "ask_norm", name = "AskNorm", availTier = 2, displayPrice = 0, freeCount = 1, openBookableCount = 1 },
          { key = "paid_norm", name = "PaidNorm", availTier = 2, displayPrice = 50000, freeCount = 1, openBookableCount = 1 },
        }
        sortedHubs = FS.SortLocations(sortedHubs)
        assert(sortedHubs[1].key == "free_qr" and sortedHubs[2].key == "paid_qr", "SortLocations must sort 0c Free QR ahead of paid QR")
        assert(sortedHubs[3].key == "paid_norm" and sortedHubs[4].key == "ask_norm", "SortLocations must keep 0c Ask normal behind priced normal")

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
        na.HandleMessage("D~1~Orgrimmar~1454~452~638~40000~open~3~0~H~0.2.0~hi~~EU-PvE~1~WL:19", "CHANNEL", "Fake Alt", "OpenSummonH")
        na.HandleMessage("D~1~Orgrimmar~1454~452~638~40000~open~3~0~H~0.2.0~hi~~EU-PvE~1~WL:20", "CHANNEL", "Legit Lock", "OpenSummonH")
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
        assert(castBtn13._osAccent == "purple", "CastButton must flip back to purple immediately after Accept")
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
          na.HandleMessage("D~1~Orgrimmar~1454~452~638~30000~open~3~0~H~0.2.0~~~EU-PvE~1~WL:60", "CHANNEL", "OrgLock" .. i, "OpenSummonH")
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
          na.HandleMessage("D~1~Orgrimmar~1454~452~638~30000~open~3~0~H~0.2.0~~~EU-PvE~1~WL:60", "CHANNEL", "PoolLock" .. i, "OpenSummonH")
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

        -- ENG-01 + M17: P, pre-A S~invited, and pre-A PARTY_INVITE_REQUEST keep 6s QR failover armed; A, S~ingroup, and GROUP_ROSTER_UPDATE disarm timeout
        assert(OS.Rider.QuickRideLocation("orgrimmar", 10000) == true)
        local actP = OS.Rider.active
        OS.Emit("RIDE_EVENT", { kind = "P", id = actP.id, from = actP.driver, pos = 1, eta = 15 })
        MockState.time = MockState.time + 8.0
        OS.RunTickers()
        assert(OS.Rider.active ~= nil and OS.Rider.active.id ~= actP.id and OS.Rider.active.driverKey ~= actP.driverKey,
          "ENG-01: P event must keep 6s QR timeout armed and fail over to next candidate")
        OS.Rider.Cancel()

        assert(OS.Rider.QuickRideLocation("orgrimmar", 10000) == true)
        local actPreS = OS.Rider.active
        OS.Emit("RIDE_EVENT", { kind = "S", id = actPreS.id, from = actPreS.driver, stage = "invited" })
        assert(OS.Rider.active.status == "requested", "M17: pre-A S~invited must NOT promote status to accepted")
        MockState.time = MockState.time + 8.0
        OS.RunTickers()
        assert(OS.Rider.active ~= nil and OS.Rider.active.id ~= actPreS.id,
          "M17: pre-A S~invited must keep 6s QR failover timer armed")
        OS.Rider.Cancel()

        assert(OS.Rider.QuickRideLocation("orgrimmar", 10000) == true)
        local actS = OS.Rider.active
        OS.Emit("RIDE_EVENT", { kind = "A", id = actS.id, from = actS.driver, price = 10000, eta = 15 })
        OS.Emit("RIDE_EVENT", { kind = "S", id = actS.id, from = actS.driver, stage = "invited" })
        MockState.time = MockState.time + 8.0
        OS.RunTickers()
        assert(OS.Rider.active and OS.Rider.active.id == actS.id, "Verified A + S event must disarm 6s QR timeout")
        OS.Rider.Cancel()

        assert(OS.Rider.QuickRideLocation("orgrimmar", 10000) == true)
        local actInv = OS.Rider.active
        MockState.popups["PARTY_INVITE"] = {}
        OS.FireWowEvent("PARTY_INVITE_REQUEST", actInv.driver)
        assert(OS.Rider.active.status == "requested" and OS.Rider.active.stage == "invited",
          "M17: pre-A PARTY_INVITE_REQUEST must auto-accept popup without killing failover before group join/A")
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = actInv.driver, connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        assert(OS.Rider.active.status == "accepted" and OS.Rider.active.stage == "ingroup",
          "GROUP_ROSTER_UPDATE with driver in party must promote status to accepted")
        MockState.time = MockState.time + 8.0
        OS.RunTickers()
        assert(OS.Rider.active and OS.Rider.active.id == actInv.id, "GROUP_ROSTER_UPDATE must disarm 6s QR timeout")
        MockState.inGroup = false
        MockState.groupMembers = {}
        OS.Rider.Cancel()

        -- ENG-01 normal ride: P cancels 8s resendTimer and extends timeout to QUEUE_TIMEOUT (150s)
        assert(OS.Rider.BookDriver({ name = "NormP Lock", dest = "Orgrimmar", price = 10000, state = "open", adapterId = "native" }) == true)
        local normP = OS.Rider.active
        MockState.sentAddon = {}
        OS.Emit("RIDE_EVENT", { kind = "P", id = normP.id, from = normP.driver, pos = 1, eta = 20 })
        MockState.time = MockState.time + 9.0
        OS.RunTickers()
        local extraR = 0
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].msg:sub(1, 4) == "R~1~" then extraR = extraR + 1 end
        end
        assert(OS.Rider.active and OS.Rider.active.id == normP.id and OS.Rider.active.resent ~= true and extraR == 0,
          "ENG-01: P event on normal ride must cancel 8s resendTimer with 0 extra R~1~")
        MockState.time = MockState.time + 32.0
        OS.RunTickers()
        assert(OS.Rider.active and OS.Rider.active.id == normP.id,
          "ENG-01: P event on normal ride must extend timeout past 40s to 150s QUEUE_TIMEOUT")
        MockState.time = MockState.time + 110.0
        OS.RunTickers()
        assert(OS.Rider.active == nil, "ENG-01: P event on normal ride must expire after 150s QUEUE_TIMEOUT")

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

        -- 10. QR-DYN-FREE: Two-Pool Free Choice 1, Local 10m Cooldown, Driver Shift-Aware Guard, Overcharge Guard & "Free" UI
        assert(OS.FormatMoney(0, "Free") == "Free" and OS.FormatMoney(0) == "Ask", "FormatMoney zeroLabel contract mismatch")

        -- 10a. Driver shift-aware QR price anti-spoof guard
        OS.Driver.Open("Orgrimmar", 40000, 3, "")
        OS.Driver.SetAcceptQuickRides(true)
        MockState.sentAddon = {}
        OS.Emit("RIDE_REQUEST", { id = "QrSpfZ", rider = "Spoof Free", rawRider = "Spoof Free", adapterId = "native", dest = "Orgrimmar", price = 0, isQuickRide = true })
        assert(#OS.Driver.queue == 0 and MockState.sentAddon[#MockState.sentAddon] and MockState.sentAddon[#MockState.sentAddon].msg == "N~1~QrSpfZ~price", "Paid shift must reject spoofed 0c Free QR with N~price")
        MockState.sentAddon = {}
        OS.Emit("RIDE_REQUEST", { id = "QrSpfS", rider = "Spoof Step", rawRider = "Spoof Step", adapterId = "native", dest = "Orgrimmar", price = 1500, isQuickRide = true })
        assert(#OS.Driver.queue == 0 and MockState.sentAddon[#MockState.sentAddon] and MockState.sentAddon[#MockState.sentAddon].msg == "N~1~QrSpfS~price", "Paid shift must reject non-10s QR price with N~price")
        OS.Emit("RIDE_REQUEST", { id = "QrTenS", rider = "Valid Floor", rawRider = "Valid Floor", adapterId = "native", dest = "Orgrimmar", price = 1000, isQuickRide = true })
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].price == 1000, "Paid shift must accept 10s (1000c) QR floor")
        OS.Driver.MarkDone("QrTenS")

        -- Free shift (price==0): accepts 0c Free QR (renders "Free" on CastButton), rejects >0c with N~price
        OS.Driver.Open("Orgrimmar", 0, 3, "")
        OS.Driver.SetAcceptQuickRides(true)
        MockState.sentAddon = {}
        OS.Emit("RIDE_REQUEST", { id = "QrFrHi", rider = "Over Bid", rawRider = "Over Bid", adapterId = "native", dest = "Orgrimmar", price = 10000, isQuickRide = true })
        assert(#OS.Driver.queue == 0 and MockState.sentAddon[#MockState.sentAddon] and MockState.sentAddon[#MockState.sentAddon].msg == "N~1~QrFrHi~price", "Free shift must reject >0c QR with N~price")
        OS.Emit("RIDE_REQUEST", { id = "QrFrOk", rider = "Free Rider", rawRider = "Free Rider", adapterId = "native", dest = "Orgrimmar", price = 0, isQuickRide = true })
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].price == 0, "Free shift must accept 0c Free QR")
        local castBtnF = MockState.frames["OpenSummonCastButton"]
        assert(castBtnF.sub and castBtnF.sub:GetText():find("Free", 1, true) and not castBtnF.sub:GetText():find("Ask", 1, true), "Free QR CastButton subtext must show Free (not Ask): " .. tostring(castBtnF.sub and castBtnF.sub:GetText()))
        OS.Driver.MarkDone("QrFrOk")
        OS.Driver.Close()

        -- 10b. Two-pool hub (2 paid 2g + 1 Free 0c) -> Choice 1 Free, UI shows "Free", fail sets local 10m cooldown with 0 channel blame & no silent gold charge
        OS.AdapterHost.ClearSightings()
        OS.db.rider.freeCooldown = {}
        OS.db.rider.letDown = {}
        na.HandleMessage("D~1~Orgrimmar~1454~452~638~20000~open~3~0~H~0.2.6~~~EU-PvE~1~WL:60", "CHANNEL", "PaidQrA", "OpenSummonH")
        na.HandleMessage("D~1~Orgrimmar~1454~452~638~20000~open~3~0~H~0.2.6~~~EU-PvE~1~WL:60", "CHANNEL", "PaidQrB", "OpenSummonH")
        na.HandleMessage("D~1~Orgrimmar~1454~452~638~0~open~3~0~H~0.2.6~~~EU-PvE~1~WL:60", "CHANNEL", "FreeQrA", "OpenSummonH")
        local locsTwo = OS.Rider.GetQuickBookLocations({})
        assert(#locsTwo == 1 and locsTwo[1].qrAvailable == true and locsTwo[1].qrPrice == 0 and locsTwo[1].qrIsFree == true and locsTwo[1].paidQrPrice == 20000, "Two-pool hub must present Choice 1 Free QR with paidQrPrice=20000")
        assert(#locsTwo[1].qrDrivers == 1 and locsTwo[1].qrDrivers[1].name == "FreeQrA", "Free QR pool must route ONLY to Free driver")

        OS.MainWindow.ShowTab("ride")
        OS.MainWindow.selectedLocationKey = "orgrimmar"
        OS.MainWindow.SetRideMode("qb_list")
        local qbm13 = OS.QuickBookMenu
        assert(qbm13.rows[1].priceTxt:GetText():find("Free", 1, true) and not qbm13.rows[1].priceTxt:GetText():find("Ask", 1, true), "qb_list Free QR row must display Free")
        assert(OS.MainWindow.panels.ride.rideActionBtn.text:GetText():find("Free", 1, true), "Ride CTA must display Free for 0c Free QR")
        OS.MainWindow.SetRideMode("qb_map")
        assert(qbm13.pins[1].ptxt:GetText():find("Free", 1, true) and not qbm13.pins[1].ptxt:GetText():find("Ask", 1, true), "qb_map pin must display Free")
        assert(qbm13.strip.line1:GetText():find("Free", 1, true) and not qbm13.strip.line1:GetText():find("Ask", 1, true), "qb_map strip line1 must display Free")

        -- Rider books Free QR -> Free driver declines -> local 10m cooldown, ZERO channel msgs, NO silent failover to paid driver, Browse List unaffected
        assert(OS.Rider.QuickRideLocation("orgrimmar", 0) == true)
        assert(OS.Rider.active and OS.Rider.active.driver == "FreeQrA" and OS.Rider.active.price == 0 and OS.Rider.active.isQuickRide == true)
        local freeReqId = OS.Rider.active.id
        MockState.sentAddon = {}
        MockState.sentChat = {}
        OS.Emit("RIDE_EVENT", { kind = "N", id = freeReqId, from = "FreeQrA", reason = "busy" })
        assert(OS.Rider.active == nil, "Failed Free QR must NOT silently book paid driver")
        assert(#MockState.sentChat == 0, "Local Free QR cooldown must emit ZERO chat blame messages")
        for i = 1, #MockState.sentAddon do
          assert(MockState.sentAddon[i].chatType ~= "CHANNEL", "Local Free QR cooldown must emit ZERO channel blame messages")
        end
        assert(type(OS.db.rider.freeCooldown["freeqra"]) == "number" and OS.db.rider.freeCooldown["freeqra"] > OS.Epoch(), "Failed Free QR must set local 10m freeCooldown")
        local locsPaid = OS.Rider.GetQuickBookLocations({})
        assert(locsPaid[1].qrIsFree == false and locsPaid[1].qrPrice == 20000, "After Free cooldown hub must switch to paid QR price (20000)")
        local browseList = OS.AdapterHost.GetDrivers("Orgrimmar", false)
        local foundFreeInBrowse = false
        for i = 1, #browseList do if browseList[i].key == "freeqra" then foundFreeInBrowse = true; break end end
        assert(foundFreeInBrowse, "Cooled-down Free driver MUST remain visible in Browse List")

        -- Cooldown expiry restores Free QR Choice 1 automatically
        MockState.epoch = MockState.epoch + 605
        local locsRestored = OS.Rider.GetQuickBookLocations({})
        assert(locsRestored[1].qrIsFree == true and locsRestored[1].qrPrice == 0, "Free driver must reappear in Choice 1 after 10m cooldown expires")

        -- 10c. Rider Free QR overcharge guard (rejects A > 0 on Free QR; normal 0="Ask" still accepts quote) + arrival skips Trade -> Step 5
        assert(OS.Rider.QuickRideLocation("orgrimmar", 0) == true)
        local ovId = OS.Rider.active.id
        OS.Emit("RIDE_EVENT", { kind = "A", id = ovId, from = "FreeQrA", price = 20000, eta = 10 })
        assert(OS.Rider.active == nil, "Rider must reject A with price > 0 on 0c Free QR")
        OS.db.rider.freeCooldown = {}
        OS.Emit("DRIVERS_CHANGED")

        assert(OS.Rider.BookDriver({ name = "Ask Normal", dest = "Orgrimmar", price = 0, state = "open", adapterId = "native" }) == true)
        local askId = OS.Rider.active.id
        OS.Emit("RIDE_EVENT", { kind = "A", id = askId, from = "Ask Normal", price = 50000, eta = 10 })
        assert(OS.Rider.active ~= nil and OS.Rider.active.price == 50000, "Normal 0=Ask ride must still accept driver price quote")
        OS.Rider.Cancel()

        -- Free QR arrival skips Trade straight to Step 5 and clears freeCooldown
        MockState.zone = "Mulgore"
        assert(OS.Rider.QuickRideLocation("orgrimmar", 0) == true)
        OS.db.rider.freeCooldown["freeqra"] = OS.Epoch() + 600
        OS.FireWowEvent("CONFIRM_SUMMON")
        OS.Rider.AcceptPendingSummon()
        MockState.zone = "Orgrimmar"
        OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(OS.Rider.active.stage == "arrived" and OS.Rider.NextButtonPlan().kind == "thanks", "Free QR arrival must skip Trade straight to thanks/Step 5")
        assert(OS.StepBar.RiderStep(OS.Rider.active) == 5, "Free QR arrival must map to Step 5")
        assert(OS.db.rider.freeCooldown["freeqra"] == nil, "Free QR arrival must clear freeCooldown entry")
        OS.Rider.EndRide()
        OS.MainWindow.frame:Hide()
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
        assert(dr.rows[1].btn1.text:GetText() == "Invite" and dr.rows[1].btn2.text:GetText() == "Whisper" and dr.rows[1].btn3.text:GetText() == "Decline")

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

        -- 9. Stop Service hides Mini HUD, Queue Drawer, and CastButton
        mh.stopBtn._scripts["OnClick"](mh.stopBtn)
        assert(OS.Driver.state == "closed" and OS.MainWindow.forceMiniHud == nil)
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
          servers = { [4454] = "EU-PvE" },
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

        -- W~ bounty RX validation (cross-faction dropped, valid same-faction & cancel counted in rx) & TX
        local wDrop0, wRx0 = wb:Stats().dropped, wb:Stats().rx
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "W~1~Everlook~20000~A~25", "CHANNEL", "Ally Rider")
        assert(wb:Stats().dropped == wDrop0 + 1, "Cross-faction W~ bounty must increment dropped")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "W~1~Everlook~20000~H~25", "CHANNEL", "Bounty Rider")
        assert(wb:Stats().rx > wRx0 and wb:Stats().dropped == wDrop0 + 1, "Valid same-faction W~ bounty must be accepted")
        local wRx1 = wb:Stats().rx
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "W~1~Everlook~0~H~1", "WHISPER", "Bounty Rider")
        assert(wb:Stats().rx > wRx1 and wb:Stats().dropped == wDrop0 + 1, "Valid W~ cancel (copper=0) must be accepted")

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
      checkAndReleaseStates("15a");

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
        -- Single whisper f[27] must NOT hijack unlocked client (ENV-B1 quorum >= 3); 3 distinct whispers hop cleanly
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(f, "~"), "WHISPER", "Voice Driver 1")
        assert(wb.ActiveChannelName() == "WuberRideH" and wb.ReachFacts().locked == false, "Single whisper f[27] must NOT hop")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(f, "~"), "WHISPER", "Voice Driver 2")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(f, "~"), "WHISPER", "Voice Driver 3")
        assert(wb.ActiveChannelName() == "WuberRouteH" and wb.ReachFacts().locked == false, "Quorum 3 f[27]=6 must hop to WuberRouteH without locking before channel peer traffic")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Route Peer", nil, nil, nil, "WuberRouteH")
        assert(wb.ReachFacts().locked == false, "Lone channel Q must NOT lock hopped slot")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Route Peer 2", nil, nil, nil, "WuberRouteH")
        assert(wb.ActiveChannelName() == "WuberRouteH" and wb.ReachFacts().locked == true, "2 distinct channel peers on WuberRouteH must lock the hopped slot")
      `,
        "15b Wuber f[27] slot hop"
      );
      checkAndReleaseStates("15b");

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
        assert(QBM.LoadOfficialMap() == false and QBM.officialMapLoaded == false and QBM.usingOfficialMap == nil, "Must fall back to native rockBg when art layers unavailable")
        assert(QBM.fallbackMapTex:IsShown(), "Fallback texture must show when art layers missing")

        MockState.mapArtLayers = {
          [947] = { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } },
        }
        MockState.mapArtTextures = {
          [947] = { 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112 },
        }
        assert(QBM.LoadOfficialMap() == true and QBM.officialMapLoaded == true, "Must load official 947 art tiles")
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

        -- Disable all 4 networks -> red "!" error badge + modal Fix button
        OS.AdapterHost.SetEnabled("native", false)
        OS.AdapterHost.SetEnabled("wuber", false)
        OS.AdapterHost.SetEnabled("wyft", false)
        OS.AdapterHost.SetEnabled("sumunion", false)
        OS.MainWindow.RefreshConnectionBadge()
        assert(connBtn.text:GetText() == "!", "Disabled nets must show red '!' badge")
        OS.MainWindow.ToggleReachModal()
        local modal = OS.MainWindow.reachModal
        assert(modal ~= nil and modal:IsShown() and modal.rows[1].fixBtn:IsShown(), "Reach modal must show per-row Fix button")
        assert(OS.AdapterHost.RunFix({ kind = "enable_nets", target = "all" }) == true)
        assert(OS.AdapterHost.IsEnabled("native") and OS.AdapterHost.IsEnabled("wuber") and OS.AdapterHost.IsEnabled("wyft") and OS.AdapterHost.IsEnabled("sumunion"), "RunFix enable_nets must enable all 4 adapters")

        -- Leave Wuber channel -> join fix; low driver price -> price1g fix
        local wId = MockState.channels["WuberRideH"]
        MockState.channels["WuberRideH"] = nil
        if wId then MockState.channelById[wId] = nil end
        assert(OS.AdapterHost.RunFix({ kind = "join", target = "WuberRideH" }) == true)
        assert(MockState.channels["WuberRideH"] ~= nil, "RunFix join must join WuberRideH")
        OS.Driver.Open("Orgrimmar", 5000, 3, "")
        local hLow = OS.AdapterHost.ConnectionHealth()
        assert(hLow.level == "error" and hLow.primaryFix.kind == "price1g", "Low price must surface price1g fix")
        assert(OS.AdapterHost.RunFix(hLow.primaryFix) == true and OS.Driver.GetShift().price == 10000, "RunFix price1g must raise price to 1g")
        OS.Driver.Close()

        -- Peer Wuber + Wyft beacons lock both channels + add driver sighting -> green "OK" badge
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~Orgrimmar~1454~452~638~50000~summon~open~1~3~H~2.9.31~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Live Peer")
        local yId15 = MockState.channels["WyftRideH"]
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~Orgrimmar~1454~452~638~50000~summon~open~1~3~H~1.0.10~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Live Wyft Peer", "", "", yId15, tostring(yId15) .. ". WyftRideH")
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
        assert(p1.glow ~= nil and p1.drop ~= nil and p1.priceShadow ~= nil, "Teardrop pin, price pill & glow halo must exist")
        p1._scripts["OnEnter"](p1)
        assert(p1._hoverGoal == 1, "Pin hover OnEnter must animate glow")
        p1._scripts["OnUpdate"](p1, 0.2)
        assert(p1._hoverLevel == 1 and p1.icon:GetWidth() == 26, "Pin icon must stay fixed at 26px on hover (zero resize artifacts)")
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
        assert(p1:GetFrameLevel() >= 2600, "Teardrop pin frame level must stay above WoW icons (>=2600)")
        OpenMapAPI = nil
        -- Inline World Map Pin Popover (Quick Ride & Normal + Request Summon + Browse)
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Qr Pin Lock", dest = "Orgrimmar", mapID = 1454, x = 0.5, y = 0.4, price = 40000, state = "open", seats = 2, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        OS.WorldMapPins.Refresh()
        if OS.MainWindow.frame then OS.MainWindow.frame:Hide() end
        local qp1 = OS.WorldMapPins.pins[1]
        qp1._scripts["OnClick"](qp1)
        local pop = OS.WorldMapPins.popover
        assert(OS.UITheme.ASSETS.logo64 and OS.UITheme.ASSETS.pin_drop, "Theme.ASSETS must register logo64 & pin_drop")
        assert(pop ~= nil and pop:IsShown() and not OS.MainWindow.frame:IsShown(), "Pin click must open inline popover without hijacking MainWindow")
        assert(pop._osChrome ~= nil and pop.topAccent == nil, "Popover must use chrome with no flat topAccent")
        assert(pop._osChrome._accent == "gold" and pop.reqBtn._osAccent == "gold", "Quick Ride pin must switch popover chrome and summon button to gold accent")
        assert(pop.offer.isQuick == true and pop.reqBtn.text:GetText() == "Request Summon", "Quick Ride pin must show Golden Request Summon popover")
        local function assertNoLvl20Leak(txt, where)
          local s = tostring(txt or "")
          local lo = s:lower()
          assert(not s:find("20%+") and not lo:find("lvl 20", 1, true) and not lo:find("level 20", 1, true) and not s:find("%f[%a]WL%f[%A]") and not lo:find("golden", 1, true), "Foreground lvl 20+/WL/Golden leak in " .. where .. ": " .. s)
        end
        assertNoLvl20Leak(pop.badgeTxt:GetText(), "WorldMapPopover.badgeTxt")
        assertNoLvl20Leak(pop.reqBtn.sub and pop.reqBtn.sub:GetText(), "WorldMapPopover.reqBtn.sub")
        assert(pop.reqBtn._osGlowReady == true and pop.reqBtn._osAttention == false, "Popover Request Summon must have hover cue only (not pre-highlighted)")
        -- Check QuickBook strip, Ride plan subtext, and ineligible Drive/MiniHud button labels
        OS.MainWindow.selectedLocationKey = "orgrimmar"
        OS.MainWindow.SetRideMode("qb_map")
        assertNoLvl20Leak(QBM.strip.line2:GetText(), "QBM.strip.line2 (single)")
        assertNoLvl20Leak(OS.MainWindow.lastRidePlan and OS.MainWindow.lastRidePlan.sub, "MainWindow.lastRidePlan.sub")
        OS.AdapterHost.ReportDriver("native", { name = "Cluster Lock", dest = "Ratchet", mapID = 1413, x = 0.63, y = 0.37, price = 40000, state = "open", seats = 2, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        QBM.Refresh("qb_map", "", true)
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
        assert(pop._osChrome._accent == "purple" and pop.reqBtn._osAccent == "purple", "Normal pin must switch popover chrome and summon button to purple accent")
        pop.reqBtn._scripts["OnClick"](pop.reqBtn)
        assert(not pop:IsShown() and OS.Rider.active ~= nil and OS.Rider.active.isQuickRide == false and OS.MainWindow.riderHud:IsShown())
        OS.Rider.Cancel()
        OS.WorldMapPins.HideAll()
        WorldMapFrame = nil

        -- 8. Native Classic WoW StepBar, continent tag removal & OpenSummonRiderHud flow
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
        assert(rh.actionBtn ~= nil and rh.actionBtn._osAttention == false, "Waiting RiderHud CTA must NOT pulse attention")
        assert(rh.stepBar.classicTrackBg ~= nil and rh.stepBar.trackMid ~= nil and rh.stepBar.trackTip ~= nil)
        assert(rh.stepBar.currentStep == 1 and rh.cancelBtn:IsShown() and rh.stepBar.nodes[1].label:GetText() == "Requested")
        assert(rh.stepBar.nodes[1]:GetWidth() == 34 and rh.stepBar.nodes[2]:GetWidth() == 28, "Active node must be pillSize+6 (34/28)")
        assert(rh.stepBar.nodes[1].ring ~= nil and rh.stepBar.nodes[1].ring._texture == OS.UITheme.WOW.goldRing, "Classic StepBar nodes must use GoldRing")

        rh.stepBar:SetState(3, OS.StepBar.RIDER_LABELS, "purple", nil)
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
        rh.actionBtn._scripts["OnClick"](rh.actionBtn)
        assert(OS.Rider.active == nil and not rh:IsShown() and rh.actionBtn._osAttention == false, "Clicking Finish on RiderHud must clear ride, attention & hide HUD")

        -- 9. Native Classic WoW Choice cards & Ride/QuickBook scrollbars
        local ccBtns = { rp.chooseWrap.btns.list, rp.chooseWrap.btns.map, rp.chooseWrap.btns.quick }
        local ccSizes = { { 396, 90 }, { 396, 90 }, { 464, 126 } }
        for i = 1, #ccBtns do
          local cb = ccBtns[i]
          assert(cb:GetWidth() == ccSizes[i][1] and cb:GetHeight() == ccSizes[i][2] and cb._osClassicCard ~= nil, "Classic choice card #" .. i .. " size/frame mismatch")
          assert(cb._osGlowReady == true and cb._scripts["OnEnter"] ~= nil and cb._hooks["OnEnter"] ~= nil and cb._hooks["OnMouseDown"] ~= nil and cb._hooks["OnMouseUp"] ~= nil and cb._hooks["OnLeave"] ~= nil,
            "Classic choice card #" .. i .. " must keep AttachTip and button hooks")
        end
        assert(rp.chooseWrap.btns.quick:GetWidth() > rp.chooseWrap.btns.list:GetWidth() and rp.chooseWrap.btns.quick:GetHeight() > rp.chooseWrap.btns.list:GetHeight(),
          "Quick Ride hero card must be bigger than List and Map")
        rp.chooseWrap.btns.quick._scripts["OnClick"](rp.chooseWrap.btns.quick)
        assert(OS.MainWindow.rideMode == "qb_list", "Clicking Quick Ride card must switch to qb_list")

        assert(rp.pingBtn._osPressReady == true and rp.pingBtn._hooks["OnMouseDown"] ~= nil, "Regular buttons must have click press feedback")
        local castBtn = MockState.frames["OpenSummonCastButton"]
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        assert(castBtn._osAttention == false, "Idle CastButton must NOT pulse attention")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~AttnRd~Orgrimmar~50000~0~0~0.2.0", "WHISPER", "Attn Rider")
        assert(castBtn._osAttention == true, "Queued/invited rider must trigger CastButton attention cue")
        MockState.combat = true
        OS.FireWowEvent("PLAYER_REGEN_DISABLED")
        assert(castBtn._osAttention == false, "Combat lock must stop CastButton attention cue")
        MockState.combat = false
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        OS.Driver.Close()
        assert(castBtn._osAttention == false, "Closing shift must clear CastButton attention cue")

        local ctas = { rp.rideActionBtn, OS.MainWindow.panels.drive.startServiceBtn, castBtn, rh.actionBtn }
        for i = 1, #ctas do
          local b = ctas[i]
          assert(b._osGlowReady == true and b._scripts["OnEnter"] ~= nil and b._hooks["OnEnter"] ~= nil and b._hooks["OnMouseDown"] ~= nil and b._hooks["OnMouseUp"] ~= nil and b._hooks["OnLeave"] ~= nil,
            "CTA #" .. i .. " must keep both AttachTip and button hooks")
        end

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

        assert(QBM.InvalidateCache == nil, "Deleted UI-m7b QBM.InvalidateCache must stay nil")
        local wposCalls = 0
        MockState.worldPosFn = function() wposCalls = wposCalls + 1; return 1, { x = 100, y = 200 } end
        local px1, py1 = QBM.ProjectToCroppedAzeroth(1454, 0.511, 0.722)
        local px2, py2 = QBM.ProjectToCroppedAzeroth(1454, 0.511, 0.722)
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
        OS.AdapterHost.ClearSightings()
      `,
        "15c Ride Bounty, Official 947 Map, ConnectionHealth/RunFix, Test Mode & StepBar"
      );
      checkAndReleaseStates("15c");

      // 15d. Wave 2 Regressions (T-07: cross-faction known drivers, async JoinChan, Places.Current, QuickBookLocation, overcharge A, ConfirmSummon hook, portal interrupt, E11, E18, P4, P8, D2.2b, D7.2b, UI safety)
      const L4 = createLuaState();
      runLua(
        L4,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        OS.MainWindow.Create()
        local wb = OS.AdapterHost.Get("wuber")
        local na = OS.AdapterHost.Get("native")

        -- 1. Cross-faction wuberKnownDrivers isolation (B-39 / Pony #1)
        OS.db.stats.wuberKnownDrivers = {
          ["ally lock"] = { name = "Ally Lock", faction = "A", ts = OS.Epoch() },
          ["horde lock"] = { name = "Horde Lock", faction = "H", ts = OS.Epoch() },
        }
        MockState.sentAddon = {}
        wb:WhisperDiscoveryRound(true)
        MockState.time = MockState.time + 2
        OS.RunTickers()
        OS.ChannelOutbox.Drain()
        local sawHordeQ, sawAllyQ = false, false
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "WUBER" and m.chatType == "WHISPER" and m.msg:sub(1, 4) == "Q~1~" then
            if m.target == "Horde Lock" then sawHordeQ = true end
            if m.target == "Ally Lock" then sawAllyQ = true end
          end
        end
        assert(sawHordeQ and not sawAllyQ, "B-39: wuberKnownDrivers must whisper same-faction only")

        -- 2. Places.Current() unlisted subzone prefers zone over unlisted subzone (B-05 / Pony #3)
        local pz, ps = MockState.zone, MockState.subZone
        MockState.zone = "Silverpine Forest"; MockState.subZone = "Pyrewood Village"
        local curDisp = OS.Places.Current()
        assert(curDisp == "Silverpine Forest", "B-05: Unlisted subzone must prefer zone, got " .. tostring(curDisp))
        MockState.zone = ""; MockState.subZone = "Pyrewood Village"
        assert(OS.Places.Current() == "Pyrewood Village", "B-05: Empty zone must fall back to subZone")
        MockState.zone, MockState.subZone = pz, ps

        -- 3. QuickBookLocation queue==0 priority & maxAcceptedPrice Ask exclusion (B-28 / Pony #9,#10)
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Queued Cheap", dest = "Orgrimmar", price = 10000, queue = 2, seats = 2, state = "open", faction = "H" })
        OS.AdapterHost.ReportDriver("native", { name = "Free Queue", dest = "Orgrimmar", price = 20000, queue = 0, seats = 2, state = "open", faction = "H" })
        local okQbl = OS.Rider.QuickBookLocation("orgrimmar")
        assert(okQbl and OS.Rider.active and OS.Rider.active.driver == "Free Queue", "B-28: QuickBookLocation must prefer queue==0 over queue>0")
        OS.Rider.Cancel()

        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Paid Lock", dest = "Orgrimmar", price = 20000, queue = 0, seats = 2, state = "open", faction = "H" })
        OS.AdapterHost.ReportDriver("native", { name = "Ask Lock", dest = "Orgrimmar", price = 0, queue = 0, seats = 2, state = "open", faction = "H" })
        assert(OS.Rider.QuickBookLocation("orgrimmar") == true and OS.Rider.active.driver == "Paid Lock")
        local paidId = OS.Rider.active.id
        OS.Emit("RIDE_EVENT", { kind = "N", id = paidId, from = "Paid Lock", reason = "busy" })
        assert(OS.Rider.active == nil, "B-28: maxAcceptedPrice > 0 failover must NOT book price==0 Ask driver")

        -- 4. Overcharge A clears pending invite & hides PARTY_INVITE popup (B-28 / Pony #14)
        assert(OS.Rider.BookDriver({ name = "Overcharge Lock", dest = "Orgrimmar", price = 20000, state = "open", adapterId = "native" }) == true)
        local ovAId = OS.Rider.active.id
        OS.db.rider.autoAcceptInvite = false
        MockState.popups["PARTY_INVITE"] = {}
        MockState.hiddenPopups = {}
        OS.FireWowEvent("PARTY_INVITE_REQUEST", "Overcharge Lock")
        assert(OS.Rider.pendingInviteFrom == "Overcharge Lock")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "A~1~" .. ovAId .. "~50000~10", "WHISPER", "Overcharge Lock")
        local hidInv = false
        for i = 1, #MockState.hiddenPopups do if MockState.hiddenPopups[i] == "PARTY_INVITE" then hidInv = true end end
        assert(OS.Rider.active == nil and OS.Rider.pendingInviteFrom == nil and hidInv, "B-28: Overcharge A must clear pending state and hide PARTY_INVITE")
        OS.db.rider.autoAcceptInvite = true

        -- 5. Native C_SummonInfo.ConfirmSummon hook triggers summon_accepted + Y + arrival (B-24 / RID-H1)
        MockState.zone = "Mulgore"; MockState.subZone = ""
        assert(OS.Rider.BookDriver({ name = "Hook Lock", dest = "Orgrimmar", price = 20000, state = "open", adapterId = "native" }) == true)
        local hkId = OS.Rider.active.id
        OS.FireWowEvent("CONFIRM_SUMMON")
        assert(OS.Rider.pendingSummon == true)
        MockState.sentAddon = {}
        C_SummonInfo.ConfirmSummon()
        local sawHookY = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].msg == ("Y~1~" .. hkId) then sawHookY = true end
        end
        assert(OS.Rider.pendingSummon == false and OS.Rider.active.stage == "summon_accepted" and sawHookY, "B-24: Native ConfirmSummon hook must advance to summon_accepted and send Y")
        MockState.zone = "Orgrimmar"
        OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(OS.Rider.active.stage == "arrived", "B-24: Arrival after native ConfirmSummon hook must reach arrived")
        OS.Rider.Cancel()

        -- 6. UNIT_SPELLCAST_INTERRUPTED reverts portal->joined while CHANNEL_STOP preserves portal & re-castable plan (B-13 / DRV-H2)
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~PrtInt~Orgrimmar~50000~~0.2.6~", "WHISPER", "Port Rider")
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Port Rider", connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        OS.Driver.OnSummonClicked("PrtInt")
        OS.FireWowEvent("UNIT_SPELLCAST_START", "player", "Ritual of Summoning", 698)
        OS.FireWowEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "portal")
        assert(OS.Driver.NextButtonPlan(OS.MainWindow.BuildSummonMacro).mode == "summon", "B-13: Portal stage must remain re-castable")
        OS.FireWowEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "joined", "B-13: UNIT_SPELLCAST_INTERRUPTED must revert portal to joined")
        MockState.time = MockState.time + 1
        OS.Driver.OnSummonClicked("PrtInt")
        OS.FireWowEvent("UNIT_SPELLCAST_START", "player", "Ritual of Summoning", 698)
        OS.FireWowEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "portal")
        OS.FireWowEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "portal", "DRV-H2 guardrail: CHANNEL_STOP must NOT revert portal")
        MockState.inGroup = false; MockState.groupMembers = {}
        OS.Driver.Close()

        -- 7. E11: Combat CloseShift emits exactly 1 WUBER X and 0 D on combat exit (B-09)
        OS.ChannelOutbox.Reset()
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        OS.ChannelOutbox.Reset()
        MockState.sentAddon = {}
        MockState.combat = true
        OS.Driver.Close()
        assert(#MockState.sentAddon == 0, "E11: Combat Close must hold all sends while restricted")
        MockState.combat = false
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        MockState.time = MockState.time + 2
        OS.RunTickers()
        local wubX, wyfX, wubD = 0, 0, 0
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "WUBER" and m.msg:sub(1, 4) == "X~1~" then
            if m.target == MockState.channels["WuberRideH"] then wubX = wubX + 1
            elseif m.target == MockState.channels["WyftRideH"] then wyfX = wyfX + 1 end
          end
          if m.prefix == "WUBER" and m.msg:sub(1, 4) == "D~1~" then wubD = wubD + 1 end
        end
        assert(wubX == 1 and wyfX == 1 and wubD == 0, "E11: Combat close must emit 1 Wuber X, 1 Wyft X, and 0 D, got wubX=" .. wubX .. " wyfX=" .. wyfX .. " D=" .. wubD)

        -- 8. E18: Mid-pool dropout promotes 6th candidate so all 5 live drivers are tried (B-28)
        OS.AdapterHost.ClearSightings()
        for i = 1, 6 do
          na.HandleMessage("D~1~Orgrimmar~1454~452~638~30000~open~3~0~H~0.2.6~~~EU-PvE~1~WL:60", "CHANNEL", "E18Lock" .. i, "OpenSummonH")
        end
        assert(OS.Rider.QuickRideLocation("orgrimmar", 10000) == true)
        local seenE18 = { [OS.Rider.active.driverKey] = true }
        local countE18 = 1
        local dropName = (OS.Rider.active.driver == "E18Lock1") and "E18Lock2" or "E18Lock1"
        OS.AdapterHost.RemoveDriver("native", dropName)
        for _ = 1, 6 do
          if not OS.Rider.active then break end
          local curId, curDrv = OS.Rider.active.id, OS.Rider.active.driver
          OS.Emit("RIDE_EVENT", { kind = "N", id = curId, from = curDrv, reason = "busy" })
          if OS.Rider.active and not seenE18[OS.Rider.active.driverKey] then
            seenE18[OS.Rider.active.driverKey] = true
            countE18 = countE18 + 1
          end
        end
        assert(countE18 == 5 and OS.Rider.active == nil, "E18: Mid-pool dropout must still attempt all 5 live drivers, got " .. countE18)

        -- 9. P8: Channel Q must NOT bump Driver.lastRiderAskAt; Whisper Q MUST (B-41)
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        assert(OS.Driver.lastRiderAskAt == 0)
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Chan Rider", nil, nil, nil, "WuberRideH")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "Q~1~", "CHANNEL", "Chan Rider2", nil, nil, nil, "OpenSummonH")
        assert(OS.Driver.lastRiderAskAt == 0, "P8: CHANNEL Q must NEVER bump lastRiderAskAt")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~", "WHISPER", "Whisp Rider")
        assert(OS.Driver.lastRiderAskAt > 0, "P8: WHISPER Q must bump lastRiderAskAt")

        -- 10. D2.2b: Combat-restricted automatic decline deferred and flushed on PLAYER_REGEN_ENABLED (B-21)
        OS.db.driver.holdInCombat = true
        OS.Driver.SetAcceptQuickRides(true)
        MockState.sentAddon = {}
        MockState.combat = true
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~DropCb~Orgrimmar~20000~~0.2.6~qr", "WHISPER", "Combat Rider")
        assert(#OS.Driver.queue == 0 and #MockState.sentAddon == 0, "D2.2b: Must not send addon whisper during restricted combat")
        MockState.combat = false
        OS.FireWowEvent("PLAYER_REGEN_ENABLED")
        local sawDeferredN = false
        for i = 1, #MockState.sentAddon do
          if MockState.sentAddon[i].prefix == "OPENSUM" and MockState.sentAddon[i].msg == "N~1~DropCb~busy" then sawDeferredN = true end
        end
        assert(sawDeferredN, "D2.2b: Deferred combat decline must flush on PLAYER_REGEN_ENABLED")
        OS.db.driver.holdInCombat = false
        OS.Driver.Close()

        -- 11. UnitAffectingCombat (B-01), AddOnMessageLockdown (B-03), MinimapButton strata/clamp (B-60), SaveWindowPos & PositionQueueDrawer (B-49), _osAnimDriver (B-52), cascading OnHide (T-03/B-55)
        MockState.combat = false; MockState.affectingCombat = true
        assert(OS.InCombat() == true, "B-01: OS.InCombat must check UnitAffectingCombat")
        MockState.affectingCombat = nil

        MockState.sendAddonResult = 11
        local ok11, err11 = OS.SendAddonMsg("OPENSUM", "Q~1~", "CHANNEL", 7)
        assert(not ok11 and err11 == "restricted", "B-03: SendAddonMessageResult 11 must map to restricted")
        MockState.sendAddonResult = 0

        local mmBtn = MockState.frames["OpenSummonMinimapButton"]
        assert(mmBtn and mmBtn:GetFrameStrata() == "FULLSCREEN" and mmBtn._clamped == true, "B-60: MinimapButton must be FULLSCREEN and clamped")

        local mf = OS.MainWindow.frame
        mf:ClearAllPoints()
        mf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 120, -80)
        mf._scripts["OnDragStart"](mf)
        mf._scripts["OnDragStop"](mf)
        assert(OS.db.ui.point == "TOPLEFT" and OS.db.ui.x == 120 and OS.db.ui.y == -80, "B-49/T-03: SaveWindowPos must persist GetPoint(1)")

        local castBtn4 = MockState.frames["OpenSummonCastButton"]
        assert(castBtn4:GetScript("OnUpdate") == nil, "B-52: Protected CastButton must never mount OnUpdate")

        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~PosDrw~Orgrimmar~50000~~0.2.6~", "WHISPER", "Drawer Rider")
        local mh4 = OS.MainWindow.miniHud
        local dr4 = mh4.queueDrawer
        assert(dr4._clamped == true and mh4._clampInsets ~= nil, "B-49: QueueDrawer must be clamped and MiniHud must set clamp insets")
        mh4:ClearAllPoints()
        mh4:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 200, 10)
        mh4.grip._scripts["OnDragStart"](mh4.grip)
        mh4.grip._scripts["OnDragStop"](mh4.grip)
        assert(dr4:GetPoint(1) == "TOPLEFT", "B-49: PositionQueueDrawer must NOT flip left when left < 420, got " .. tostring(dr4:GetPoint(1)))
        mh4:ClearAllPoints()
        mh4:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 580, 10)
        mh4.grip._scripts["OnDragStart"](mh4.grip)
        mh4.grip._scripts["OnDragStop"](mh4.grip)
        assert(dr4:GetPoint(1) == "TOPRIGHT", "B-49: PositionQueueDrawer must flip left when left >= 420 near right edge, got " .. tostring(dr4:GetPoint(1)))
        OS.Driver.Close()

        -- Cascading OnHide + IsVisible (T-03 / B-55)
        OS.MainWindow.ShowTab("ride")
        OS.MainWindow.SetRideMode("qb_list")
        assert(OS.QuickBookMenu.listWrap:IsVisible() == true)
        OS.QuickBookMenu.hovering = true
        OS.MainWindow.frame:Hide()
        assert(OS.QuickBookMenu.listWrap:IsVisible() == false and OS.QuickBookMenu.hovering == false, "T-03/B-55: Hiding parent MainWindow must cascade OnHide and clear QBM.hovering")
      `,
        "15d Wave 2 core/engine/UI regressions"
      );
      checkAndReleaseStates("15d");

      // 15e. P4 ActiveChannelId + D7.2b instant NETWORKS_CHANGED + async JoinChan==0 non-loop & oldChan leave
      const L5 = createLuaState(`
        MockState.channels["WuberRouteH"] = 11
        MockState.channelById[11] = "WuberRouteH"
        WuberHelperData = {
          servers = { [4454] = "EU-PvE" },
          channels = {
            ["EU-PvE"] = {
              Horde = {
                live = { channel = "WuberRideH", made = 1735500000 },
              },
            },
          },
        }
      `);
      runLua(
        L5,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        local wb = OS.AdapterHost.Get("wuber")

        -- P4: ActiveChannelId checks joined activeChannelName FIRST even before channelLocked
        assert(wb.ActiveChannelName() == "WuberRideH", "P4: Fresher WuberHelperData must pick WuberRideH, got " .. tostring(wb.ActiveChannelName()))
        local p4Target = nil
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "WUBER" and m.chatType == "CHANNEL" and m.target ~= MockState.channels["WyftRideH"] and m.msg:sub(1, 4) == "Q~1~" then p4Target = m.target end
        end
        assert(p4Target == 8, "P4: WUBER Q must transmit on slot 1 WuberRideH (id=8), not higher-index WuberRouteH (11), got " .. tostring(p4Target))

        -- D7.2b: First own echo on Native emits NETWORKS_CHANGED immediately (B-42)
        local netChanged = 0
        OS.On("NETWORKS_CHANGED", function() netChanged = netChanged + 1 end)
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "Q~1~", "CHANNEL", "Test Warlock", nil, nil, nil, "OpenSummonH")
        assert(netChanged >= 1, "D7.2b: First Native own echo must emit NETWORKS_CHANGED immediately")

        -- Async JoinChan == 0 non-looping & oldChan leave on YOU_JOINED (B-34 / Pony #2,#8)
        MockState.channels["WuberRouteH"] = nil
        MockState.channelById[11] = nil
        function JoinTemporaryChannel(name)
          MockState.joinedAttempts[#MockState.joinedAttempts + 1] = name
        end
        function JoinChannelByName(name) JoinTemporaryChannel(name) end
        OS.AdapterHost.SetEnabled("wyft", false)
        MockState.joinedAttempts = {}
        local fHop = {}
        for i = 1, 35 do fHop[i] = "" end
        fHop[1] = "Orgrimmar"; fHop[5] = "50000"; fHop[7] = "open"; fHop[10] = "H"; fHop[11] = "2.9.31"; fHop[27] = "6"
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fHop, "~"), "WHISPER", "Voice Driver 1")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fHop, "~"), "WHISPER", "Voice Driver 2")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fHop, "~"), "WHISPER", "Voice Driver 3")
        assert(wb.NeedsManualJoin() == false, "B-34: Async cid==0 join must NOT immediately flag needsManualJoin")
        local att1 = #MockState.joinedAttempts
        assert(att1 >= 1, "B-34: f[27]=6 quorum must dispatch async join attempt for WuberRouteH")
        MockState.time = MockState.time + 2
        OS.RunTickers()
        assert(#MockState.joinedAttempts == att1, "B-34/Pony #2: Async cid==0 must NOT re-attempt join in tight loop")
        MockState.channels["WuberRouteH"] = 11
        MockState.channelById[11] = "WuberRouteH"
        OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "11. WuberRouteH", "", "", 0, 11, "WuberRouteH")
        assert(MockState.channels["WuberRideH"] == nil, "B-34/Pony #8: YOU_JOINED on new slot must leave previous WuberRideH")

        -- r3-pony-gate #8: separate no-YOU_JOINED async-timeout sub-check advancing +5s twice
        MockState.time = MockState.time + 5
        OS.RunTickers()
        local att2Before = #MockState.joinedAttempts
        fHop[27] = "7"
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fHop, "~"), "WHISPER", "Voice Driver 1")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fHop, "~"), "WHISPER", "Voice Driver 2")
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fHop, "~"), "WHISPER", "Voice Driver 3")
        local att2 = #MockState.joinedAttempts
        assert(att2 == att2Before + 1, "r3-pony-gate #8: f[27]=7 quorum must dispatch 1 async join attempt for WuberWheelH")
        MockState.time = MockState.time + 5
        OS.RunTickers()
        assert(#MockState.joinedAttempts == att2, "r3-pony-gate #8: First +5s past JOIN_GAP without YOU_JOINED must NOT re-attempt join")
        MockState.time = MockState.time + 5
        OS.RunTickers()
        assert(#MockState.joinedAttempts == att2, "r3-pony-gate #8: Second +5s without YOU_JOINED must NOT re-attempt join")
      `,
        "15e P4 ActiveChannelId, D7.2b NETWORKS_CHANGED & async JoinChan"
      );
      checkAndReleaseStates("15e");

      // 15f. Wave 3 & v0.3.2 Regressions (v0.3.2, default ruleset "", ERR_DECLINE_GROUP_S N~declined, manual leave C~, disabled GetChannelIdBySubstr, WuberBridge HandleSystemMessage with wuber disabled, RIDER_CHANGED QBM._cache clear via CheckArrival, UNIT_SPELLCAST_FAILED non-abort, WorldMapPopover backdrop/surface + ApplyWindowChrome fallback, GetChannelSlotStats, HideAddonChannel, CHANNEL_PASSWORD_REQUEST/CHAT_CHANNEL_PASSWORD, /w WTB summon -> R~ upgrade)
      const L6 = createLuaState();
      runLua(
        L6,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        OS.MainWindow.Create()

        -- 1. Version bump & default ruleset == ""
        assert(OS.VERSION == "0.4.3", "v0.4.3 OS.VERSION must be 0.4.3, got " .. tostring(OS.VERSION))
        assert(OS.DEFAULTS.driver.ruleset == "", "OS.DEFAULTS.driver.ruleset must default to empty string, got " .. tostring(OS.DEFAULTS.driver.ruleset))

        -- 2. ERR_DECLINE_GROUP_S sends N~declined and removes queue entry
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~DecGrp~Orgrimmar~50000~~0.3.0~", "WHISPER", "Decline Rider")
        assert(OS.Driver.OnInviteClicked("DecGrp") == true and OS.Driver.queue[1].stage == "invited")
        MockState.sentAddon = {}
        OS.FireWowEvent("CHAT_MSG_SYSTEM", "Decline Rider declines your group invitation.")
        local sawDeclinedN = false
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "OPENSUM" and m.chatType == "WHISPER" and m.target == "Decline Rider" and m.msg == "N~1~DecGrp~declined" then
            sawDeclinedN = true
          end
        end
        assert(#OS.Driver.queue == 0 and sawDeclinedN, "ERR_DECLINE_GROUP_S must dequeue rider and send N~1~DecGrp~declined")
        OS.Driver.Close()

        -- 3. Manual party leave sends C~ to driver
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Leave Lock", dest = "Orgrimmar", price = 20000, state = "open", seats = 3, faction = "H" })
        assert(OS.Rider.BookDriver(OS.AdapterHost.GetDrivers("Orgrimmar")[1]) == true)
        local lvId = OS.Rider.active.id
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Leave Lock", connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        assert(OS.Rider.active and OS.Rider.active.stage == "ingroup")
        MockState.sentAddon = {}
        MockState.inGroup = false
        MockState.groupMembers = {}
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        local sawLeaveC = false
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "OPENSUM" and m.chatType == "WHISPER" and m.target == "Leave Lock" and m.msg == ("C~1~" .. lvId) then
            sawLeaveC = true
          end
        end
        assert(OS.Rider.active == nil and sawLeaveC, "Manual party leave must clear active ride and send C~1~" .. tostring(lvId))

        -- 4. GetChannelIdBySubstr skips disabled channel across all lookup branches
        assert(OS.GetChannelIdBySubstr("services") == 4, "Enabled Services channel must resolve to id 4")
        MockState.disabledChannels["Services"] = true
        assert(OS.GetChannelIdBySubstr("services") == 0 and OS.GetChannelIdBySubstr("Services") == 0,
          "GetChannelIdBySubstr must skip disabled Services channel")
        MockState.disabledChannels["Services"] = nil

        -- 5. WuberBridge HandleSystemMessage removes native driver & emits DRIVER_UNREACHABLE when Wuber disabled
        OS.AdapterHost.SetEnabled("wuber", false)
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "Ghost Lock", dest = "Orgrimmar", price = 20000, state = "open", seats = 3, faction = "H" })
        assert(#OS.AdapterHost.GetDrivers("Orgrimmar", true, 0) == 1)
        local unreachWho = nil
        OS.On("DRIVER_UNREACHABLE", function(who) unreachWho = who end)
        OS.FireWowEvent("CHAT_MSG_SYSTEM", "No player named 'Ghost Lock' is currently playing.")
        assert(#OS.AdapterHost.GetDrivers("Orgrimmar", true, 0) == 0,
          "HandleSystemMessage must remove native driver when Wuber adapter is disabled")
        assert(unreachWho == "Ghost Lock",
          "HandleSystemMessage must emit DRIVER_UNREACHABLE when Wuber adapter is disabled, got " .. tostring(unreachWho))
        OS.AdapterHost.SetEnabled("wuber", true)

        -- 6. RIDER_CHANGED clears QBM._cache before RefreshRide (via client-verified CheckArrival, NOT untrusted S~done)
        MockState.zone = "Durotar"
        MockState.mapID = 1411
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "FreeCache Lock", dest = "Orgrimmar", mapID = 1454, x = 0.45, y = 0.64, price = 0, state = "open", seats = 3, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
        assert(OS.Rider.QuickRideLocation("orgrimmar", 0) == true)
        local fcId = OS.Rider.active.id
        OS.db.rider.freeCooldown["freecache lock"] = OS.Epoch() + 600
        OS.Emit("DRIVERS_CHANGED")
        OS.MainWindow.ShowTab("ride")
        OS.MainWindow.SetRideMode("qb_list")
        local QBM = OS.QuickBookMenu
        assert(QBM._cache ~= nil and QBM.rows[1].loc ~= nil and QBM.rows[1].loc.key == "orgrimmar" and QBM.rows[1].loc.qrIsFree == false,
          "Initial cooldown Free QR cache must mark qrIsFree=false")
        assert(not QBM.rows[1].priceTxt:GetText():find("Free", 1, true),
          "Initial cooldown Free QR row must not display Free")
        -- Untrusted wire S~done / S~arrived MUST NOT clear freeCooldown or flip qrIsFree
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "S~1~" .. fcId .. "~done", "WHISPER", "FreeCache Lock")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "A~1~" .. fcId .. "~0~10", "WHISPER", "FreeCache Lock")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "S~1~" .. fcId .. "~arrived", "WHISPER", "FreeCache Lock")
        assert(OS.db.rider.freeCooldown["freecache lock"] ~= nil and QBM.rows[1].loc.qrIsFree == false,
          "Untrusted wire S~done/S~arrived must NOT clear freeCooldown or flip qrIsFree")
        -- Client-verified CheckArrival clears freeCooldown and emits RIDER_CHANGED -> clears QBM._cache immediately
        OS.FireWowEvent("CONFIRM_SUMMON")
        OS.Rider.AcceptPendingSummon()
        MockState.zone = "Orgrimmar"
        MockState.mapID = 1454
        OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
        assert(OS.db.rider.freeCooldown["freecache lock"] == nil, "Client-verified CheckArrival must clear freeCooldown")
        assert(QBM.rows[1].loc ~= nil and QBM.rows[1].loc.key == "orgrimmar" and QBM.rows[1].loc.qrIsFree == true,
          "RIDER_CHANGED must clear QBM._cache before RefreshRide so ClearFreeCd updates row immediately")
        assert(QBM.rows[1].priceTxt:GetText():find("Free", 1, true),
          "RIDER_CHANGED refresh must restore Free price label after ClearFreeCd")
        OS.Rider.EndRide()
        OS.MainWindow.frame:Hide()

        -- 7. UNIT_SPELLCAST_FAILED does not abort active summoning/portal; UNIT_SPELLCAST_INTERRUPTED still reverts
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~FailSp~Orgrimmar~50000~~0.3.0~", "WHISPER", "Fail Rider")
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Fail Rider", connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        OS.Driver.OnSummonClicked("FailSp")
        OS.FireWowEvent("UNIT_SPELLCAST_START", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "summoning" and OS.Driver.castingReqId == "FailSp")
        OS.FireWowEvent("UNIT_SPELLCAST_FAILED", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "summoning" and OS.Driver.castingReqId == "FailSp",
          "UNIT_SPELLCAST_FAILED must NOT abort active summoning")
        OS.FireWowEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "portal" and OS.Driver.castingReqId == "FailSp")
        OS.FireWowEvent("UNIT_SPELLCAST_FAILED", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "portal" and OS.Driver.castingReqId == "FailSp",
          "UNIT_SPELLCAST_FAILED must NOT abort active portal")
        OS.FireWowEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "joined" and OS.Driver.castingReqId == nil,
          "UNIT_SPELLCAST_INTERRUPTED must still revert active portal to joined")
        MockState.inGroup = false
        MockState.groupMembers = {}
        OS.Driver.Close()

        -- 8. WorldMapPopover uses BackdropTemplate, opaque backdrop, and stone surface
        local fakeChild6 = CreateFrame("Frame", nil, UIParent)
        fakeChild6:SetSize(1000, 500)
        WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
        WorldMapFrame.ScrollContainer = { Child = fakeChild6 }
        WorldMapFrame.GetMapID = function() return 1454 end
        WorldMapFrame:Show()
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native", { name = "PopBg Lock", dest = "Orgrimmar", mapID = 1454, x = 0.5, y = 0.4, price = 30000, state = "open", seats = 2, faction = "H" })
        OS.WorldMapPins.Refresh()
        local popPin = OS.WorldMapPins.pins[1]
        assert(popPin ~= nil and popPin:IsShown(), "WorldMapPin 1 must show for popover test")
        OS.WorldMapPins.ShowPopover(popPin)
        local pop = MockState.frames["OpenSummonMapPopover"]
        assert(pop ~= nil and pop == OS.WorldMapPins.popover and pop:IsShown(), "ShowPopover must create and show OpenSummonMapPopover")
        assert(pop._template == "BackdropTemplate", "OpenSummonMapPopover must use BackdropTemplate, got " .. tostring(pop._template))
        assert(pop._backdrop ~= nil, "OpenSummonMapPopover must apply a backdrop spec")
        assert(pop._bgColor ~= nil and (pop._bgColor[4] or 0) >= 0.9, "OpenSummonMapPopover must set opaque backdrop color (alpha >= 0.9)")
        assert(pop._osChrome ~= nil and pop._backdrop.bgFile == OS.UITheme.WOW.chatBg, "OpenSummonMapPopover must use Classic WoW opaque backdrop")
        OS.WorldMapPins.HidePopover()
        OS.WorldMapPins.HideAll()
        WorldMapFrame:Hide()
        WorldMapFrame = nil
        OS.AdapterHost.ClearSightings()

        -- 9. ApplyWindowChrome without SetBackdrop creates opaque _osBgFill fallback texture
        local plainFrame = CreateFrame("Frame", nil, UIParent)
        plainFrame:SetSize(240, 160)
        plainFrame.SetBackdrop = nil
        OS.UITheme.ApplyWindowChrome(plainFrame, { compact = true })
        assert(plainFrame._osBgFill ~= nil and plainFrame._osBgFill:IsShown(), "ApplyWindowChrome without SetBackdrop must create visible _osBgFill texture")
        assert(plainFrame._osBgFill._color ~= nil and (plainFrame._osBgFill._color[4] or 0) >= 0.9, "ApplyWindowChrome _osBgFill fallback must be opaque (alpha >= 0.9)")
        plainFrame:Hide()

        -- 10. v0.3.2: OS.GetChannelSlotStats / NoteChannelCapHit, OS.HideAddonChannel, CHANNEL_PASSWORD_REQUEST -> CHAT_CHANNEL_PASSWORD, /w WTB summon -> R~ upgrade
        MockState.disabledChannels["Services"] = true
        local stCap = OS.GetChannelSlotStats()
        local baseCnt = stCap.count
        assert(baseCnt >= 6 and stCap.disabled == 1 and stCap.cap == 20 and stCap.full == false,
          "GetChannelSlotStats must count all channels incl. disabled (got count=" .. tostring(stCap.count) .. " dis=" .. tostring(stCap.disabled) .. ")")
        assert(OS.NoteChannelCapHit() == baseCnt and OS.GetChannelSlotStats().full == true,
          "NoteChannelCapHit must lower OS.channelCap to current slot count and mark full")
        local jid, jerr = OS.JoinChan("WuberLiftH")
        assert(jid == 0 and jerr == "channel_cap", "JoinChan at channel cap must return 0, channel_cap")
        OS.channelCap = 20
        MockState.disabledChannels["Services"] = nil

        MockState.removedChannels = {}
        assert(OS.HideAddonChannel("OpenSummonH") == true, "HideAddonChannel must succeed for OpenSummonH")
        assert(#MockState.removedChannels == 2 and MockState.removedChannels[1].channel == "OpenSummonH",
          "HideAddonChannel must remove addon channel from ChatFrame1..N")
        assert(OS.HideAddonChannel("Trade") == false, "HideAddonChannel must refuse non-addon channels like Trade")

        MockState.hiddenPopups = {}
        MockState.popups["CHAT_CHANNEL_PASSWORD"] = { which = "CHAT_CHANNEL_PASSWORD" }
        OS.FireWowEvent("CHANNEL_PASSWORD_REQUEST", "WuberRideH")
        local hidPw = false
        for i = 1, #MockState.hiddenPopups do
          if MockState.hiddenPopups[i] == "CHAT_CHANNEL_PASSWORD" then hidPw = true; break end
        end
        assert(hidPw, "Top-level CHANNEL_PASSWORD_REQUEST must call StaticPopup_Hide('CHAT_CHANNEL_PASSWORD')")
        assert(MockState.channels["WuberRideH"] == nil, "CHANNEL_PASSWORD_REQUEST on WuberRideH must leave & advance walk")

        -- /w WTB summon -> WUBER R~ in-place upgrade (wwire B1)
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        MockState.sentAddon = {}
        OS.FireWowEvent("CHAT_MSG_WHISPER", "WTB summon to Orgrimmar for 5g", "Wub Rider")
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].adapterId == "whisper",
          "Whisper WTB summon must create initial whisper queue entry")
        MockState.sentAddon = {}
        OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "R~1~WubUpg~Orgrimmar~50000~0~0~3.0.1", "WHISPER", "Wub Rider")
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].id == "WubUpg" and OS.Driver.queue[1].adapterId == "wyft",
          "WUBER R~ after /w WTB summon must upgrade whisper entry in-place (not reject busy)")
        local sawUpgA, sawUpgBusy = false, false
        for i = 1, #MockState.sentAddon do
          local m = MockState.sentAddon[i]
          if m.prefix == "WUBER" and m.target == "Wub Rider" then
            if m.msg:sub(1, 11) == "A~1~WubUpg~" then sawUpgA = true end
            if m.msg == "N~1~WubUpg~busy" then sawUpgBusy = true end
          end
        end
        assert(sawUpgA and not sawUpgBusy, "Upgraded R~ must reply A~1~WubUpg~ and NEVER N~1~WubUpg~busy")
        OS.Driver.Close()
      `,
        "15f Wave 3 & v0.3.2 regressions"
      );
    },
  },
  {
    name: "16. SUMUNION Adapter, Merge Priority, Driver/Rider Flows, Init Identity & Blocklist",
    run() {
      // 16a. FairSort 3-adapter tie-break (native > wuber > sumunion > chat), sources order, PreserveSparse guards & AdapterHost TTL/shadowing
      {
        const L1 = createLuaState();
      runLua(
        L1,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        local FS = OS.FairSort

        -- All pairwise exact-ts tie-breaks & 4-way sources order (native > wuber > sumunion > chat)
        local m4 = FS.Merge({
          chat     = { a = { adapterId = "chat",     key = "d4", name = "D4", dest = "Orgrimmar", price = 90000, ts = 1000, readOnly = true } },
          sumunion = { a = { adapterId = "sumunion", key = "d4", name = "D4", dest = "Orgrimmar", price = 70000, ts = 1000, readOnly = false } },
          wuber    = { a = { adapterId = "wuber",    key = "d4", name = "D4", dest = "Orgrimmar", price = 60000, ts = 1000, readOnly = false } },
          native   = { a = { adapterId = "native",   key = "d4", name = "D4", dest = "Orgrimmar", price = 50000, ts = 1000, readOnly = false } },
        })
        assert(#m4 == 1 and m4[1].adapterId == "native" and m4[1].price == 50000, "4-way exact tie must pick native")
        assert(#m4[1].sources == 4 and m4[1].sources[1] == "native" and m4[1].sources[2] == "wuber" and m4[1].sources[3] == "sumunion" and m4[1].sources[4] == "chat",
          "Merged sources must sort native > wuber > sumunion > chat")

        local mNW = FS.Merge({
          wuber  = { a = { adapterId = "wuber",  key = "nw", name = "NW", dest = "Orgrimmar", price = 60000, ts = 1000, readOnly = false } },
          native = { a = { adapterId = "native", key = "nw", name = "NW", dest = "Orgrimmar", price = 50000, ts = 1000, readOnly = false } },
        })
        assert(mNW[1].adapterId == "native" and mNW[1].sources[1] == "native" and mNW[1].sources[2] == "wuber", "native must beat wuber on exact tie")

        local mNS = FS.Merge({
          sumunion = { a = { adapterId = "sumunion", key = "ns", name = "NS", dest = "Orgrimmar", price = 70000, ts = 1000, readOnly = false } },
          native   = { a = { adapterId = "native",   key = "ns", name = "NS", dest = "Orgrimmar", price = 50000, ts = 1000, readOnly = false } },
        })
        assert(mNS[1].adapterId == "native" and mNS[1].sources[1] == "native" and mNS[1].sources[2] == "sumunion", "native must beat sumunion on exact tie")

        local mWS = FS.Merge({
          sumunion = { a = { adapterId = "sumunion", key = "ws", name = "WS", dest = "Orgrimmar", price = 70000, ts = 1000, readOnly = false } },
          wuber    = { a = { adapterId = "wuber",    key = "ws", name = "WS", dest = "Orgrimmar", price = 60000, ts = 1000, readOnly = false } },
        })
        assert(mWS[1].adapterId == "wuber" and mWS[1].sources[1] == "wuber" and mWS[1].sources[2] == "sumunion", "wuber must beat sumunion on exact tie")

        local mSC = FS.Merge({
          chat     = { a = { adapterId = "chat",     key = "sc", name = "SC", dest = "Orgrimmar", price = 90000, ts = 2000, readOnly = true } },
          sumunion = { a = { adapterId = "sumunion", key = "sc", name = "SC", dest = "Orgrimmar", price = 70000, ts = 1000, readOnly = false } },
        })
        assert(mSC[1].adapterId == "sumunion" and mSC[1].sources[1] == "sumunion" and mSC[1].sources[2] == "chat", "Structured sumunion must beat readOnly chat even with older ts")

        -- Newer ts wins across structured adapters, and explicit 0c is preserved
        local mNewSu = FS.Merge({
          native   = { a = { adapterId = "native",   key = "nt", name = "NT", dest = "Orgrimmar", price = 50000, ts = 1000, readOnly = false } },
          sumunion = { a = { adapterId = "sumunion", key = "nt", name = "NT", dest = "Orgrimmar", price = 0,     ts = 1100, readOnly = false } },
        })
        assert(mNewSu[1].adapterId == "sumunion" and mNewSu[1].price == 0, "Newer sumunion ts must win and preserve explicit 0c")

        -- PreserveSparse dest-match guard: different destinations must NOT copy seats, note, mapID, or quickRide
        local psDiff = FS.Merge({
          native   = { a = { adapterId = "native",   key = "pd", name = "PD", dest = "Orgrimmar", mapID = 1454, x = 0.45, y = 0.64, price = 50000, seats = 3, queue = 0, note = "Org", quickRide = true, driverLevel = 60, ts = 1000, readOnly = false } },
          sumunion = { a = { adapterId = "sumunion", key = "pd", name = "PD", dest = "Gadgetzan", mapID = 0,    x = 0,    y = 0,    price = 40000, seats = nil, queue = 0, note = "", quickRide = false, ts = 1100, readOnly = false } },
        })
        assert(psDiff[1].dest == "Gadgetzan" and psDiff[1].seats == nil and psDiff[1].mapID == 0 and psDiff[1].note == "" and psDiff[1].quickRide == false,
          "PreserveSparse must NOT copy fields across mismatched destinations")

        -- PreserveSparse same-dest enrichment (aliases normalize to same destKey)
        local psSame = FS.Merge({
          native   = { a = { adapterId = "native",   key = "ps", name = "PS", dest = "Orgrimmar", mapID = 1454, x = 0.45, y = 0.64, price = 50000, seats = 3, queue = 0, note = "Valley", quickRide = true, driverLevel = 60, ts = 1000, readOnly = false } },
          sumunion = { a = { adapterId = "sumunion", key = "ps", name = "PS", dest = "org",       mapID = 0,    x = 0,    y = 0,    price = 40000, seats = nil, queue = 0, note = "", quickRide = false, ts = 1100, readOnly = false } },
        })
        assert(psSame[1].seats == 3 and psSame[1].note == "Valley" and psSame[1].mapID == 1454 and psSame[1].x == 0.45 and psSame[1].quickRide == true and psSame[1].driverLevel == 60,
          "PreserveSparse must enrich same-dest fields")

        -- PreserveSparse readOnly guard: readOnly dst must never inherit quickRide
        local psRo = FS.Merge({
          chat  = { a = { adapterId = "chat",  key = "pr", name = "PR", dest = "Orgrimmar", price = 50000, queue = 0, quickRide = false, driverLevel = 60, ts = 1100, readOnly = true } },
          other = { a = { adapterId = "other", key = "pr", name = "PR", dest = "Orgrimmar", price = 50000, queue = 0, quickRide = true,  driverLevel = 60, ts = 1000, readOnly = true } },
        })
        assert(psRo[1].quickRide == false, "PreserveSparse must NEVER mark readOnly destination as quickRide")

        -- PreserveSparse queue==0 guard: non-zero queue on either src or dst blocks quickRide propagation
        local psSrcQ = FS.Merge({
          native   = { a = { adapterId = "native",   key = "sq", name = "SQ", dest = "Orgrimmar", price = 50000, seats = 3, queue = 1, quickRide = true,  driverLevel = 60, ts = 1000, readOnly = false } },
          sumunion = { a = { adapterId = "sumunion", key = "sq", name = "SQ", dest = "Orgrimmar", price = 40000, seats = nil, queue = 0, quickRide = false, ts = 1100, readOnly = false } },
        })
        assert(psSrcQ[1].seats == 3 and psSrcQ[1].quickRide == false, "PreserveSparse must NOT copy quickRide when src.queue > 0")
        local psDstQ = FS.Merge({
          native = { a = { adapterId = "native", key = "dq", name = "DQ", dest = "Orgrimmar", price = 50000, seats = 3, queue = 0, quickRide = true,  driverLevel = 60, ts = 1000, readOnly = false } },
          wuber  = { a = { adapterId = "wuber",  key = "dq", name = "DQ", dest = "Orgrimmar", price = 40000, seats = 3, queue = 1, quickRide = false, ts = 1100, readOnly = false } },
        })
        assert(psDstQ[1].quickRide == false, "PreserveSparse must NOT copy quickRide when dst.queue > 0")

        -- PreserveSparse (0,0) coordinate guard: mapID>0 with (0,0) coords must NOT overwrite (0,0,0)
        local psZero = FS.Merge({
          native   = { a = { adapterId = "native",   key = "pz", name = "PZ", dest = "Orgrimmar", mapID = 1454, x = 0, y = 0, price = 50000, seats = 3, queue = 0, ts = 1000, readOnly = false } },
          sumunion = { a = { adapterId = "sumunion", key = "pz", name = "PZ", dest = "Orgrimmar", mapID = 0,    x = 0, y = 0, price = 40000, seats = nil, queue = 0, ts = 1100, readOnly = false } },
        })
        assert(psZero[1].mapID == 0 and psZero[1].x == 0 and psZero[1].y == 0, "PreserveSparse must reject (0,0) coords even when mapID > 0")

        -- AdapterHost SUMUNION_TTL = 720 & HasOpenDriverFor shadowing
        OS.AdapterHost.ClearSightings()
        local baseT = MockState.time
        OS.AdapterHost.ReportDriver("sumunion", { name = "Ttl Su", dest = "Everlook", price = 50000, state = "open", seats = nil, faction = "H", driverLevel = 60, ts = baseT })
        MockState.time = baseT + 719
        OS.AdapterHost.Prune()
        assert(#OS.AdapterHost.GetDrivers("Everlook") == 1 and OS.AdapterHost.HasStructuredDriver("Ttl Su") == true and OS.AdapterHost.HasOpenDriverFor("Everlook") == true,
          "SUMUNION sighting must stay alive at +719s (< 720s TTL)")
        MockState.time = baseT + 721
        OS.AdapterHost.Prune()
        assert(#OS.AdapterHost.GetDrivers("Everlook") == 0 and OS.AdapterHost.HasStructuredDriver("Ttl Su") == false and OS.AdapterHost.HasOpenDriverFor("Everlook") == false,
          "SUMUNION sighting must prune at +721s (> 720s TTL)")

        -- HasOpenDriverFor shadowing: native seats==0 shadows sumunion seats==nil on same dest even when sumunion ts is newer
        local tNow = MockState.time
        OS.AdapterHost.ReportDriver("native",   { name = "Full Both", dest = "Orgrimmar", price = 50000, state = "open", seats = 0, faction = "H", ts = tNow })
        MockState.time = tNow + 5
        OS.AdapterHost.ReportDriver("sumunion", { name = "Full Both", dest = "Orgrimmar", price = 50000, state = "open", seats = nil, faction = "H", driverLevel = 60, ts = tNow + 5 })
        assert(OS.AdapterHost.HasOpenDriverFor("Orgrimmar") == false, "native seats==0 must shadow sumunion seats==nil on same dest")
      `,
          "16a FairSort 3-adapter merge & PreserveSparse"
        );
      }
      checkAndReleaseStates("16a");

      // 16b. Init defaults/migration, IsAddCh exact match, ChannelOutbox multi-scope coalescing, OS.IsSelf & Blocklist realmless identity
      {
        const L2a = createLuaState(`
        OpenSummonDB = {
          schemaVersion = 2,
          adapters = { native = true, wuber = true, chat = true, sumunion = false },
        }
      `);
      runLua(
        L2a,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        assert(OS.DEFAULTS.adapters.sumunion == true, "DEFAULTS.adapters.sumunion must be true")
        assert(OS.db.schemaVersion == 2, "schemaVersion must remain 2")
        assert(OS.AdapterHost.IsEnabled("sumunion") == false, "User explicit adapters.sumunion=false must be preserved across EnsureDB")
      `,
          "16b DB explicit sumunion=false preservation"
        );
      }
      checkAndReleaseStates("16b-1");

      {
        const L2aMig = createLuaState(`
        OpenSummonDB = {
          adapters = { native = true, wuber = true, chat = true },
        }
      `);
      runLua(
        L2aMig,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        assert(OS.db.schemaVersion == 2, "MigrateDB + EnsureDB must keep schemaVersion 2")
        assert(OS.db.adapters.sumunion == true and OS.AdapterHost.IsEnabled("sumunion") == true,
          "Missing adapters.sumunion must default to true on upgrade")
      `,
          "16b DB missing sumunion->true upgrade"
        );
      }
      checkAndReleaseStates("16b-2");

      {
        const L2b = createLuaState(`
        MockState.realm = ""
        MockState.playerName = "Nine"
      `);
      runLua(
        L2b,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        -- IsAddCh exact match: SummonersUnion true, SummonersUnion Officers / SummonersUnion2 false
        MockState.channels["SummonersUnion Officers"] = 12
        MockState.channelById[12] = "SummonersUnion Officers"
        MockState.channels["SummonersUnion2"] = 13
        MockState.channelById[13] = "SummonersUnion2"
        assert(OS.HideAddonChannel("SummonersUnion") == true, "HideAddonChannel must match SummonersUnion")
        assert(OS.HideAddonChannel("6. SummonersUnion") == true, "HideAddonChannel must match numbered SummonersUnion")
        assert(OS.HideAddonChannel("SummonersUnion Officers") == false, "HideAddonChannel must reject SummonersUnion Officers")
        assert(OS.HideAddonChannel("SummonersUnion2") == false, "HideAddonChannel must reject SummonersUnion2")
        assert(OS.LeaveChan("SummonersUnion Officers") == false and MockState.channels["SummonersUnion Officers"] == 12,
          "LeaveChan must NEVER leave SummonersUnion Officers")
        local noticeFlt = MockState.chatFilters["CHAT_MSG_CHANNEL_NOTICE"] and MockState.chatFilters["CHAT_MSG_CHANNEL_NOTICE"][1]
        assert(noticeFlt ~= nil, "CHAT_MSG_CHANNEL_NOTICE filter must be registered")
        assert(noticeFlt(ChatFrame1, "CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "6. SummonersUnion", "", "", 0, 6, "SummonersUnion") == true,
          "Channel notice filter must suppress SummonersUnion")
        assert(noticeFlt(ChatFrame1, "CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "12. SummonersUnion Officers", "", "", 0, 12, "SummonersUnion Officers") == false,
          "Channel notice filter must NOT suppress SummonersUnion Officers")

        -- ChannelOutbox multi-scope coalescing, coalesceKey, DropShiftBeacons (D~ only, #1096) & PurgeAdapter
        MockState.combat = true
        OS.ChannelOutbox.Reset()
        assert(OS.ChannelOutbox.Enqueue("OPENSUM", "D", "D~1~Orgrimmar~open", "CHANNEL", 7, "OpenSummonH", { adapterId = "native" }))
        assert(OS.ChannelOutbox.Enqueue("WUBER", "on", "D~1~Orgrimmar~open", "CHANNEL", 8, "WuberRideH", { adapterId = "wuber" }))
        assert(OS.ChannelOutbox.Enqueue("OPENSUM", "D", "D~1~Orgrimmar~whisp", "WHISPER", "Rider One", nil, { adapterId = "native" }))
        assert(OS.ChannelOutbox.Size() == 3, "Different scopes (CHANNEL vs WHISPER) must not overwrite in ChannelOutbox")
        assert(OS.ChannelOutbox.Enqueue("SUMUNION", "ok", "1~S~ok", "whisper", "Rider One", nil, { adapterId = "sumunion", coalesceKey = "ok:rider one" }))
        assert(OS.ChannelOutbox.Enqueue("SUMUNION", "ok", "1~S~ok", "WHISPER", "Rider Two", nil, { adapterId = "sumunion", coalesceKey = "ok:rider two" }))
        assert(OS.ChannelOutbox.Size() == 5, "Distinct coalesceKey items must stay separate")
        assert(OS.ChannelOutbox.Enqueue("SUMUNION", "ok", "1~S~ok", "WHISPER", "Rider One", nil, { adapterId = "sumunion", coalesceKey = "ok:rider one" }))
        assert(OS.ChannelOutbox.Size() == 5, "Duplicate coalesceKey across normalized dist must coalesce in place")
        assert(OS.ChannelOutbox.Enqueue("OPENSUM", "Q", "Q~1~", "CHANNEL", 7, "OpenSummonH", { adapterId = "native" }))
        assert(OS.ChannelOutbox.DropShiftBeacons() == 3, "DropShiftBeacons must drop all 3 D~ / kind=='D' beacons")
        assert(OS.ChannelOutbox.Size() == 3)
        assert(OS.ChannelOutbox.PurgeAdapter("sumunion") == 2 and OS.ChannelOutbox.Size() == 1,
          "PurgeAdapter('sumunion') must remove remaining sumunion items only")
        OS.ChannelOutbox.Reset()
        MockState.combat = false

        -- OS.IsSelf realmless single-word "Nine" vs "Nine-Spirits" false-positive fix & trailing "-"
        assert(OS.PlayerRealm() == "", "Mock realm must be empty")
        assert(OS.IsSelf("Nine") == true)
        assert(OS.IsSelf("Nine-") == true, "Trailing '-' must strip and match self")
        assert(OS.IsSelf("Nine - ") == true, "Spaced trailing '-' must strip and match self")
        assert(OS.IsSelf("Nine-CamWow") == true, "CamWow tag must strip and match self")
        assert(OS.IsSelf("Nine-Realm1") == true, "RealmN suffix must strip and match self")
        assert(OS.IsSelf("Nine-Spirits") == false, "Single-word Nine must NOT false-match Nine-Spirits")
        assert(OS.IsSelf("Nine-Spirits-EU1") == false, "Nine must NOT match Nine-Spirits-EU1")
        assert(OS.IsSelf("Nine-Spirits-Realm") == false, "Nine must NOT match Nine-Spirits-Realm")

        -- Blocklist realmless space/hyphen lookup (incl. 'Unknown' realm), merge, removal (both keys), self & crew protection
        local okB1 = OS.Block.Add("Dark Moon", "driver", "grief")
        assert(okB1 == true)
        assert(OS.Block.IsBlocked("Dark-Moon", "driver") == true, "Realmless Blocklist must match Dark-Moon for Dark Moon")
        assert(OS.Block.Get("Dark-Moon").name == "Dark Moon")
        assert(OS.Block.Add("Dark-Moon", "rider", "", "queue_row") == true)
        assert(OS.Block.Count() == 1 and OS.Block.Get("Dark Moon").role == "both", "Space/hyphen block must merge on single entry")
        assert(OS.Block.Remove("Dark-Moon") == true and OS.Block.Count() == 0, "Remove('Dark-Moon') must remove Dark Moon")
        assert(OS.Block.Add("Shadow-Lock", "rider") == true and OS.Block.IsBlocked("Shadow Lock", "rider") == true, "Reverse hyphen->space lookup must work")
        OS.Block.Remove("Shadow Lock")
        OS.db.blocklist["dup guy"] = { name = "Dup Guy", role = "driver", note = "", ts = 100 }
        OS.db.blocklist["dup-guy"] = { name = "Dup-Guy", role = "rider", note = "", ts = 100 }
        assert(OS.Block.Remove("Dup Guy") == true and OS.db.blocklist["dup guy"] == nil and OS.db.blocklist["dup-guy"] == nil,
          "Block.Remove must clear both key and alt realmless keys")
        MockState.realm = "Unknown"
        assert(OS.Block.Add("Unknown Realm", "driver") == true and OS.Block.IsBlocked("Unknown-Realm", "driver") == true,
          "AltRealmlessKey must treat 'Unknown' realm as realmless")
        OS.Block.Remove("Unknown Realm")
        MockState.realm = ""
        local okSelfB, errSelfB = OS.Block.Add("Nine-", "driver")
        assert(not okSelfB and errSelfB == "self", "Block.Add('Nine-') must reject self")
        assert(OS.Driver.AddCrew("Click Helper") == true)
        local okCrewB, errCrewB = OS.Block.Add("Click-Helper", "rider")
        assert(not okCrewB and errCrewB == "crew", "Block.Add('Click-Helper') must protect crew 'Click Helper'")
      `,
          "16b Init IsAddCh, ChannelOutbox, OS.IsSelf & Blocklist realmless"
        );
      }
      checkAndReleaseStates("16b-3");

      {
        const L2c = createLuaState(`
        MockState.realm = ""
        MockState.playerName = "Nine Spirits"
      `);
      runLua(
        L2c,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        assert(OS.IsSelf("Nine Spirits") == true)
        assert(OS.IsSelf("Nine-Spirits") == true, "Two-word realmless Nine Spirits must match Nine-Spirits")
        assert(OS.IsSelf("Nine Spirits-") == true, "Trailing '-' on two-word realmless name must match self")
        assert(OS.IsSelf("Nine-Spirits-") == true, "Trailing '-' on hyphenated two-word name must match self")
        assert(OS.IsSelf("Nine Spirits-CamWow") == true)
        assert(OS.IsSelf("Nine-Spirits-Realm1") == true)
        assert(OS.IsSelf("Nine-Spirits-Realm") == true, "StripOwnRealm must strip realmless -Realm suffix on hyphenated two-word name")
        assert(OS.IsSelf("Nine") == false and OS.IsSelf("Nine Spirits Two") == false)
        local okSelf2, errSelf2 = OS.Block.Add("Nine-Spirits", "driver")
        assert(not okSelf2 and errSelf2 == "self", "Block.Add('Nine-Spirits') must reject self 'Nine Spirits'")
      `,
          "16b two-word realmless OS.IsSelf"
        );
      }
      checkAndReleaseStates("16b");

      // 16c. SummonersUnion wire whitelist, Ping()=0 TX, noops, 30s advert gap / 300s heartbeat / 1.2s pacer / 20/min breaker, SendOffOnce atomic flip & IsTSULoaded(), IsQuickRide rejected
      {
        const L3 = createLuaState();
      runLua(
        L3,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        local su = OS.AdapterHost.Get("sumunion")
        assert(su ~= nil and su.prefix == "SUMUNION" and su.readOnly == false and su.supportsQuickRide == false)
        assert(su.ActiveChannelName() == "SummonersUnion")

        -- Ping() = 0 TX, BroadcastBounty = unsupported, unsupported verbs = true, "noop" (0 TX), IsQuickRide rejected
        MockState.sentAddon = {}
        local okP, errP = su:Ping()
        assert(not okP and errP == "passive" and #MockState.sentAddon == 0, "SummonersUnion:Ping must emit 0 TX and return false, passive")
        local okBty, errBty = su:BroadcastBounty("Orgrimmar", 10000, 30)
        assert(not okBty and errBty == "unsupported" and #MockState.sentAddon == 0)
        local noopMethods = {
          { "SendDecline", { "Rider One", "Id1234", "busy" } },
          { "SendCancel", { "Rider One", "Id1234" } },
          { "SendQueuePos", { "Rider One", "Id1234", 1, 45 } },
          { "SendStage", { "Rider One", "Id1234", "portal" } },
          { "SendLanded", { "Rider One", "Id1234" } },
          { "SendSummonAccepted", { "Rider One", "Id1234" } },
        }
        for i = 1, #noopMethods do
          local m = noopMethods[i]
          local okN, msgN = su[m[1]](su, (table.unpack or unpack)(m[2]))
          assert(okN == true and msgN == "noop", m[1] .. " must return true, 'noop'")
        end
        assert(#MockState.sentAddon == 0, "Unsupported SUMUNION verbs must emit 0 TX")

        local okQrReq, errQrReq = su:SendRequest("Su Driver", { id = "QrTest", dest = "Orgrimmar", price = 20000, isQuickRide = true })
        assert(not okQrReq and errQrReq == "no_quickride" and #MockState.sentAddon == 0, "SendRequest must reject Quick Ride")
        local okHostQr, _, errHostQr = OS.AdapterHost.SendRequest({ name = "Su Driver", dest = "Orgrimmar", price = 20000, state = "open", adapterId = "sumunion" }, { id = "QrTest", dest = "Orgrimmar", price = 20000, isQuickRide = true })
        assert(not okHostQr and errHostQr == "no_adapter" and #MockState.sentAddon == 0,
          "AdapterHost.SendRequest must reject Quick Ride on sumunion with no_adapter")

        -- Inbound wire validation, scope isolation, silent flag ignore, self-echo & blocklist
        OS.AdapterHost.ClearSightings()
        local d0 = su:Stats().dropped
        su.HandleMessage("1~S~on~50000~60~Blackrock Mountain~Fast lock", "CHANNEL", "Su Valid", "SummonersUnion")
        su.HandleMessage("1~S~on~0~20~Orgrimmar~Free ride", "GUILD", "Su Free", "")
        su.HandleMessage("1~S~on~0~20~Orgrimmar~Free ride", "PARTY", "Su Free", "")
        su.HandleMessage("1~S~on~0~20~Orgrimmar~Free ride", "RAID", "Su Free", "")
        assert(#OS.AdapterHost.GetDrivers("", true) == 1, "GUILD/PARTY/RAID 1~S~on must be ignored")
        su.HandleMessage("1~S~on~0~20~Orgrimmar~Free ride", "CHANNEL", "Su Free", "SummonersUnion")
        local suList = OS.AdapterHost.GetDrivers("", true)
        assert(#suList == 2, "Valid CHANNEL 1~S~on must register both drivers")
        for i = 1, #suList do
          if suList[i].name == "Su Valid" then
            assert(suList[i].dest == "Blackrock Spire" and suList[i].destWire == "Blackrock Mountain" and suList[i].seats == nil and suList[i].mapID == 0 and suList[i].quickRide == false)
          elseif suList[i].name == "Su Free" then
            assert(suList[i].price == 0 and suList[i].seats == nil and suList[i].quickRide == false)
          end
        end

        -- Invalid level/price/scope/channel & TSU flags
        su.HandleMessage("1~S~on~50000~19~Orgrimmar~", "CHANNEL", "Low Lvl", "SummonersUnion")
        su.HandleMessage("1~S~on~50000~101~Orgrimmar~", "CHANNEL", "High Lvl", "SummonersUnion")
        su.HandleMessage("1~S~on~50000~20.5~Orgrimmar~", "CHANNEL", "Dec Lvl", "SummonersUnion")
        su.HandleMessage("1~S~on~-1~60~Orgrimmar~", "CHANNEL", "Neg Price", "SummonersUnion")
        su.HandleMessage("1~S~on~99990001~60~Orgrimmar~", "CHANNEL", "Big Price", "SummonersUnion")
        su.HandleMessage("1~S~on~1e5~60~Orgrimmar~", "CHANNEL", "Sci Price", "SummonersUnion")
        su.HandleMessage("1~S~on~50000~60~Orgrimmar~", "WHISPER", "Whisp Ad", "")
        su.HandleMessage("1~S~on~50000~60~Orgrimmar~", "INSTANCE_CHAT", "Inst Ad", "")
        su.HandleMessage("1~S~on~50000~60~Orgrimmar~", "CHANNEL", "Wrong Ch", "SummonersUnion Officers")
        su.HandleMessage("1~S~req~Tanaris", "CHANNEL", "Chan Req", "SummonersUnion")
        su.HandleMessage("1~S~ok", "CHANNEL", "Chan Ok", "SummonersUnion")
        assert(#OS.AdapterHost.GetDrivers("", true) == 2 and su:Stats().dropped > d0, "Invalid wire adverts/scopes must be dropped")

        MockState.sentAddon = {}
        su.HandleMessage("1~Q~", "CHANNEL", "Flag Peer", "SummonersUnion")
        su.HandleMessage("1~B~1~S~on~50000~60~Orgrimmar~", "CHANNEL", "Flag Peer", "SummonersUnion")
        su.HandleMessage("1~F~BadGuy~1", "CHANNEL", "Flag Peer", "SummonersUnion")
        su.HandleMessage("1~R~BadGuy~1", "CHANNEL", "Flag Peer", "SummonersUnion")
        su.HandleMessage("1~X~BadGuy~1", "CHANNEL", "Flag Peer", "SummonersUnion")
        su.HandleMessage("1~Y~BadGuy~1", "CHANNEL", "Flag Peer", "SummonersUnion")
        assert(OS.Block.Count() == 0 and #MockState.sentAddon == 0 and #OS.AdapterHost.GetDrivers("", true) == 2,
          "TSU flag/Q/B messages must be silently ignored with 0 blocklist writes and 0 TX")

        -- Pre-HitRaw non-1~S~ drop: 75x 1~B~ packets/60s must NOT false-mute peer's 1~S~on
        for i = 1, 75 do
          su.HandleMessage("1~B~bad~data~" .. i, "CHANNEL", "Stream Peer", "SummonersUnion")
        end
        su.HandleMessage("1~S~on~50000~60~Orgrimmar~Clean stream", "CHANNEL", "Stream Peer", "SummonersUnion")
        local sawStream = false
        for _, d in ipairs(OS.AdapterHost.GetDrivers("Orgrimmar", true)) do
          if d.name == "Stream Peer" then sawStream = true end
        end
        assert(sawStream == true, "75 non-1~S~ packets must not false-mute valid 1~S~on")
        su.HandleMessage("1~S~off", "CHANNEL", "Stream Peer", "SummonersUnion")

        -- Self-echo updates lastOwnEchoAt without self-listing; 1~S~off removes driver
        su.HandleMessage("1~S~on~50000~60~Orgrimmar~", "CHANNEL", "Test Warlock", "SummonersUnion")
        assert(su.ReachFacts().lastOwnEchoAt > 0 and #OS.AdapterHost.GetDrivers("", true) == 2, "Self echo must update reach proof without self-listing")
        su.HandleMessage("1~S~off", "CHANNEL", "Su Valid", "SummonersUnion")
        assert(#OS.AdapterHost.GetDrivers("Blackrock Spire", true) == 0, "1~S~off must remove sender driver")

        -- 30s advert gap & 300s heartbeat & wire whitelist on outbound TX
        MockState.time = 2000
        OS.AdapterHost.SetEnabled("native", false)
        OS.AdapterHost.SetEnabled("wuber", false)
        OS.AdapterHost.SetEnabled("wyft", false)
        MockState.sentAddon = {}
        OS.Driver.Open("Orgrimmar", 50000, 3, "Note 1")
        assert(#MockState.sentAddon == 1 and MockState.sentAddon[1].prefix == "SUMUNION" and MockState.sentAddon[1].chatType == "CHANNEL" and MockState.sentAddon[1].msg == "1~S~on~50000~60~Orgrimmar~Note 1")

        MockState.time = 2005
        OS.Driver.UpdateShiftFields("Orgrimmar", 60000, "Note 2")
        assert(#MockState.sentAddon == 1, "Shift edit inside 30s gap must defer")
        MockState.time = 2029
        OS.RunTickers()
        assert(#MockState.sentAddon == 1, "Deferred edit must NOT emit before 30s gap")
        MockState.time = 2030.5
        OS.RunTickers()
        assert(#MockState.sentAddon == 2 and MockState.sentAddon[2].msg == "1~S~on~60000~60~Orgrimmar~Note 2", "Deferred edit must emit at >=30s")

        -- 300s heartbeat (align OS.Every(30) ticks cleanly: 2300 -> 2329.5 < 300 -> 2331 >= 300 & >= 30s tick)
        MockState.time = 2300
        OS.RunTickers()
        assert(#MockState.sentAddon == 2, "Heartbeat must NOT emit at +269.5s")
        MockState.time = 2329.5
        OS.RunTickers()
        assert(#MockState.sentAddon == 2, "Heartbeat must NOT emit before 300s")
        MockState.time = 2331
        OS.RunTickers()
        assert(#MockState.sentAddon == 3 and MockState.sentAddon[3].msg == "1~S~on~60000~60~Orgrimmar~Note 2", "Heartbeat must emit at >=300s")
        OS.Driver.Close()
        MockState.time = 2333
        OS.RunTickers()

        -- 1.2s pacer across multiple whispers + Su.CancelPendingOk
        MockState.time = 2400
        MockState.sentAddon = {}
        assert(su:SendAccept("Rider A", "OkAA01"))
        assert(su:SendAccept("Rider B", "OkBB02"))
        assert(su:SendAccept("Rider C", "OkCC03"))
        assert(su:SendAccept("Rider Cancel", "OkCN04"))
        assert(su.CancelPendingOk("Rider Cancel") == true, "CancelPendingOk must cancel queued 1~S~ok")
        assert(#MockState.sentAddon == 1 and MockState.sentAddon[1].target == "Rider A" and MockState.sentAddon[1].msg == "1~S~ok")
        MockState.time = 2400.9
        OS.RunTickers()
        assert(#MockState.sentAddon == 1, "1.2s pacer must hold Rider B at +0.9s")
        MockState.time = 2401.3
        OS.RunTickers()
        assert(#MockState.sentAddon == 2 and MockState.sentAddon[2].target == "Rider B", "1.2s pacer must send Rider B at +1.3s")
        MockState.time = 2402.6
        OS.RunTickers()
        assert(#MockState.sentAddon == 3 and MockState.sentAddon[3].target == "Rider C", "1.2s pacer must send Rider C at +2.6s")
        MockState.time = 2404.0
        OS.RunTickers()
        assert(#MockState.sentAddon == 3, "Cancelled Rider Cancel 1~S~ok must never send")

        -- 19/min standalone rolling circuit breaker (TxLim() = 19, < 20 TX/60s)
        MockState.time = 2470
        MockState.sentAddon = {}
        for i = 1, 19 do
          assert(su:SendAccept("Cap Rider " .. i, "Cap" .. string.format("%03d", i)))
          MockState.time = MockState.time + 1.3
        end
        assert(#MockState.sentAddon == 19, "First 19 paced TX inside 60s window must send, got " .. #MockState.sentAddon)
        assert(su:SendAccept("Cap Rider 20", "Cap020"))
        assert(#MockState.sentAddon == 19, "20th TX inside 60s window must be held by TxLim()=19 breaker")
        MockState.time = 2529
        OS.RunTickers()
        assert(#MockState.sentAddon == 19, "20th TX must remain held at +59s")
        MockState.time = 2530.5
        OS.RunTickers()
        assert(#MockState.sentAddon == 20 and MockState.sentAddon[20].target == "Cap Rider 20", "20th TX must drain once oldest TX exits 60s window")

        -- SendOffOnce atomic flip & deferred leave on <1.2s close, plus zero duplicate 1~S~off across Close/Disable/Logout
        MockState.time = 2600
        OS.Driver.Close()
        MockState.time = 2635
        MockState.sentAddon = {}
        OS.Driver.Open("Orgrimmar", 50000, 3, "Atomic")
        assert(#MockState.sentAddon == 1 and MockState.sentAddon[1].msg:sub(1, 7) == "1~S~on~")
        MockState.time = 2635.2
        OS.AdapterHost.SetEnabled("sumunion", false)
        assert(#MockState.sentAddon == 1, "Immediate SetEnabled(false) inside 1.2s must pace 1~S~off")
        assert(MockState.channels["SummonersUnion"] ~= nil, "Must NOT leave SummonersUnion before paced 1~S~off transmits")
        MockState.time = 2636.6
        OS.RunTickers()
        assert(#MockState.sentAddon == 2 and MockState.sentAddon[2].msg == "1~S~off", "Paced 1~S~off must drain once at +1.2s")
        assert(MockState.channels["SummonersUnion"] == nil, "Must leave SummonersUnion after 1~S~off drains when TSU is NOT loaded")
        OS.Driver.Close()
        OS.FireWowEvent("PLAYER_LOGOUT")
        assert(#MockState.sentAddon == 2, "Close + PLAYER_LOGOUT after SendOffOnce must send ZERO duplicate 1~S~off")

        -- Synchronous SendOffOnce atomic flip: Close + SetEnabled(false) + PLAYER_LOGOUT emits strictly 1 1~S~off
        OS.AdapterHost.SetEnabled("sumunion", true)
        MockState.time = 2670
        OS.Driver.Open("Orgrimmar", 50000, 3, "SyncOff")
        MockState.time = 2672
        MockState.sentAddon = {}
        OS.Driver.Close()
        OS.AdapterHost.SetEnabled("sumunion", false)
        OS.FireWowEvent("PLAYER_LOGOUT")
        assert(#MockState.sentAddon == 1 and MockState.sentAddon[1].msg == "1~S~off",
          "Sync Close + SetEnabled(false) + PLAYER_LOGOUT must emit strictly 1 1~S~off, got " .. #MockState.sentAddon)

        -- IsTSULoaded() co-residency: never leaves channel, tsuConflict resets lst & re-syncs on 1~S~off, TxLim() = 8 / 1.5s gap
        C_AddOns = { IsAddOnLoaded = function(n) return n == "TheSummonersUnion" end }
        OS.AdapterHost.SetEnabled("sumunion", true)
        assert(su.ReachFacts().tsuLoaded == true and MockState.channels["SummonersUnion"] ~= nil)
        MockState.time = 2705
        OS.Driver.Open("Orgrimmar", 50000, 3, "CoRes")
        MockState.sentAddon = {}
        su.HandleMessage("1~S~on~40000~60~Orgrimmar~TSU active", "CHANNEL", "Test Warlock", "SummonersUnion")
        assert(su.ReachFacts().tsuConflict == true, "Self 1~S~on conflict must set tsuConflict=true and clear lst")
        local okCfl, errCfl = su:SendAccept("Rider Z", "Cfl001")
        assert(not okCfl and errCfl == "tsu_conflict", "tsuConflict must block OS SUMUNION accept TX")
        MockState.time = 2740
        su.HandleMessage("1~S~off", "CHANNEL", "Test Warlock", "SummonersUnion")
        assert(su.ReachFacts().tsuConflict == false, "Self 1~S~off must clear tsuConflict")
        assert(#MockState.sentAddon == 1 and MockState.sentAddon[1].msg == "1~S~on~50000~60~Orgrimmar~CoRes",
          "Clearing tsuConflict while OS Driver open must SyncAdv() OS shift")
        -- Second conflict -> Driver.Close() while tsuConflict==true must emit 0 1~S~off (never clobber TSU)
        su.HandleMessage("1~S~on~40000~60~Orgrimmar~TSU active", "CHANNEL", "Test Warlock", "SummonersUnion")
        MockState.sentAddon = {}
        OS.Driver.Close()
        assert(#MockState.sentAddon == 0, "Driver.Close while tsuConflict==true must emit 0 1~S~off")
        OS.AdapterHost.SetEnabled("sumunion", false)
        assert(MockState.channels["SummonersUnion"] ~= nil, "IsTSULoaded()==true must NEVER call LeaveChannelByName('SummonersUnion')")

        -- Co-resident TxLim() = 8/60s & 1.5s pacer
        OS.AdapterHost.SetEnabled("sumunion", true)
        MockState.time = 2900
        MockState.sentAddon = {}
        assert(su:SendAccept("Tsu Gap 1", "Tg0001"))
        assert(su:SendAccept("Tsu Gap 2", "Tg0002"))
        assert(#MockState.sentAddon == 1)
        MockState.time = 2901.3
        OS.RunTickers()
        assert(#MockState.sentAddon == 1, "Co-resident 1.5s pacer must hold at +1.3s")
        MockState.time = 2901.6
        OS.RunTickers()
        assert(#MockState.sentAddon == 2, "Co-resident 1.5s pacer must send at +1.6s")
        MockState.time = 2903.2
        for i = 3, 8 do
          assert(su:SendAccept("Tsu Cap " .. i, "Tc" .. string.format("%04d", i)))
          MockState.time = MockState.time + 1.6
        end
        assert(#MockState.sentAddon == 8, "Co-resident TxLim()=8 must allow 8 TX")
        assert(su:SendAccept("Tsu Cap 9", "Tc0009"))
        assert(#MockState.sentAddon == 8, "9th co-resident TX inside 60s must be held")
        MockState.time = 2959
        OS.RunTickers()
        assert(#MockState.sentAddon == 8, "9th co-resident TX must stay held at +59s")
        MockState.time = 2960.5
        OS.RunTickers()
        assert(#MockState.sentAddon == 9 and MockState.sentAddon[9].target == "Tsu Cap 9", "9th co-resident TX must drain after 60s")
        C_AddOns = nil

        -- Non-warlock / lvl < 20 guard on TX & ReportDriver
        OS.AdapterHost.SetEnabled("sumunion", true)
        MockState.time = 3040
        MockState.sentAddon = {}
        MockState.playerLevel = 19
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        assert(#MockState.sentAddon == 0, "Level 19 Warlock must emit 0 SUMUNION 1~S~on packets")
        OS.Driver.Close()
        MockState.playerLevel = 60
        assert(OS.AdapterHost.ReportDriver("sumunion", { name = "Lowbie Su", dest = "Orgrimmar", price = 50000, state = "open", faction = "H", driverLevel = 19 }) == false,
          "AdapterHost must reject sumunion driverLevel < 20")
      `,
          "16c SummonersUnion wire, pacer, breaker & co-residency"
        );
      }
      checkAndReleaseStates("16c");

      // /2 Trade login settle gate: missing Trade channel defers TryJoin even when /1 General exists
      {
        const L3b = createLuaState(`
        MockState.channels["SummonersUnion"] = nil
        MockState.channelById[6] = nil
        MockState.channels["Trade"] = nil
        MockState.channelById[2] = nil
      `);
      runLua(
        L3b,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        local su = OS.AdapterHost.Get("sumunion")
        assert(su.ReachFacts().loginDeferred == true and su.ReachFacts().joined == false,
          "Missing /2 Trade must defer SummonersUnion join even when /1 General is present")
      `,
          "16c-2 /2 Trade login settle gate"
        );
      }
      checkAndReleaseStates("16c-2");

      // 16d. Driver HasFullWire, SendSuOk strictly after InviteUnitSafe, bypass Places.GoesTo, ERR_PLAYER_WRONG_FACTION eviction
      {
        const L4 = createLuaState();
      runLua(
        L4,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        local function CountSu(fn)
          local n = 0
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "SUMUNION" and (not fn or fn(m)) then n = n + 1 end
          end
          return n
        end

        -- 1. Bypass Places.GoesTo, HasFullWire==false, SendSuOk strictly AFTER InviteUnitSafe succeeds
        OS.db.driver.autoInvite = false
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        MockState.time = MockState.time + 2
        MockState.sentAddon = {}
        MockState.invited = {}
        -- Driver shift is Orgrimmar; rider sends origin zone Tanaris (GoesTo('Orgrimmar','Tanaris') == false)
        assert(OS.Places.GoesTo("Orgrimmar", "Tanaris") == false)
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~req~Tanaris", "WHISPER", "Tan Rider")
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].adapterId == "sumunion" and OS.Driver.queue[1].dest == "Orgrimmar" and OS.Driver.queue[1].price == 50000,
          "Driver must accept SUMUNION 1~S~req~Tanaris bypassing Places.GoesTo and keep shift dest/price")
        assert(CountSu() == 0, "Pending SUMUNION entry with HasFullWire==false must emit 0 P~/A~/S~ packets")

        local suReqId = OS.Driver.queue[1].id
        -- Fail InviteUnitSafe -> OnInviteClicked must fail and emit ZERO 1~S~ok
        local origCInvite, origGInvite = C_PartyInfo.InviteUnit, InviteUnit
        C_PartyInfo.InviteUnit, InviteUnit = nil, nil
        local okFailInv, errFailInv = OS.Driver.OnInviteClicked(suReqId)
        assert(not okFailInv and errFailInv == "invite_failed", "Expected invite_failed when InviteUnit unavailable")
        assert(CountSu(function(m) return m.msg == "1~S~ok" end) == 0, "SendSuOk MUST NOT fire when InviteUnitSafe fails")
        C_PartyInfo.InviteUnit, InviteUnit = origCInvite, origGInvite

        -- Succeed InviteUnitSafe -> SendSuOk fires strictly after invite, once only
        local okInv = OS.Driver.OnInviteClicked(suReqId)
        assert(okInv == true and MockState.invited[#MockState.invited] == "Tan Rider" and OS.Driver.queue[1].stage == "invited")
        assert(CountSu(function(m) return m.msg == "1~S~ok" end) == 1, "SendSuOk must emit 1~S~ok once InviteUnitSafe succeeds")
        OS.Driver.OnInviteClicked(suReqId)
        assert(CountSu(function(m) return m.msg == "1~S~ok" end) == 1, "Repeat OnInviteClicked must NOT duplicate 1~S~ok")

        -- Summon progression + MarkDone with HasFullWire==false emits 0 S~/N~/C~ packets on SUMUNION
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Tan Rider", connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        assert(OS.Driver.OnSummonClicked(suReqId) == true)
        OS.FireWowEvent("UNIT_SPELLCAST_START", "player", "Ritual of Summoning", 698)
        OS.FireWowEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Ritual of Summoning", 698)
        assert(OS.Driver.queue[1].stage == "portal", "HasFullWire==false must advance SUMUNION summon stages cleanly")
        OS.Driver.MarkPaid(suReqId)
        OS.Driver.MarkDone(suReqId)
        assert(#OS.Driver.queue == 0 and CountSu(function(m) return m.msg ~= "1~S~ok" end) == 0,
          "Driver summon/done must emit 0 S~/N~/C~ packets on SUMUNION")
        MockState.inGroup = false
        MockState.groupMembers = {}

        -- 2. ERR_PLAYER_WRONG_FACTION & ERR_WRONG_FACTION eviction
        OS.db.driver.autoInvite = true
        MockState.time = MockState.time + 2
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~req~Tanaris", "WHISPER", "Ally Spoofer")
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].stage == "invited" and OS.Driver.pendingInvites["ally spoofer"] ~= nil)
        OS.FireWowEvent("CHAT_MSG_SYSTEM", "Target is unfriendly.")
        assert(#OS.Driver.queue == 0 and OS.Driver.pendingInvites["ally spoofer"] == nil,
          "ERR_PLAYER_WRONG_FACTION must evict sumunion rider and clear pendingInvites")

        MockState.time = MockState.time + 2
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~req~Tanaris", "WHISPER", "Ally Spoofer2")
        assert(#OS.Driver.queue == 1)
        OS.FireWowEvent("CHAT_MSG_SYSTEM", "You cannot invite players from the opposing faction.")
        assert(#OS.Driver.queue == 0 and OS.Driver.pendingInvites["ally spoofer2"] == nil,
          "ERR_WRONG_FACTION must evict sumunion rider and clear pendingInvites")
        OS.Driver.Close()

        -- 3. Paced 1~S~ok cancelled on immediate ERR_PLAYER_WRONG_FACTION (#1085 5A)
        MockState.time = MockState.time + 35
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        MockState.sentAddon = {}
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~req~Tanaris", "WHISPER", "Paced Ally")
        OS.FireWowEvent("CHAT_MSG_SYSTEM", "Target is unfriendly.")
        MockState.time = MockState.time + 2
        OS.RunTickers()
        assert(CountSu(function(m) return m.msg == "1~S~ok" end) == 0,
          "CancelSuOk must cancel queued 1~S~ok before 1.2s pacer drains")
        OS.Driver.Close()
      `,
          "16d Driver SUMUNION HasFullWire, SendSuOk & wrong-faction eviction"
        );
      }
      checkAndReleaseStates("16d");

      // Realmless Forever space-vs-hyphen Driver roster matching & manual 5-cap (#1104)
      {
        const L4b = createLuaState(`
        MockState.realm = ""
        MockState.playerName = "Host Lock"
      `);
      runLua(
        L4b,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        OS.Driver.Open("Orgrimmar", 50000, 3, "")
        MockState.time = MockState.time + 2
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~req~Tanaris", "WHISPER", "Nine-Spirits")
        assert(#OS.Driver.queue == 1 and OS.Driver.queue[1].stage == "invited")
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Nine", realm = "Spirits", connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        assert(OS.Driver.queue[1].stage == "joined", "Realmless Nine-Spirits must match party1 ('Nine','Spirits') in ScanRoster")
        assert(OS.Driver.FindUnitToken("Nine-Spirits") == "party1", "FindUnitToken('Nine-Spirits') must resolve party1")

        OS.Driver.SetSeatsMode("manual")
        OS.Driver.SetSeats(3)
        MockState.groupMembers = {
          { unit = "party1", name = "Nine", realm = "Spirits", connected = true },
          { unit = "party2", name = "Two", connected = true },
          { unit = "party3", name = "Three", connected = true },
          { unit = "party4", name = "Four", connected = true },
        }
        assert(OS.Driver.ComputeSeats() == 0, "5-member party must clamp manual seats to 0")
        MockState.inGroup = false
        MockState.groupMembers = {}
        OS.Driver.Close()
      `,
          "16d-2 Driver realmless space/hyphen roster & manual 5-cap"
        );
      }
      checkAndReleaseStates("16d-2");

      // 16e. Rider fromZone, suppressed 8s resend, reload id-less 1~S~ok price lock (paid & 0c), Rule 5A deferred ClearTimers + PARTY_INVITE_CANCEL failover
      let savedActivePaid;
      {
        const L5a = createLuaState(`
        MockState.zone = "Tanaris"
        MockState.subZone = "Gadgetzan"
      `);
      runLua(
        L5a,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        OS.AdapterHost.SetEnabled("wyft", false)

        OS.AdapterHost.ReportDriver("sumunion", { name = "Su Paid", dest = "Orgrimmar", price = 50000, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        MockState.sentAddon = {}
        local okBk, act = OS.Rider.BookDriver(OS.AdapterHost.GetDrivers("Orgrimmar")[1])
        assert(okBk and act.adapterId == "sumunion" and act.fromZone == "Tanaris")
        assert(#MockState.sentAddon == 1 and MockState.sentAddon[1].prefix == "SUMUNION" and MockState.sentAddon[1].chatType == "WHISPER"
          and MockState.sentAddon[1].target == "Su Paid" and MockState.sentAddon[1].msg == "1~S~req~Tanaris",
          "Rider BookDriver must send 1~S~req~<fromZone>")

        -- 8s resend suppressed for sumunion
        MockState.time = MockState.time + 9.5
        OS.RunTickers()
        assert(OS.Rider.active and OS.Rider.active.status == "requested" and OS.Rider.active.resent == false and #MockState.sentAddon == 1,
          "SUMUNION rider must suppress 8s resend")
      `,
        "16e-1 Rider fromZone & suppressed 8s resend"
      );

      // Reload simulation: extract activeByChar for paid 50000c ride into fresh Lua state (empty pendReq)
        savedActivePaid = evalLuaJson(L5a, "OpenSummonDB.rider.activeByChar", "read saved paid activeByChar");
      }
      checkAndReleaseStates("16e-1");
      const toLuaLit = (v) => {
        if (v === null || v === undefined) return "nil";
        if (typeof v === "boolean" || typeof v === "number") return String(v);
        if (typeof v === "string") {
          return '"' + v.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n").replace(/\r/g, "") + '"';
        }
        if (Array.isArray(v)) return "{" + v.map(toLuaLit).join(",") + "}";
        const parts = [];
        for (const [k, val] of Object.entries(v)) {
          parts.push(`[${toLuaLit(k)}]=${toLuaLit(val)}`);
        }
        return "{" + parts.join(",") + "}";
      };

      let savedActiveFree;
      {
        const L5b = createLuaState(`
        MockState.zone = "Tanaris"
        OpenSummonDB = {
          schemaVersion = 2,
          rider = {
            activeByChar = ${toLuaLit(savedActivePaid)},
          },
        }
      `);
        runLua(
          L5b,
          `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        assert(OS.Rider.active ~= nil and OS.Rider.active.adapterId == "sumunion" and OS.Rider.active.status == "requested" and OS.Rider.active.price == 50000,
          "Reload must restore active SUMUNION ride at 50000c")
        -- Unrelated sender 1~S~ok ignored; real driver id-less 1~S~ok accepts & locks 50000c
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~ok", "WHISPER", "Wrong Driver")
        assert(OS.Rider.active.status == "requested")
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~ok", "WHISPER", "Su Paid")
        assert(OS.Rider.active.status == "accepted" and OS.Rider.active.priceVerified == true and OS.Rider.active.price == 50000,
          "Post-reload id-less 1~S~ok must accept and lock paid price 50000c")
        OS.Rider.Cancel()

        -- Free 0c SUMUNION reload id-less 1~S~ok lock
        OS.AdapterHost.ReportDriver("sumunion", { name = "Su Free", dest = "Orgrimmar", price = 0, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        assert(OS.Rider.BookDriver(OS.AdapterHost.GetDrivers("Orgrimmar")[1]) == true)
        assert(OS.Rider.active.price == 0)
      `,
          "16e-2 Rider post-reload paid 1~S~ok price lock & 0c book"
        );

        savedActiveFree = evalLuaJson(L5b, "OpenSummonDB.rider.activeByChar", "read saved free activeByChar");
      }
      checkAndReleaseStates("16e-2");
      {
        const L5c = createLuaState(`
        MockState.zone = "Tanaris"
        OpenSummonDB = {
          schemaVersion = 2,
          rider = {
            activeByChar = ${toLuaLit(savedActiveFree)},
          },
        }
      `);
      runLua(
        L5c,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")

        assert(OS.Rider.active ~= nil and OS.Rider.active.adapterId == "sumunion" and OS.Rider.active.price == 0)
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~ok", "WHISPER", "Su Free")
        assert(OS.Rider.active.status == "accepted" and OS.Rider.active.priceVerified == true and OS.Rider.active.price == 0,
          "Post-reload id-less 1~S~ok must lock 0c free ride")
        OS.Rider.Cancel()

        -- Overcharge guard on 0c sumunion ride (any >0c price must cancel)
        OS.AdapterHost.ReportDriver("sumunion", { name = "Su Free Guard", dest = "Orgrimmar", price = 0, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        assert(OS.Rider.BookDriver({ name = "Su Free Guard", dest = "Orgrimmar", price = 0, state = "open", adapterId = "sumunion" }) == true)
        OS.AdapterHost.OnRideEvent("sumunion", { kind = "A", id = nil, from = "Su Free Guard", price = 10000, eta = 0 })
        assert(OS.Rider.active == nil, "Overcharge A (>0c) on 0c sumunion ride must reject and cancel")

        -- Negative guard: id-less A event must NOT accept native booking
        OS.AdapterHost.ReportDriver("native", { name = "Nat Guard", dest = "Orgrimmar", price = 50000, state = "open", seats = 2, faction = "H" })
        assert(OS.Rider.BookDriver({ name = "Nat Guard", dest = "Orgrimmar", price = 50000, state = "open", adapterId = "native" }) == true)
        OS.AdapterHost.OnRideEvent("native", { kind = "A", id = nil, from = "Nat Guard", price = 50000, eta = 0 })
        assert(OS.Rider.active.status == "requested", "Id-less A event must NOT accept non-sumunion booking")
        OS.Rider.Cancel()
        OS.AdapterHost.ClearSightings()

        -- Rule 5A: deferred ClearTimers on PARTY_INVITE_REQUEST + PARTY_INVITE_CANCEL failover + GROUP_ROSTER_UPDATE fallback
        OS.AdapterHost.ReportDriver("sumunion", { name = "Su Cand1", dest = "Orgrimmar", price = 30000, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        OS.AdapterHost.ReportDriver("sumunion", { name = "Su Cand2", dest = "Orgrimmar", price = 30000, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        OS.db.rider.autoAcceptInvite = true
        MockState.time = MockState.time + 2
        assert(OS.Rider.QuickBookLocation("orgrimmar") == true)
        local firstDrv = OS.Rider.active.driver
        local secondDrv = (firstDrv == "Su Cand1") and "Su Cand2" or "Su Cand1"
        MockState.sentAddon = {}

        -- Advance +30s -> flagged-requester invite without 1~S~ok -> Rule 5A keeps status='requested' & extends timeout to +65s
        MockState.time = MockState.time + 30
        MockState.popups["PARTY_INVITE"] = {}
        OS.FireWowEvent("PARTY_INVITE_REQUEST", firstDrv)
        assert(OS.Rider.active.status == "requested" and OS.Rider.active.stage == "invited",
          "Rule 5A: PARTY_INVITE_REQUEST without 1~S~ok must keep status='requested' and stage='invited'")

        -- Advance +15s (past initial 40s timeout!): ride must still be alive
        MockState.time = MockState.time + 15
        OS.RunTickers()
        assert(OS.Rider.active ~= nil and OS.Rider.active.driver == firstDrv and OS.Rider.active.status == "requested",
          "Rule 5A: 65s invite timeout must keep ride alive past 40s")

        -- Driver cancels invite before group join -> PARTY_INVITE_CANCEL immediately fails over to 2nd driver with 0 C~ sent
        OS.FireWowEvent("PARTY_INVITE_CANCEL")
        assert(OS.Rider.active ~= nil and OS.Rider.active.driver == secondDrv and OS.Rider.active.status == "requested",
          "PARTY_INVITE_CANCEL must fail over to next sumunion candidate")
        for i = 1, #MockState.sentAddon do
          assert(MockState.sentAddon[i].msg ~= "C~1~" and MockState.sentAddon[i].msg:sub(1, 2) ~= "C~", "SUMUNION cancel must send 0 C~")
        end

        -- 2nd candidate sends PARTY_INVITE_REQUEST (autoAcceptInvite=false), never joins/cancels -> expires after 65s
        OS.db.rider.autoAcceptInvite = false
        MockState.time = MockState.time + 10
        OS.FireWowEvent("PARTY_INVITE_REQUEST", secondDrv)
        assert(OS.Rider.pendingInviteFrom == secondDrv and OS.Rider.active.status == "requested")
        MockState.time = MockState.time + 35
        OS.RunTickers()
        assert(OS.Rider.active ~= nil and OS.Rider.active.driver == secondDrv, "65s invite timeout must still hold at +35s")
        MockState.time = MockState.time + 32
        OS.RunTickers()
        assert(OS.Rider.active == nil, "65s invite timeout must expire if rider never joins group")

        -- GROUP_ROSTER_UPDATE fallback promotes status='accepted', priceVerified=true, stage='ingroup' without 1~S~ok
        OS.db.rider.autoAcceptInvite = true
        OS.AdapterHost.ReportDriver("sumunion", { name = "Su Roster", dest = "Orgrimmar", price = 40000, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        assert(OS.Rider.BookDriver({ name = "Su Roster", dest = "Orgrimmar", price = 40000, state = "open", adapterId = "sumunion" }) == true)
        MockState.popups["PARTY_INVITE"] = {}
        OS.FireWowEvent("PARTY_INVITE_REQUEST", "Su Roster")
        MockState.inGroup = true
        MockState.groupMembers = { { unit = "party1", name = "Su Roster", connected = true } }
        OS.FireWowEvent("GROUP_ROSTER_UPDATE")
        assert(OS.Rider.active.status == "accepted" and OS.Rider.active.priceVerified == true and OS.Rider.active.stage == "ingroup",
          "GROUP_ROSTER_UPDATE must promote sumunion ride to accepted/ingroup without 1~S~ok")
        MockState.time = MockState.time + 70
        OS.RunTickers()
        assert(OS.Rider.active ~= nil and OS.Rider.active.stage == "ingroup", "GROUP_ROSTER_UPDATE must disarm Rule 5A timeout")
        MockState.inGroup = false
        MockState.groupMembers = {}
        OS.Rider.Cancel()

        -- #1103: CanQr dual-network (native+sumunion), 1~S~ok + DeclineGroup() QuickBook failover, & 65s post-1~S~ok timeout
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("native",   { name = "Dual Qr", dest = "Orgrimmar", price = 20000, state = "open", seats = 3, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H", ts = MockState.time })
        MockState.time = MockState.time + 1
        OS.AdapterHost.ReportDriver("sumunion", { name = "Dual Qr", dest = "Orgrimmar", price = 20000, state = "open", seats = nil, queue = 0, faction = "H", driverLevel = 60, ts = MockState.time })
        local locsDual = OS.Rider.GetQuickBookLocations({})
        assert(#locsDual == 1 and locsDual[1].qrAvailable == true and locsDual[1].qrCount == 1,
          "CanQr must keep dual-network native+sumunion driver in Quick Ride pool")

        OS.AdapterHost.ClearSightings()
        MockState.time = MockState.time + 610
        OS.AdapterHost.ReportDriver("sumunion", { name = "Su D1", dest = "Orgrimmar", price = 30000, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        OS.AdapterHost.ReportDriver("sumunion", { name = "Su D2", dest = "Orgrimmar", price = 30000, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        OS.db.rider.autoAcceptInvite = false
        MockState.time = MockState.time + 2
        assert(OS.Rider.QuickBookLocation("orgrimmar") == true)
        local dec1 = OS.Rider.active.driver
        local dec2 = (dec1 == "Su D1") and "Su D2" or "Su D1"
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~ok", "WHISPER", dec1)
        assert(OS.Rider.active.status == "accepted" and OS.Rider.active.priceVerified == true)
        OS.FireWowEvent("PARTY_INVITE_REQUEST", dec1)
        assert(OS.Rider.pendingInviteFrom == dec1)
        DeclineGroup()
        assert(OS.Rider.active ~= nil and OS.Rider.active.driver == dec2 and OS.Rider.active.status == "requested",
          "DeclineGroup() hook after 1~S~ok must preserve qb and fail over to next sumunion candidate")
        MockState.time = MockState.time + 2
        OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~ok", "WHISPER", dec2)
        assert(OS.Rider.active.status == "accepted" and OS.Rider.active.priceVerified == true)
        MockState.time = MockState.time + 66
        OS.RunTickers()
        assert(OS.Rider.active == nil, "65s Rule 5A timeout must still expire after 1~S~ok when PeerInGroup never completes")
      `,
          "16e-3 Rider 0c reload lock & Rule 5A invite failover"
        );
      }
      checkAndReleaseStates("16e-3");

      // #1103: Unverified stage="invited" sumunion ride keeps status='requested' & timeout across /reload
      {
        const L5d = createLuaState(`
        MockState.zone = "Tanaris"
        OpenSummonDB = {
          schemaVersion = 2,
          rider = {
            activeByChar = {
              ["test warlock@eu-pve"] = {
                id = "InvRld", driver = "Su Inv", rawDriver = "Su Inv", driverKey = "su inv",
                adapterId = "sumunion", dest = "Orgrimmar", price = 50000, requestedPrice = 50000,
                priceVerified = false, status = "requested", stage = "invited",
                epochTs = 1735500000, expiresAt = 1735500600, crewKeys = {},
              },
            },
          },
        }
      `);
      runLua(
        L5d,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        assert(OS.Rider.active ~= nil and OS.Rider.active.status == "requested" and OS.Rider.active.stage == "invited",
          "Unverified stage='invited' reload must remain status='requested'")
        MockState.time = MockState.time + 42
        OS.RunTickers()
        assert(OS.Rider.active == nil, "Unverified stage='invited' reload must time out instead of hanging 600s")
      `,
          "16e-4 Rider unverified stage='invited' reload timeout"
        );
      }
      checkAndReleaseStates("16e-4");

      // 16f. UI MAX_NET_ROWS=7, MAX_CONN_ROWS=14, [U] badge, peerLive, TestMode Testunion Ember & Places normalization
      {
        const L6 = createLuaState();
      runLua(
        L6,
        `
        local OS = OpenSummon
        OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
        OS.FireWowEvent("PLAYER_LOGIN")
        OS.MainWindow.Create()

        -- MAX_NET_ROWS == 8 & MAX_CONN_ROWS == 15
        local np = OS.MainWindow.panels.networks
        assert(#np.rows == 8, "MAX_NET_ROWS must be 8, got " .. #np.rows)
        OS.MainWindow.ShowTab("networks")
        for i = 1, 8 do assert(np.rows[i]:IsShown(), "Network row #" .. i .. " must render") end
        assert(np.rows[3].title:GetText():find("Wyft Bridge", 1, true), "Row 3 must render Wyft Bridge")
        assert(np.rows[4].title:GetText():find("Summoners Union", 1, true), "Row 4 must render Summoners Union")
        assert(np.rows[4].meta:GetText():find("Passive; ignores flag sync", 1, true), "Row 4 meta must mention Passive; ignores flag sync")

        OS.MainWindow.ToggleReachModal()
        local modal = OS.MainWindow.reachModal
        assert(#modal.rows == 15, "MAX_CONN_ROWS must be 15, got " .. #modal.rows)
        modal:Hide()

        -- 3-network peerLive: native not joined while sumunion IS joined keeps level='loading' ('..')
        MockState.channels["OpenSummonH"] = nil
        MockState.channelById[7] = nil
        local hLive = OS.AdapterHost.ConnectionHealth()
        assert(hLive.level == "loading", "sumunion live must keep peerLive=='loading' when native is unjoined, got " .. tostring(hLive.level))
        MockState.channels["SummonersUnion"] = nil
        MockState.channelById[6] = nil
        local hDead = OS.AdapterHost.ConnectionHealth()
        assert(hDead.level == "error", "When all enabled nets are unjoined, level must drop to 'error'")
        MockState.channels["OpenSummonH"] = 7; MockState.channelById[7] = "OpenSummonH"
        MockState.channels["SummonersUnion"] = 6; MockState.channelById[6] = "SummonersUnion"

        -- Drivers list [U] badge & 3-source merged badge + seats==nil + 0c Ask
        OS.AdapterHost.ClearSightings()
        OS.AdapterHost.ReportDriver("sumunion", { name = "Union Only", dest = "Orgrimmar", price = 0, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        OS.AdapterHost.ReportDriver("native",   { name = "Triple Net", dest = "Orgrimmar", price = 30000, state = "open", seats = 2, faction = "H" })
        OS.AdapterHost.ReportDriver("wuber",    { name = "Triple Net", dest = "Orgrimmar", price = 30000, state = "open", seats = 2, faction = "H" })
        OS.AdapterHost.ReportDriver("sumunion", { name = "Triple Net", dest = "Orgrimmar", price = 30000, state = "open", seats = nil, faction = "H", driverLevel = 60 })
        OS.MainWindow.ShowTab("ride")
        OS.MainWindow.SetRideMode("drivers")
        local rp = OS.MainWindow.panels.ride
        local sawU, sawTriple = false, false
        for i = 1, 2 do
          local txt = rp.rows[i].text:GetText() or ""
          if txt:find("Union Only", 1, true) and txt:find("|cff34d399U|r", 1, true) and txt:find("Ask", 1, true) then sawU = true end
          if txt:find("Triple Net", 1, true) and txt:find("|cff38bdf8OS|r+|cffa855f7W|r+|cff34d399U|r", 1, true) then sawTriple = true end
        end
        assert(sawU and sawTriple, "Drivers list must render [U] badge (Ask) and [OS+W+U] merged badge")

        -- Active 0c sumunion ride renders 'Free' (not 'Ask') on RiderHud & Ride banner
        assert(OS.Rider.BookDriver({ name = "Union Only", dest = "Orgrimmar", price = 0, state = "open", adapterId = "sumunion" }) == true)
        OS.MainWindow.ShowTab("ride")
        assert(rp.banner.text:GetText():find("(Free)", 1, true), "Active 0c sumunion banner must show (Free), got " .. tostring(rp.banner.text:GetText()))
        OS.MainWindow.Toggle()
        assert(OS.MainWindow.riderHud:IsShown() and OS.MainWindow.riderHud.infoText:GetText():find("(Free)", 1, true),
          "Active 0c sumunion RiderHud must show (Free), got " .. tostring(OS.MainWindow.riderHud.infoText:GetText()))
        OS.Rider.Cancel()

        -- TestMode Testunion Ember, YOU_LEFT manual-join skip on disable & Places catalog additions
        MockState.channels["SummonersUnion"] = nil
        MockState.channelById[6] = nil
        OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "6. SummonersUnion", "", "", 0, 6, "SummonersUnion")
        local su6 = OS.AdapterHost.Get("sumunion")
        assert(su6.NeedsManualJoin() == true)

        OS.AdapterHost.ClearSightings()
        MockState.sentAddon = {}
        OS.TestMode.SetEnabled(true)
        local tmList = OS.AdapterHost.GetDrivers("", true)
        assert(#tmList == 8, "Expected 8 synthetic drivers incl. Testunion Ember, got " .. #tmList)
        local foundTu = false
        for i = 1, #tmList do
          if tmList[i].name == "Testunion Ember" then
            foundTu = true
            assert(tmList[i].adapterId == "sumunion" and tmList[i].dest == "Gadgetzan" and tmList[i].seats == nil and tmList[i].mapID == 0 and tmList[i].quickRide == false)
          end
        end
        assert(foundTu, "TestMode must seed Testunion Ember")
        assert(#MockState.sentAddon == 0)
        OS.TestMode.SetEnabled(false)
        assert(MockState.channels["SummonersUnion"] == nil and su6.NeedsManualJoin() == true,
          "TestMode.SetEnabled(false) must NOT auto-rejoin SummonersUnion when needsManualJoin==true")
        assert(OS.Places.Normalize("Blackrock Mountain") == "Blackrock Spire")
        assert(OS.Places.Match("Deadwind Pass").key == "deadwind pass" and OS.Places.Match("Deeprun Tram").key == "deeprun tram")

        -- Settings tab must not carry removed Listen Union Guild toggle
        OS.MainWindow.ShowTab("settings")
        assert(OS.DEFAULTS.rider.sumunionGuild == nil and OS.MainWindow.panels.settings.suGuildBtn == nil,
          "Listen Union Guild setting/toggle must be removed")
      `,
          "16f MainWindow 7/14 rows, [U] badge, peerLive, TestMode & Places"
        );
      }
      checkAndReleaseStates("16f");
    },
  },
  {
    name: "17. Wave-C Hardening Regressions (Wuber Co-Residency, Combat Disable->Enable, TestMode, Spoof/Identity, SU Races, Driver Cast/Seats, Rider HUD/Reload, Faction/Cap/Restricted)",
    run() {
      const subErrs = [];
      const runSub = (label, fn) => {
        try {
          fn();
          checkAndReleaseStates(label);
        } catch (err) {
          for (const st of activeStates) { if (typeof lua.lua_close === "function") lua.lua_close(st); }
          activeStates = [];
          subErrs.push(`${label}: ${err && err.message ? err.message : err}`);
        }
      };
      // 17a. Wuber co-residency (IsWuberLoaded()==true) fail-closed
      runSub("17a", () => {
        const L1 = createLuaState(`
          C_AddOns = { IsAddOnLoaded = function(n) return n == "Wuber" end }
          function IsAddOnLoaded(n) return n == "Wuber" end
          MockState.channels["WuberRideH"] = nil
          MockState.channelById[8] = nil
        `);
        runLua(
          L1,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          local wb = OS.AdapterHost.Get("wuber")
          assert(wb.ReachFacts().wuberConflict == true, "IsWuberLoaded()==true must set wuberConflict=true")
          for i = 1, #MockState.joinedAttempts do
            assert(not MockState.joinedAttempts[i]:lower():find("^wuber"),
              "IsWuberLoaded()==true must emit 0 Wuber overflow joins, got " .. MockState.joinedAttempts[i])
          end

          -- Incoming R~ while OS Driver closed and open must emit 0 N~closed and 0 queue entries
          MockState.sentAddon = {}
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "R~1~WubCoA~Orgrimmar~50000~0~0~3.0.1", "WHISPER", "Wub Rider")
          assert(#OS.Driver.queue == 0 and #MockState.sentAddon == 0, "Closed driver must emit 0 N~closed on Wuber R~ when Wuber loaded")

          OS.Driver.Open("Orgrimmar", 50000, 3, "CoRes")
          MockState.sentAddon = {}
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "R~1~WubCoB~Orgrimmar~50000~0~0~3.0.1", "WHISPER", "Wub Rider2")
          assert(#OS.Driver.queue == 0, "Open driver must drop Wuber R~ when Wuber loaded")
          local okWbc, errWbc = wb:BroadcastShift(OS.Driver.GetShift())
          assert(not okWbc and errWbc == "wuber_conflict", "BroadcastShift must fail closed with wuber_conflict")
          local okWacc, errWacc = wb:SendAccept("Wub Rider2", "WubCoB", 50000, 30)
          assert(not okWacc and errWacc == "wuber_conflict", "SendAccept must fail closed with wuber_conflict")

          -- Self X~ must emit 0 D~ re-broadcast when Wuber loaded
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "X~1~Orgrimmar~~~~~~~~~~~~~~~~~~~~~~~~~99", "CHANNEL", "Test Warlock", nil, nil, 8, "WuberRideH")
          for i = 1, #MockState.sentAddon do
            assert(MockState.sentAddon[i].prefix ~= "WUBER", "Wuber co-residency must emit 0 WUBER TX, got " .. MockState.sentAddon[i].msg)
          end

          -- ResetWalk / SetEnabled(true) / YOU_JOINED must preserve wuberConflict==true and 0 overflow joins
          MockState.joinedAttempts = {}
          wb.ResetWalk(true)
          wb.ResetWalk(false)
          OS.AdapterHost.SetEnabled("wuber", true)
          MockState.channels["WuberRideH"] = 8; MockState.channelById[8] = "WuberRideH"
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "8. WuberRideH", "", "", 0, 8, "WuberRideH")
          assert(wb.ReachFacts().wuberConflict == true, "ResetWalk/SetEnabled/YOU_JOINED must preserve wuberConflict=true")
          assert(#MockState.joinedAttempts == 0, "Must emit 0 Wuber joins on ResetWalk/SetEnabled while Wuber loaded")
          OS.Driver.Close()
        `,
          "17a Wuber co-residency fail-closed"
        );
      });

      // 17b. Combat Disable->Enable (pLeaves cancel) + rapid out-of-combat delayed YOU_LEFT (WasRecentOwnLeave)
      runSub("17b", () => {
        const L2 = createLuaState();
        runLua(
          L2,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          local na = OS.AdapterHost.Get("native")
          local wb = OS.AdapterHost.Get("wuber")
          local su = OS.AdapterHost.Get("sumunion")

          -- Combat Disable->Enable across all 3 adapters -> exit combat keeps all 3 joined (no man=true, no 1800s skip)
          MockState.combat = true; MockState.restricted[0] = true
          OS.AdapterHost.SetEnabled("native", false)
          OS.AdapterHost.SetEnabled("wuber", false)
          OS.AdapterHost.SetEnabled("sumunion", false)
          OS.AdapterHost.SetEnabled("native", true)
          OS.AdapterHost.SetEnabled("wuber", true)
          OS.AdapterHost.SetEnabled("sumunion", true)
          MockState.combat = false; MockState.restricted = {}
          OS.FireWowEvent("PLAYER_REGEN_ENABLED")
          MockState.time = MockState.time + 1.5
          OS.RunTickers()
          assert(MockState.channels["OpenSummonH"] ~= nil and MockState.channels["WuberRideH"] ~= nil and MockState.channels["SummonersUnion"] ~= nil,
            "Combat Disable->Enable must cancel pending pLeaves so all 3 channels stay joined on combat exit")
          assert(na.ReachFacts().joined == true and wb.ReachFacts().joined == true and su.ReachFacts().joined == true)
          assert(wb.NeedsManualJoin() == false and su.NeedsManualJoin() == false)

          -- Rapid out-of-combat Disable->Enable + delayed YOU_LEFT within <=2s (WasRecentOwnLeave)
          MockState.time = MockState.time + 10
          OS.AdapterHost.SetEnabled("native", false)
          OS.AdapterHost.SetEnabled("wuber", false)
          OS.AdapterHost.SetEnabled("sumunion", false)
          OS.AdapterHost.SetEnabled("native", true)
          OS.AdapterHost.SetEnabled("wuber", true)
          OS.AdapterHost.SetEnabled("sumunion", true)
          MockState.time = MockState.time + 0.5
          MockState.channels["OpenSummonH"] = nil; MockState.channelById[7] = nil
          MockState.channels["WuberRideH"] = nil; MockState.channelById[8] = nil
          MockState.channels["SummonersUnion"] = nil; MockState.channelById[6] = nil
          for id, nm in pairs(MockState.channelById) do
            if nm == "OpenSummonH" or nm == "WuberRideH" or nm == "SummonersUnion" then MockState.channelById[id] = nil end
          end
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "7. OpenSummonH", "", "", 0, 7, "OpenSummonH")
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "8. WuberRideH", "", "", 0, 8, "WuberRideH")
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "6. SummonersUnion", "", "", 0, 6, "SummonersUnion")
          assert(su.NeedsManualJoin() == false, "Delayed YOU_LEFT <=2s after own leave must NOT set sumunion man=true")
          assert(wb.NeedsManualJoin() == false, "Delayed YOU_LEFT <=2s after own leave must NOT hard-skip wuber")
          assert(MockState.channels["OpenSummonH"] ~= nil and MockState.channels["WuberRideH"] ~= nil and MockState.channels["SummonersUnion"] ~= nil,
            "All 3 adapters must rejoin on delayed YOU_LEFT within WasRecentOwnLeave(2s)")

          -- Genuine manual YOU_LEFT >2s later DOES set sumunion man=true
          MockState.time = MockState.time + 3
          local suId = MockState.channels["SummonersUnion"]
          MockState.channels["SummonersUnion"] = nil; if suId then MockState.channelById[suId] = nil end
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", tostring(suId or 6) .. ". SummonersUnion", "", "", 0, suId or 6, "SummonersUnion")
          assert(su.NeedsManualJoin() == true, "Manual YOU_LEFT >2s after own leave must set sumunion man=true")
        `,
          "17b Combat Disable->Enable pLeaves & WasRecentOwnLeave"
        );
      });

      // 17c. TestMode.SetEnabled(false): non-nil tradeState, ClearCombatDeferred, synthetic DB purge, live bounty preserved, combat-deferred rejoin
      runSub("17c", () => {
        const L3 = createLuaState();
        runLua(
          L3,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")

          -- Live bounty + live user prefs before TestMode
          assert(OS.Rider.RequestRideBounty("Everlook", 25000) == true)
          OS.db.rider.favs["real lock"] = true
          OS.db.rider.letDown["real lock"] = OS.Epoch()
          OS.db.rider.freeCooldown["real lock"] = OS.Epoch() + 600
          OS.Block.Add("Real Blocked", "driver", "keep")

          -- Arm combat-deferred dirtyBroadcast before entering TestMode
          MockState.combat = true; MockState.restricted[0] = true
          OS.AdapterHost.BroadcastShift({ dest = "Orgrimmar", price = 50000, state = "open", seats = 3 })
          assert(OS.AdapterHost.HasCombatDeferred() == true)
          MockState.combat = false; MockState.restricted = {}

          OS.TestMode.SetEnabled(true)
          OS.Driver.Open("Orgrimmar", 15000, 3, "")
          -- While in TestMode + combat, BroadcastShift/CloseShift must NOT arm live combat deferred state
          OS.db.rider.favs["testlock alpha"] = true
          OS.db.rider.letDown["testlock alpha"] = OS.Epoch()
          OS.db.rider.freeCooldown["testlock alpha"] = OS.Epoch() + 600
          OS.Block.Add("Testlock Alpha", "driver", "syn")
          OS.Block.Add("Test Rider", "rider", "syn")

          -- Disable TestMode while in combat and OpenSummonH unjoined
          MockState.channels["OpenSummonH"] = nil; MockState.channelById[7] = nil
          MockState.combat = true; MockState.restricted[0] = true
          OS.TestMode.SetEnabled(false)

          assert(type(OS.Driver.tradeState) == "table" and OS.Driver.tradeState.open == false and OS.Driver.tradeState.reqId == nil,
            "TestMode.SetEnabled(false) must keep OS.Driver.tradeState as non-nil shape")
          OS.FireWowEvent("TRADE_MONEY_CHANGED")
          OS.FireWowEvent("TRADE_CLOSED")
          OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")

          assert(OS.AdapterHost.HasCombatDeferred() == false, "TestMode.SetEnabled(false) must clear combat-deferred broadcast/close flags")
          assert(OS.db.rider.favs["testlock alpha"] == nil and OS.db.rider.favs["real lock"] == true, "Must purge synthetic favs and preserve real favs")
          assert(OS.db.rider.letDown["testlock alpha"] == nil and OS.db.rider.letDown["real lock"] ~= nil, "Must purge synthetic letDown and preserve real")
          assert(OS.db.rider.freeCooldown["testlock alpha"] == nil and OS.db.rider.freeCooldown["real lock"] ~= nil, "Must purge synthetic freeCooldown and preserve real")
          assert(OS.Block.Get("Testlock Alpha") == nil and OS.Block.Get("Test Rider") == nil and OS.Block.Get("Real Blocked") ~= nil,
            "Must purge synthetic blocklist entries and preserve real blocklist")
          assert(OS.Rider.GetRideBounty() ~= nil and OS.Rider.GetRideBounty().place == "Everlook",
            "TestMode.SetEnabled(false) must preserve live non-testMode bounty")
          assert(OS.TestMode.HasPendingRejoin() == true, "Combat disable of TestMode must arm pending rejoin")

          -- Exit combat -> FlushPendingRejoin rejoins OpenSummonH cleanly
          MockState.combat = false; MockState.restricted = {}
          OS.FireWowEvent("PLAYER_REGEN_ENABLED")
          assert(OS.TestMode.HasPendingRejoin() == false and MockState.channels["OpenSummonH"] ~= nil,
            "Combat exit after TestMode.SetEnabled(false) must rejoin live channels")
        `,
          "17c TestMode.SetEnabled(false) invariants & combat-deferred rejoin"
        );
      });

      // 17d. Price bait-and-switch, late A~, malformed A~, role-mismatch blocklist, -Unknown realm, Nine Spirits/Nine-Spirits Merge & cross-realm unblock
      runSub("17d", () => {
        const L4 = createLuaState();
        runLua(
          L4,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.MainWindow.Create()

          -- 1) 0c QR driver booked normally sets freePromised=true and rejects A~50g bait-and-switch
          OS.AdapterHost.ReportDriver("native", { name = "Bait Lock", dest = "Orgrimmar", price = 0, state = "open", seats = 3, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
          local baitDrv = OS.AdapterHost.GetDrivers("Orgrimmar")[1]
          assert(OS.Rider.BookDriver(baitDrv) == true and OS.Rider.active.freePromised == true)
          local baitId = OS.Rider.active.id
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "A~1~" .. baitId .. "~500000~10", "WHISPER", "Bait Lock")
          assert(OS.Rider.active == nil, "0c QR booked normally must reject A~50g bait-and-switch")

          -- 2) Late A~ after ingroup must be rejected (price unchanged, ride intact)
          OS.AdapterHost.ClearSightings()
          OS.AdapterHost.ReportDriver("native", { name = "Late Lock", dest = "Orgrimmar", price = 20000, state = "open", seats = 3, faction = "H" })
          assert(OS.Rider.BookDriver(OS.AdapterHost.GetDrivers("Orgrimmar")[1]) == true)
          local lateId = OS.Rider.active.id
          MockState.inGroup = true
          MockState.groupMembers = { { unit = "party1", name = "Late Lock", connected = true } }
          OS.FireWowEvent("GROUP_ROSTER_UPDATE")
          assert(OS.Rider.active and OS.Rider.active.stage == "ingroup" and OS.Rider.active.priceVerified == false)
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "A~1~" .. lateId .. "~10000~5", "WHISPER", "Late Lock")
          assert(OS.Rider.active ~= nil and OS.Rider.active.price == 20000 and OS.Rider.active.priceVerified == false,
            "Late A~ after stage>=ingroup must be ignored")
          MockState.inGroup = false; MockState.groupMembers = {}
          OS.Rider.Cancel()

          -- 3) Malformed A~"" / A~-1 preserves Paid QR (still requested, price unchanged)
          OS.AdapterHost.ClearSightings()
          OS.AdapterHost.ReportDriver("native", { name = "PaidQr Lock", dest = "Orgrimmar", price = 20000, state = "open", seats = 3, queue = 0, quickRide = true, driverClass = "WARLOCK", driverLevel = 60, faction = "H" })
          assert(OS.Rider.QuickRideLocation("orgrimmar", 20000) == true)
          local pqrId = OS.Rider.active.id
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "A~1~" .. pqrId .. "~~10", "WHISPER", "PaidQr Lock")
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "A~1~" .. pqrId .. "~-1~10", "WHISPER", "PaidQr Lock")
          assert(OS.Rider.active ~= nil and OS.Rider.active.status == "requested" and OS.Rider.active.price == 20000 and OS.Rider.active.priceVerified == false,
            "Malformed A~'' and A~-1 must preserve Paid QR without accepting or wiping price")
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "A~1~" .. pqrId .. "~20000~10", "WHISPER", "PaidQr Lock")
          assert(OS.Rider.active.status == "accepted" and OS.Rider.active.priceVerified == true and OS.Rider.active.price == 20000)
          OS.Rider.Cancel()

          -- 4) Role-mismatch blocklist: "rider"-blocked player is still bookable as driver and accepts A~ & invite
          OS.AdapterHost.ClearSightings()
          assert(OS.Block.Add("DualRole Lock", "rider", "bad rider") == true)
          OS.AdapterHost.ReportDriver("native", { name = "DualRole Lock", dest = "Orgrimmar", price = 20000, state = "open", seats = 2, faction = "H" })
          local drList = OS.AdapterHost.GetDrivers("Orgrimmar")
          assert(#drList == 1 and drList[1].name == "DualRole Lock", "rider-blocked player must still appear as driver")
          assert(OS.Rider.BookDriver(drList[1]) == true, "rider-blocked player must still be bookable as driver")
          local drId = OS.Rider.active.id
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "A~1~" .. drId .. "~20000~10", "WHISPER", "DualRole Lock")
          assert(OS.Rider.active.status == "accepted", "A~ from rider-blocked driver must be accepted")
          OS.db.rider.autoAcceptInvite = false
          OS.FireWowEvent("PARTY_INVITE_REQUEST", "DualRole Lock")
          assert(OS.Rider.pendingInviteFrom == "DualRole Lock", "PARTY_INVITE_REQUEST from rider-blocked driver must not be dropped")
          OS.db.rider.autoAcceptInvite = true
          OS.Rider.Cancel()

          -- 5) -Unknown realm strip + Nine Spirits / Nine-Spirits Merge dedupe + cross-realm unblock on target realm
          assert(OS.CleanName("BadGuy-Unknown") == "BadGuy" and OS.Key("BadGuy-Unknown") == "badguy",
            "StripOwnRealm must strip -Unknown suffix, got " .. tostring(OS.Key("BadGuy-Unknown")))

          MockState.realm = "EU-PvE"
          assert(OS.Block.Add("CrossGuy-US-PvP", "driver", "xrealm") == true)
          assert(OS.db.blocklist["crossguy-uspvp"] ~= nil)
          MockState.realm = "US-PvP"
          OS.MainWindow.ShowTab("blocklist")
          local bp = OS.MainWindow.panels.blocklist
          local xBtn = nil
          for i = 1, #bp.rows do
            if bp.rows[i]:IsShown() and bp.rows[i].unblockBtn.entryKey == "crossguy-uspvp" then xBtn = bp.rows[i].unblockBtn; break end
          end
          assert(xBtn ~= nil, "Blocklist row must preserve entryKey for cross-realm unblock")
          xBtn._scripts["OnClick"](xBtn)
          assert(OS.db.blocklist["crossguy-uspvp"] == nil, "Cross-realm unblock must succeed on target realm")

          MockState.realm = ""
          local mRealmless = OS.FairSort.Merge({
            native   = { ["nine spirits"] = { adapterId = "native",   key = "nine spirits", name = "Nine Spirits", dest = "Orgrimmar", price = 20000, ts = 1000, faction = "H", readOnly = false } },
            sumunion = { ["nine-spirits"] = { adapterId = "sumunion", key = "nine-spirits", name = "Nine-Spirits", dest = "Orgrimmar", price = 20000, ts = 1000, faction = "H", readOnly = false } },
          }, "H")
          assert(#mRealmless == 1 and #mRealmless[1].sources == 2,
            "Nine Spirits and Nine-Spirits must dedupe to 1 merged entry, got " .. #mRealmless)
        `,
          "17d Price spoof, role-mismatch blocklist & identity"
        );
      });

      // 17e. SummonersUnion TSU/pacer races: rapid Open->Close self-echo, GUILD 1~S~off ArmAdv(4), CancelPendingReq, CancelPendingOk on Close/Decline/Logout
      runSub("17e", () => {
        const L5 = createLuaState(`
          C_AddOns = { IsAddOnLoaded = function(n) return n == "TheSummonersUnion" end }
          function IsAddOnLoaded(n) return n == "TheSummonersUnion" end
        `);
        runLua(
          L5,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.AdapterHost.SetEnabled("native", false)
          OS.AdapterHost.SetEnabled("wuber", false)
          OS.AdapterHost.SetEnabled("wyft", false)
          local su = OS.AdapterHost.Get("sumunion")

          local function CountSu(fn)
            local n = 0
            for i = 1, #MockState.sentAddon do
              local m = MockState.sentAddon[i]
              if m.prefix == "SUMUNION" and (not fn or fn(m)) then n = n + 1 end
            end
            return n
          end

          -- 1) Rapid Open->Close self-echo preserves 1~S~off and tsuConflict==false
          MockState.time = 2000
          MockState.sentAddon = {}
          OS.Driver.Open("Orgrimmar", 50000, 3, "FastClose")
          assert(CountSu(function(m) return m.msg == "1~S~on~50000~60~Orgrimmar~FastClose" end) == 1)
          MockState.time = 2000.2
          OS.Driver.Close()
          MockState.time = 2000.4
          su.HandleMessage("1~S~on~50000~60~Orgrimmar~FastClose", "CHANNEL", "Test Warlock", "SummonersUnion")
          assert(su.ReachFacts().tsuConflict == false, "Own recent 1~S~on~ echo after Close must NOT set tsuConflict=true")
          MockState.time = 2001.8
          OS.RunTickers()
          assert(CountSu(function(m) return m.msg == "1~S~off" end) == 1,
            "Own 1~S~on~ echo after Close must preserve queued 1~S~off until pacer drains")

          -- 2) TSU GUILD 1~S~off defers ArmAdv(4) instead of immediate SyncAdv()
          MockState.time = 2040
          OS.Driver.Open("Orgrimmar", 50000, 3, "GuildOff")
          su.HandleMessage("1~S~on~40000~60~Orgrimmar~TSU", "CHANNEL", "Test Warlock", "SummonersUnion")
          assert(su.ReachFacts().tsuConflict == true)
          MockState.time = 2075
          MockState.sentAddon = {}
          su.HandleMessage("1~S~off", "GUILD", "Test Warlock")
          assert(su.ReachFacts().tsuConflict == false, "TSU GUILD 1~S~off must clear tsuConflict")
          assert(CountSu(function(m) return m.msg:sub(1, 7) == "1~S~on~" end) == 0, "GUILD 1~S~off must NOT emit immediate 1~S~on~")
          MockState.time = 2078
          OS.RunTickers()
          assert(CountSu(function(m) return m.msg:sub(1, 7) == "1~S~on~" end) == 0, "ArmAdv(4) must still defer at +3s")
          MockState.time = 2079.5
          OS.RunTickers()
          assert(CountSu(function(m) return m.msg:sub(1, 7) == "1~S~on~" end) == 1, "ArmAdv(4) must emit 1~S~on~ after 4s")
          OS.Driver.Close()
          MockState.time = 2082; OS.RunTickers()

          -- 3) CancelPendingReq drops queued req: on cancel and allows immediate re-book
          C_AddOns = nil; IsAddOnLoaded = nil
          MockState.time = 2120
          MockState.sentAddon = {}
          assert(su:SendAccept("BurnPacer", "Brn001") == true)
          assert(CountSu() == 1)
          MockState.time = 2120.2
          assert(OS.Rider.BookDriver({ name = "Su QueuedA", dest = "Orgrimmar", price = 20000, state = "open", adapterId = "sumunion" }) == true)
          assert(CountSu(function(m) return m.msg:sub(1, 8) == "1~S~req~" end) == 0, "req: must be queued in wQ inside 1.2s pacer")
          OS.Rider.Cancel()
          MockState.time = 2122
          OS.RunTickers()
          assert(CountSu(function(m) return m.msg:sub(1, 8) == "1~S~req~" end) == 0, "CancelPendingReq must drop queued req: before drain")
          assert(OS.Rider.BookDriver({ name = "Su QueuedA", dest = "Orgrimmar", price = 20000, state = "open", adapterId = "sumunion" }) == true,
            "CancelPendingReq must clear lastReq so immediate re-book succeeds")
          assert(CountSu(function(m) return m.msg:sub(1, 8) == "1~S~req~" end) == 1)
          OS.Rider.Cancel()

          -- 4) Decline / Close / PLAYER_LOGOUT cancel queued 1~S~ok
          MockState.time = 2200
          OS.db.driver.autoInvite = true
          OS.Driver.Open("Orgrimmar", 50000, 3, "OkCancel")
          MockState.sentAddon = {}
          -- Burn pacer with Open (already sent at 2200) -> incoming requests queue 1~S~ok in wQ!
          OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~req~Tanaris", "WHISPER", "Su OkDec")
          OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~req~Tanaris", "WHISPER", "Su OkCls")
          assert(#OS.Driver.queue == 2 and CountSu(function(m) return m.msg == "1~S~ok" end) == 0)
          OS.Driver.Decline(OS.Driver.queue[1].id, "busy")
          OS.Driver.Close()
          MockState.time = 2205
          OS.RunTickers()
          assert(CountSu(function(m) return m.msg == "1~S~ok" end) == 0, "Decline & Close must cancel queued 1~S~ok whispers")

          MockState.time = 2240
          OS.Driver.Open("Orgrimmar", 50000, 3, "OkLogout")
          MockState.sentAddon = {}
          OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~req~Tanaris", "WHISPER", "Su OkLog")
          assert(#OS.Driver.queue == 1 and CountSu(function(m) return m.msg == "1~S~ok" end) == 0)
          OS.FireWowEvent("PLAYER_LOGOUT")
          MockState.time = 2245
          OS.RunTickers()
          assert(CountSu(function(m) return m.msg == "1~S~ok" end) == 0, "PLAYER_LOGOUT must cancel queued 1~S~ok whispers")
        `,
          "17e SummonersUnion TSU/pacer races & CancelPendingReq/Ok"
        );
      });

      // 17f. Driver direct CHANNEL_START portal, PreClick/PostClick & queue switch, seatsMode=="manual" prune/clamp
      runSub("17f", () => {
        const L6 = createLuaState();
        runLua(
          L6,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.MainWindow.Create()

          -- 1) Direct CHANNEL_START before OnSummonClicked preserves "portal" across CHANNEL_STOP
          OS.Driver.Open("Orgrimmar", 50000, 3, "")
          OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~req~Tanaris", "WHISPER", "Portal Rider")
          local prId = OS.Driver.queue[1].id
          MockState.inGroup = true
          MockState.groupMembers = { { unit = "party1", name = "Portal Rider", connected = true } }
          OS.FireWowEvent("GROUP_ROSTER_UPDATE")
          assert(OS.Driver.queue[1].stage == "joined")
          OS.FireWowEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Ritual of Summoning", 698)
          assert(OS.Driver.OnSummonClicked(prId) == true)
          assert(OS.Driver.queue[1].stage == "portal", "Direct CHANNEL_START must set stage='portal', got " .. tostring(OS.Driver.queue[1].stage))
          OS.FireWowEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Ritual of Summoning", 698)
          assert(OS.Driver.queue[1].stage == "portal", "CHANNEL_STOP after direct CHANNEL_START must NOT revert portal to joined")
          OS.Driver.MarkDone(prId)

          -- 2) PreClick + queue switch clears stale pendingSummonReqId & PostClick does not re-arm
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~PreRaA~Orgrimmar~50000~~0.3.4~", "WHISPER", "Rider One")
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~PreRbB~Orgrimmar~50000~~0.3.4~", "WHISPER", "Rider Two")
          MockState.groupMembers = {
            { unit = "party1", name = "Rider One", connected = true },
            { unit = "party2", name = "Rider Two", connected = true },
          }
          OS.FireWowEvent("GROUP_ROSTER_UPDATE")
          OS.Driver.OnSummonClicked("PreRaA")
          assert(OS.Driver.pendingSummonReqId == "PreRaA")

          -- Click Rider Two row in QueueDrawer -> clears stale pendingSummonReqId & binds CastButton to PreRbB
          local dr = OS.MainWindow.miniHud.queueDrawer
          local r2Row = (dr.rows[1].reqId == "PreRbB") and dr.rows[1] or dr.rows[2]
          assert(r2Row and r2Row.reqId == "PreRbB")
          r2Row._scripts["OnClick"](r2Row)
          assert(OS.Driver.pendingSummonReqId == nil, "Selecting another queue row must clear stale pendingSummonReqId")
          local cb = OS.MainWindow.castBtn
          assert(cb.boundReqId == "PreRbB" and cb.actionMode == "summon")

          -- PreClick arms PreRbB -> UNIT_SPELLCAST_START consumes it -> PostClick sees castingReqId==PreRbB & does NOT re-arm
          cb._scripts["PreClick"](cb, "LeftButton", false)
          assert(OS.Driver.pendingSummonReqId == "PreRbB")
          OS.FireWowEvent("UNIT_SPELLCAST_START", "player", "Ritual of Summoning", 698)
          assert(OS.Driver.castingReqId == "PreRbB" and OS.Driver.pendingSummonReqId == nil)
          assert(OS.Driver.queue[1].stage == "joined" and OS.Driver.queue[2].stage == "summoning",
            "PreClick must attribute cast to Rider Two (not stale Rider One)")
          cb._scripts["PostClick"](cb, "LeftButton", false)
          assert(OS.Driver.pendingSummonReqId == nil, "PostClick after PreClick+OnSpellcastBegin must NOT re-arm pendingSummonReqId")

          -- 3) seatsMode=="manual" prunes expired invites & clamps to party/raid cap
          OS.Driver.SetSeatsMode("manual")
          OS.Driver.SetSeats(4)
          -- Party 3/5 (player + 2 party members) -> clamp manual=4 to 2
          assert(OS.Driver.ComputeSeats() == 2, "3/5 party must clamp manual=4 to 2, got " .. tostring(OS.Driver.ComputeSeats()))
          -- Expired pending invite pruned during ComputeSeats() in manual mode
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~ExpInv~Orgrimmar~50000~~0.3.4~", "WHISPER", "Expired Invitee")
          assert(OS.Driver.pendingInvites["expired invitee"] ~= nil)
          MockState.time = MockState.time + 65
          assert(OS.Driver.ComputeSeats() == 2)
          assert(OS.Driver.pendingInvites["expired invitee"] == nil, "manual seatsMode must still prune expired pendingInvites")
          local expE = nil
          for i = 1, #OS.Driver.queue do if OS.Driver.queue[i].id == "ExpInv" then expE = OS.Driver.queue[i] end end
          assert(expE and expE.stage == "accepted", "Pruned expired invite must revert invited -> accepted")

          -- 40/40 raid -> manual=5 clamps to 0
          MockState.inGroup = false; MockState.inRaid = true
          MockState.groupMembers = {}
          for i = 1, 40 do MockState.groupMembers[i] = { unit = "raid" .. i, name = "Raider" .. i, connected = true } end
          OS.Driver.SetSeats(5)
          assert(OS.Driver.ComputeSeats() == 0, "40/40 raid must clamp manual seats to 0, got " .. tostring(OS.Driver.ComputeSeats()))
          MockState.inRaid = false; MockState.groupMembers = {}
          OS.Driver.Close()
        `,
          "17f Driver CHANNEL_START portal, PreClick/PostClick & manual seats"
        );
      });

      // 17g. Rider rh.dismissBtn (keeping rh.cancelBtn hidden!), S~gift, pre-paid re-summon, PARTY_INVITE_CANCEL <=2s defer vs +15s sync, /reload Free QR 90s & acceptedAt
      runSub("17g-1", () => {
        const L7a = createLuaState(`MockState.zone = "Mulgore"`);
        runLua(
          L7a,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.MainWindow.Create()

          -- 1) Paid arrived: rh.cancelBtn stays hidden, rh.dismissBtn shows & calls EndRide(); banner actionBtn says Dismiss
          OS.AdapterHost.ReportDriver("native", { name = "PaidArr Lock", dest = "Orgrimmar", price = 50000, state = "open", seats = 2, faction = "H" })
          assert(OS.Rider.BookDriver(OS.AdapterHost.GetDrivers("Orgrimmar")[1]) == true)
          local rh = OS.MainWindow.riderHud
          OS.FireWowEvent("CONFIRM_SUMMON")
          OS.Rider.AcceptPendingSummon()
          MockState.zone = "Orgrimmar"
          OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
          assert(OS.Rider.active and OS.Rider.active.stage == "arrived")
          assert(not rh.cancelBtn:IsShown() and rh.dismissBtn:IsShown(),
            "Paid arrived RiderHud must keep cancelBtn hidden and show dismissBtn")
          OS.MainWindow.ShowTab("ride")
          local ba = OS.MainWindow.panels.ride.banner.actionBtn
          assert(ba:IsShown() and ba.text:GetText() == "Dismiss", "Ride banner actionBtn must show Dismiss at arrived")
          OS.MainWindow.Toggle()
          rh.dismissBtn._scripts["OnClick"](rh.dismissBtn)
          assert(OS.Rider.active == nil and not rh:IsShown(), "Clicking rh.dismissBtn must call EndRide() and clear ride")

          -- 2) S~gift sets gifted=true & PriceZeroLabel=="Free"
          MockState.zone = "Mulgore"
          assert(OS.Rider.BookDriver(OS.AdapterHost.GetDrivers("Orgrimmar")[1]) == true)
          local giftId = OS.Rider.active.id
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "S~1~" .. giftId .. "~gift", "WHISPER", "PaidArr Lock")
          assert(OS.Rider.active.price == 0 and OS.Rider.active.gifted == true and OS.Rider.PriceZeroLabel(OS.Rider.active) == "Free",
            "S~gift must set price=0, gifted=true and PriceZeroLabel=='Free'")
          assert(rh.infoText:GetText():find("(Free)", 1, true), "Gifted RiderHud must display (Free)")
          OS.Rider.Cancel()

          -- 3) Pre-paid stage=="paid" before arrivalSent unlocks S~failed + CONFIRM_SUMMON re-summon
          MockState.zone = "Mulgore"
          assert(OS.Rider.BookDriver(OS.AdapterHost.GetDrivers("Orgrimmar")[1]) == true)
          local preId = OS.Rider.active.id
          MockState.inGroup = true
          MockState.groupMembers = { { unit = "party1", name = "PaidArr Lock", connected = true } }
          OS.FireWowEvent("GROUP_ROSTER_UPDATE")
          MockState.npcName = "PaidArr Lock"
          OS.FireWowEvent("TRADE_SHOW")
          MockState.playerTradeMoney = 50000
          OS.FireWowEvent("UI_INFO_MESSAGE", 1, "Trade complete.")
          OS.FireWowEvent("TRADE_CLOSED")
          assert(OS.Rider.active.paid == true and OS.Rider.active.arrivalSent == false)
          -- First summon attempt promotes pre-paid ride to stage=="paid" (B-26) while still in Mulgore (arrivalSent==false)
          OS.FireWowEvent("CONFIRM_SUMMON")
          OS.Rider.AcceptPendingSummon()
          assert(OS.Rider.active.stage == "paid" and OS.Rider.active.paid == true and OS.Rider.active.arrivalSent == false)
          -- Now summon fails or needs re-summon before arrivalSent -> S~failed + CONFIRM_SUMMON must be unlocked!
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "S~1~" .. preId .. "~failed", "WHISPER", "PaidArr Lock")
          assert(OS.Rider.active.stage == "failed", "Pre-paid ride before arrivalSent must handle S~failed")
          OS.FireWowEvent("CONFIRM_SUMMON")
          assert(OS.Rider.pendingSummon == true, "Pre-paid ride before arrivalSent must accept CONFIRM_SUMMON")
          OS.Rider.AcceptPendingSummon()
          assert(OS.Rider.active.stage == "paid", "B-26: AcceptPendingSummon on pre-paid ride must keep stage='paid'")
          -- Also verify CONFIRM_SUMMON directly while stage=="paid" and not arrivalSent works without S~failed
          OS.FireWowEvent("CONFIRM_SUMMON")
          assert(OS.Rider.pendingSummon == true, "Pre-paid stage=='paid' before arrivalSent must accept direct re-summon CONFIRM_SUMMON")
          OS.Rider.AcceptPendingSummon()
          MockState.zone = "Orgrimmar"
          OS.FireWowEvent("ZONE_CHANGED_NEW_AREA")
          assert(OS.Rider.active.arrivalSent == true and OS.Rider.active.stage == "paid")
          OS.Rider.EndRide()
          MockState.inGroup = false; MockState.groupMembers = {}; MockState.npcName = nil; MockState.playerTradeMoney = 0

          -- 4) PARTY_INVITE_CANCEL <=2s defer after AcceptGroup vs +15s sync failover
          OS.AdapterHost.ClearSightings()
          MockState.zone = "Mulgore"
          OS.AdapterHost.ReportDriver("sumunion", { name = "Su Inv1", dest = "Orgrimmar", price = 30000, state = "open", faction = "H", driverLevel = 60 })
          OS.AdapterHost.ReportDriver("sumunion", { name = "Su Inv2", dest = "Orgrimmar", price = 30000, state = "open", faction = "H", driverLevel = 60 })
          OS.db.rider.autoAcceptInvite = false
          assert(OS.Rider.QuickBookLocation("orgrimmar") == true)
          local d1 = OS.Rider.active.driver
          local d2 = (d1 == "Su Inv1") and "Su Inv2" or "Su Inv1"
          OS.FireWowEvent("PARTY_INVITE_REQUEST", d1)
          AcceptGroup()
          MockState.time = MockState.time + 0.5
          OS.FireWowEvent("PARTY_INVITE_CANCEL")
          assert(OS.Rider.active ~= nil and OS.Rider.active.driver == d1,
            "PARTY_INVITE_CANCEL <=2s after AcceptGroup must defer 1s instead of failing over synchronously")
          MockState.time = MockState.time + 1.2
          OS.RunTickers()
          assert(OS.Rider.active ~= nil and OS.Rider.active.driver == d2,
            "Deferred PARTY_INVITE_CANCEL must fail over to next candidate after 1s if not in group")

          -- Verify +15s (outside 2s window) still fails over synchronously
          OS.AdapterHost.ReportDriver("sumunion", { name = "Su Inv3", dest = "Orgrimmar", price = 30000, state = "open", faction = "H", driverLevel = 60 })
          OS.Rider.Cancel()
          MockState.time = MockState.time + 130
          assert(OS.Rider.QuickBookLocation("orgrimmar") == true)
          local s1 = OS.Rider.active.driver
          OS.FireWowEvent("PARTY_INVITE_REQUEST", s1)
          AcceptGroup()
          MockState.time = MockState.time + 15
          OS.FireWowEvent("PARTY_INVITE_CANCEL")
          assert(OS.Rider.active ~= nil and OS.Rider.active.driver ~= s1,
            "PARTY_INVITE_CANCEL at +15s (>2s after AcceptGroup) must fail over synchronously")
          OS.Rider.Cancel()
        `,
          "17g-1 Rider HUD dismissBtn, S~gift, pre-paid re-summon & PARTY_INVITE_CANCEL defer"
        );
      });

      // 17g-2: /reload restores Free QR 90s timer & SUMUNION acceptedAt remaining window
      runSub("17g-2", () => {
        const L7b = createLuaState(`
          MockState.zone = "Mulgore"
          MockState.summonTimeLeft = 0
          OpenSummonDB = {
            schemaVersion = 2,
            rider = {
              activeByChar = {
                ["test warlock@eu-pve"] = {
                  id = "FqrRld", driver = "FreeQr Lock", rawDriver = "FreeQr Lock", driverKey = "freeqr lock",
                  adapterId = "native", dest = "Orgrimmar", price = 0, requestedPrice = 0,
                  priceVerified = true, isQuickRide = true, freePromised = true,
                  status = "accepted", stage = "ingroup",
                  epochTs = 1735499940, acceptedAt = 1735499950, expiresAt = 1735500600, crewKeys = {},
                },
              },
            },
          }
        `);
        runLua(
          L7b,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          assert(OS.Rider.active ~= nil and OS.Rider.active.id == "FqrRld")
          MockState.time = MockState.time + 35
          OS.RunTickers()
          assert(OS.Rider.active ~= nil, "Reloaded Free QR 90s timer (40s left) must stay alive at +35s")
          MockState.time = MockState.time + 7
          OS.RunTickers()
          assert(OS.Rider.active == nil, "Reloaded Free QR 90s timer must expire after remaining 40s")
        `,
          "17g-2 /reload Free QR 90s timer"
        );
      });

      runSub("17g-3", () => {
        const L7c = createLuaState(`
          MockState.zone = "Mulgore"
          MockState.summonTimeLeft = 0
          OpenSummonDB = {
            schemaVersion = 2,
            rider = {
              activeByChar = {
                ["test warlock@eu-pve"] = {
                  id = "SuAccR", driver = "Su AccLock", rawDriver = "Su AccLock", driverKey = "su acclock",
                  adapterId = "sumunion", dest = "Orgrimmar", price = 30000, requestedPrice = 30000,
                  priceVerified = true, isQuickRide = false,
                  status = "accepted", stage = "accepted",
                  epochTs = 1735499965, acceptedAt = 1735499990, expiresAt = 1735500600, crewKeys = {},
                },
              },
            },
          }
        `);
        runLua(
          L7c,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          assert(OS.Rider.active ~= nil and OS.Rider.active.id == "SuAccR")
          -- acceptedAt was 10s ago -> 55s remaining (NOT 65-35=30s from epochTs!)
          MockState.time = MockState.time + 35
          OS.RunTickers()
          assert(OS.Rider.active ~= nil, "Reloaded SUMUNION acceptedAt window (55s left) must stay alive at +35s")
          MockState.time = MockState.time + 22
          OS.RunTickers()
          assert(OS.Rider.active == nil, "Reloaded SUMUNION acceptedAt window must expire after 55s")
        `,
          "17g-3 /reload SUMUNION acceptedAt window"
        );
      });

      // 17h. Faction flip H->A (clears all 3 buckets + refreshes WMP/MinimapButton), CHANNEL_FULL 12/20 vs ERR_TOO_MANY_CHAT_CHANNELS 10/10, MainWindow non-combat IsRestricted macrotext clear
      runSub("17h", () => {
        const L8 = createLuaState(`
          ERR_TOO_MANY_CHAT_CHANNELS = "You have reached the maximum number of channels."
        `);
        runLua(
          L8,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.MainWindow.Create()

          -- 1) Faction flip H->A clears all 3 buckets and refreshes WorldMapPins & MinimapButton
          local fakeChild = CreateFrame("Frame", nil, UIParent)
          fakeChild:SetSize(1000, 500)
          WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
          WorldMapFrame.ScrollContainer = { Child = fakeChild }
          WorldMapFrame.GetMapID = function() return 1454 end
          WorldMapFrame:Show()

          OS.AdapterHost.ReportDriver("native",   { name = "Horde Nat", dest = "Orgrimmar", mapID = 1454, x = 0.5, y = 0.4, price = 20000, state = "open", seats = 2, faction = "H" })
          OS.AdapterHost.ReportDriver("wuber",    { name = "Horde Wub", dest = "Orgrimmar", mapID = 1454, x = 0.5, y = 0.4, price = 20000, state = "open", seats = 2, faction = "H" })
          OS.AdapterHost.ReportDriver("sumunion", { name = "Horde Su",  dest = "Orgrimmar", mapID = 0,    x = 0,   y = 0,   price = 20000, state = "open", faction = "H", driverLevel = 60 })
          OS.WorldMapPins.Refresh()
          OS.MinimapButton.Refresh()
          assert(OS.WorldMapPins.pins[1]:IsShown() and OS.MinimapButton.button.badge:IsShown() and OS.MinimapButton.button.badgeText:GetText() == "3")

          MockState.faction = "Alliance"
          OS.FireWowEvent("PLAYER_ENTERING_WORLD")
          MockState.time = MockState.time + 1.2
          OS.RunTickers()
          assert(OS.AdapterHost.GetSightingCount("native") == 0 and OS.AdapterHost.GetSightingCount("wuber") == 0 and OS.AdapterHost.GetSightingCount("sumunion") == 0,
            "Faction flip H->A must clear all 3 adapter buckets")
          assert(not OS.WorldMapPins.pins[1]:IsShown(), "Faction flip H->A must refresh WorldMapPins and hide stale Horde pins")
          assert(not OS.MinimapButton.button.badge:IsShown(), "Faction flip H->A must refresh MinimapButton badge")
          WorldMapFrame:Hide(); WorldMapFrame = nil
          MockState.faction = "Horde"
          OS.FireWowEvent("PLAYER_ENTERING_WORLD")

          -- 2) CHANNEL_FULL at 12/20 leaves OS.channelCap==20; ERR_TOO_MANY_CHAT_CHANNELS at 10/10 clamps to 10
          local na, su = OS.AdapterHost.Get("native"), OS.AdapterHost.Get("sumunion")
          MockState.channels = {}; MockState.channelById = {}
          for i = 1, 12 do
            local nm = (i == 1) and "General" or ((i == 2) and "Trade" or ("FillCh" .. i))
            MockState.channels[nm] = i; MockState.channelById[i] = nm
          end
          assert(OS.GetChannelSlotStats().count == 12 and OS.channelCap == 20)
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "CHANNEL_FULL", "", "", "OpenSummonH", "", "", 0, 0, "OpenSummonH")
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "CHANNEL_FULL", "", "", "SummonersUnion", "", "", 0, 0, "SummonersUnion")
          assert(OS.channelCap == 20 and na.ReachFacts().channelCapHit == false and su.ReachFacts().channelCapHit == false,
            "CHANNEL_FULL at 12/20 must leave OS.channelCap==20, got " .. tostring(OS.channelCap))
          assert(na.ReachFacts().refusedReason == "CHANNEL_FULL" and su.ReachFacts().refusedReason == "CHANNEL_FULL")

          na.ClearRefusal(); su.ClearRefusal()
          MockState.channels["FillCh11"] = nil; MockState.channelById[11] = nil
          MockState.channels["FillCh12"] = nil; MockState.channelById[12] = nil
          assert(OS.GetChannelSlotStats().count == 10)
          OS.FireWowEvent("CHAT_MSG_SYSTEM", ERR_TOO_MANY_CHAT_CHANNELS)
          assert(OS.channelCap == 10 and na.ReachFacts().channelCapHit == true and su.ReachFacts().channelCapHit == true,
            "ERR_TOO_MANY_CHAT_CHANNELS at 10/10 must clamp OS.channelCap to 10, got " .. tostring(OS.channelCap))
          OS.channelCap = 20; na.ClearRefusal(); su.ClearRefusal()

          -- 3) MainWindow non-combat IsRestricted clears CastButton macrotext & shows Paused (restricted)
          MockState.channels["OpenSummonH"] = 7; MockState.channelById[7] = "OpenSummonH"
          OS.Driver.Open("Orgrimmar", 50000, 3, "")
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "R~1~ResMac~Orgrimmar~50000~~0.3.4~", "WHISPER", "Res Rider")
          MockState.inGroup = true
          MockState.groupMembers = { { unit = "party1", name = "Res Rider", connected = true } }
          OS.FireWowEvent("GROUP_ROSTER_UPDATE")
          local cb = OS.MainWindow.castBtn
          assert(cb:GetAttribute("macrotext"):find("Ritual of Summoning", 1, true) and cb.actionMode == "summon")

          MockState.combat = false; MockState.restricted[3] = true
          OS.FireWowEvent("ADDON_RESTRICTION_STATE_CHANGED")
          assert(cb:GetAttribute("macrotext") == "", "Non-combat IsRestricted must clear CastButton macrotext")
          assert(cb.boundReqId == nil and cb.actionMode == "idle" and cb.text:GetText() == "Paused (restricted)",
            "Non-combat IsRestricted must clear boundReqId/actionMode and set Paused (restricted)")
          assert(cb.combatLabel:IsShown() and cb.combatText:GetText():find("Paused (restricted)", 1, true))

          MockState.restricted = {}
          OS.FireWowEvent("ADDON_RESTRICTION_STATE_CHANGED")
          assert(cb:GetAttribute("macrotext"):find("Ritual of Summoning", 1, true) and cb.actionMode == "summon",
            "Clearing non-combat restriction must restore CastButton macrotext")
          MockState.inGroup = false; MockState.groupMembers = {}
          OS.Driver.Close()
        `,
          "17h Faction flip H->A, CHANNEL_FULL vs ERR_TOO_MANY_CHAT_CHANNELS & non-combat IsRestricted macrotext clear"
        );
      });

      // 17i. Hotfix #1169: lowercase summonersunion detection/HideAddonChannel/CHANNEL_UI_UPDATE, RefreshNetworks failure visibility, RunFix password/cap diagnostics & disabled ghost-slot auto-clear
      runSub("17i", () => {
        const L9 = createLuaState(`
          ERR_TOO_MANY_CHAT_CHANNELS = "You have reached the maximum number of channels."
        `);
        runLua(
          L9,
          `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.MainWindow.Create()
          OS.MainWindow.ShowTab("networks")
          local su = OS.AdapterHost.Get("sumunion")
          local suRow = OS.MainWindow.panels.networks.rows[4]

          -- 1) Lowercase "summonersunion" in GetChannelList() while GetChannelName("SummonersUnion") == 0
          MockState.time = MockState.time + 5
          MockState.channels["SummonersUnion"] = nil; MockState.channelById[6] = nil
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "6. SummonersUnion", "", "", 0, 6, "SummonersUnion")
          assert(su.NeedsManualJoin() == true and suRow.fixBtn:IsShown(), "Manual YOU_LEFT must set needsManualJoin and show Fix")

          MockState.channels["summonersunion"] = 6
          MockState.channelById[6] = "summonersunion"
          assert(GetChannelName("SummonersUnion") == 0, "Mock GetChannelName('SummonersUnion') must be 0 for lowercase slot")
          assert(OS.GetChannelIdByName("SummonersUnion") == 6, "OS.GetChannelIdByName must find lowercase 'summonersunion' in GetChannelList()")
          MockState.joinedAttempts = {}
          assert(OS.JoinChan("SummonersUnion") == 6 and #MockState.joinedAttempts == 0,
            "OS.JoinChan must return existing lowercase channel id 6 without re-joining")
          MockState.removedChannels = {}
          assert(OS.HideAddonChannel("SummonersUnion") == true)
          local hidLower = false
          for i = 1, #MockState.removedChannels do
            if MockState.removedChannels[i].channel == "summonersunion" then hidLower = true; break end
          end
          assert(hidLower, "OS.HideAddonChannel must remove resolved lowercase 'summonersunion' from ChatFrames")

          OS.FireWowEvent("CHANNEL_UI_UPDATE")
          assert(su.NeedsManualJoin() == false and su.ReachFacts().refusedReason == nil,
            "CHANNEL_UI_UPDATE must clear needsManualJoin and refusal once channel is joined")
          assert(not suRow.fixBtn:IsShown(), "CHANNEL_UI_UPDATE must hide Fix button once joined")
          assert(suRow.meta:GetText():find("Ch: SummonersUnion", 1, true),
            "RefreshNetworks must show Ch: SummonersUnion after CHANNEL_UI_UPDATE, got " .. tostring(suRow.meta:GetText()))

          -- 2) RefreshNetworks failure visibility: plain-English Password locked, Blocked by server & Channels full (never blank)
          MockState.channels["summonersunion"] = nil; MockState.channelById[6] = nil
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", "SummonersUnion", "", "", 0, 0, "SummonersUnion")
          OS.MainWindow.RefreshNetworks()
          assert(suRow.meta:GetText():find("Password locked", 1, true),
            "RefreshNetworks must display Password locked, got " .. tostring(suRow.meta:GetText()))
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "NOT_ALLOWED_IN_CHANNEL", "", "", "SummonersUnion", "", "", 0, 0, "SummonersUnion")
          OS.MainWindow.RefreshNetworks()
          assert(suRow.meta:GetText():find("Blocked by server (busy/full)", 1, true) and not suRow.meta:GetText():find("NOT_ALLOWED_IN_CHANNEL", 1, true),
            "RefreshNetworks must display plain-English Blocked by server (busy/full), got " .. tostring(suRow.meta:GetText()))
          local chHealth = OS.AdapterHost.ConnectionHealth()
          local foundSuRow = false
          for i = 1, #chHealth.rows do
            if chHealth.rows[i].adapterId == "sumunion" then
              foundSuRow = true
              assert(chHealth.rows[i].value == "Blocked by server (busy/full)", "ConnectionHealth sumunion value mismatch: " .. tostring(chHealth.rows[i].value))
            end
          end
          assert(foundSuRow, "Expected sumunion row in ConnectionHealth")

          su.ClearRefusal()
          MockState.channels = {}; MockState.channelById = {}
          for i = 1, 10 do
            local nm = (i == 1) and "General" or ((i == 2) and "Trade" or ("CapCh" .. i))
            MockState.channels[nm] = i; MockState.channelById[i] = nm
          end
          OS.FireWowEvent("CHAT_MSG_SYSTEM", ERR_TOO_MANY_CHAT_CHANNELS)
          OS.MainWindow.RefreshNetworks()
          assert(suRow.meta:GetText():find("Channels full", 1, true),
            "RefreshNetworks must display Channels full, got " .. tostring(suRow.meta:GetText()))

          -- 3) Host.RunFix join: password & cap errors report diagnostics WITHOUT opening /join chat
          local function HasPrint(sub)
            for i = 1, #MockState.prints do if MockState.prints[i]:find(sub, 1, true) then return true end end
            return false
          end
          -- Sync cap-full rejection
          MockState.chatOpened = {}; MockState.prints = {}
          local okCap1, errCap1 = OS.AdapterHost.RunFix({ kind = "join", target = "SummonersUnion" })
          assert(not okCap1 and errCap1 == "channel_cap" and #MockState.chatOpened == 0 and HasPrint("Chat channel slots are full"),
            "RunFix at channel cap must fail with channel_cap and never open /join chat")

          -- Async CheckJoinDiag cap hit without opening /join chat
          OS.channelCap = 20; su.ClearRefusal()
          MockState.refusedChannels["SummonersUnion"] = true
          MockState.chatOpened = {}; MockState.prints = {}
          local okCap2, errCap2 = OS.AdapterHost.RunFix({ kind = "join", target = "SummonersUnion" })
          assert(not okCap2 and errCap2 == "manual_join")
          OS.FireWowEvent("CHAT_MSG_SYSTEM", ERR_TOO_MANY_CHAT_CHANNELS)
          MockState.time = MockState.time + 1.6
          OS.RunTickers()
          assert(HasPrint("chat channel limit reached") and #MockState.chatOpened == 0,
            "CheckJoinDiag cap hit must print limit reached and NEVER open /join chat")

          -- Async CheckJoinDiag WRONG_PASSWORD without opening /join chat
          OS.channelCap = 20; su.ClearRefusal()
          MockState.chatOpened = {}; MockState.prints = {}
          OS.AdapterHost.RunFix({ kind = "join", target = "SummonersUnion" })
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", "SummonersUnion", "", "", 0, 0, "SummonersUnion")
          MockState.time = MockState.time + 1.6
          OS.RunTickers()
          assert(HasPrint("password-protected") and #MockState.chatOpened == 0,
            "CheckJoinDiag WRONG_PASSWORD must print password-protected and NEVER open /join chat")

          -- 4) Disabled ghost slot: LeaveChannelByName immediately, then retry join after 0.6s
          OS.channelCap = 20; su.ClearRefusal()
          MockState.refusedChannels["SummonersUnion"] = nil
          MockState.channels["SummonersUnion"] = 11
          MockState.channelById[11] = "SummonersUnion"
          MockState.disabledChannels["SummonersUnion"] = true
          OS.FireWowEvent("CHANNEL_UI_UPDATE")
          assert(OS.IsChannelDisabled("SummonersUnion") == true and OS.GetChannelIdByName("SummonersUnion") == 0,
            "Disabled ghost slot must report IsChannelDisabled==true and GetChannelIdByName==0")
          local origLeave, leftGhost = LeaveChannelByName, {}
          LeaveChannelByName = function(name)
            leftGhost[#leftGhost + 1] = name
            MockState.disabledChannels[name] = nil
            return origLeave(name)
          end
          MockState.joinedAttempts = {}; MockState.chatOpened = {}; MockState.prints = {}
          local okDis, errDis = OS.AdapterHost.RunFix({ kind = "join", target = "SummonersUnion" })
          assert(not okDis and errDis == "manual_join")
          assert(#leftGhost == 1 and leftGhost[1] == "SummonersUnion", "Disabled ghost slot RunFix must call LeaveChannelByName('SummonersUnion')")
          assert(#MockState.joinedAttempts == 0, "Disabled ghost slot must wait 0.6s before retrying join")
          MockState.time = MockState.time + 0.7
          OS.RunTickers()
          assert(#MockState.joinedAttempts == 1 and MockState.joinedAttempts[1] == "SummonersUnion" and OS.GetChannelIdByName("SummonersUnion") > 0,
            "Disabled ghost slot RunFix must retry JoinChan after 0.6s")
          MockState.time = MockState.time + 1.6
          OS.RunTickers()
          assert(HasPrint("Joined channel SummonersUnion.") and #MockState.chatOpened == 0,
            "Disabled ghost slot 2.1s CheckJoinDiag must confirm joined without opening /join")
          LeaveChannelByName = origLeave
        `,
          "17i Hotfix #1169 lowercase channel, CHANNEL_UI_UPDATE, RefreshNetworks & disabled ghost slot RunFix"
        );
      });

      // 17j. Drive queue drawer & incoming chat notice network badges ([NORM][W], [NORM][OS], [NORM][U], [NORM][Whisp], [QUICK][OS])
      runSub("17j", () => {
        const L10 = createLuaState();
        runLua(
          L10,
          `
          local OS = OpenSummon
          local function Strip(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
          local function HasPrintRaw(needle)
            for i = 1, #MockState.prints do
              if Strip(MockState.prints[i]):find(needle, 1, true) then return true end
            end
            return false
          end
          OS.db.driver.autoInvite = false
          OS.db.driver.acceptQuickRides = true
          OS.db.driver.whisperKeyword = "summon"
          OS.db.driver.price = 20000
          OS.Driver.Open("Orgrimmar", 20000, 3, "BadgeTest")
          OS.MainWindow.Create()
          OS.MainWindow.SyncCastButton()
          local dr = OS.MainWindow.miniHud and OS.MainWindow.miniHud.queueDrawer
          assert(dr ~= nil and dr.rows ~= nil, "Queue drawer must be created")

          -- 1) Incoming requests from native, wuber, sumunion, whisper
          MockState.prints = {}
          OS.Emit("RIDE_REQUEST", { id = "BdOs01", rider = "OsRider", adapterId = "native", dest = "Orgrimmar", price = 20000 })
          assert(HasPrintRaw("New [NORM][OS] from OsRider"), "native chat notice must show [NORM][OS]")
          OS.Emit("RIDE_REQUEST", { id = "BdWb01", rider = "WbRider", adapterId = "wuber", dest = "Orgrimmar", price = 20000 })
          assert(HasPrintRaw("New [NORM][W] from WbRider"), "wuber chat notice must show [NORM][W]")
          OS.Emit("RIDE_REQUEST", { id = "BdSu01", rider = "SuRider", adapterId = "sumunion", dest = "Orgrimmar", price = 20000 })
          assert(HasPrintRaw("New [NORM][U] from SuRider"), "sumunion chat notice must show [NORM][U]")
          OS.Emit("RIDE_REQUEST", { id = "BdWh01", rider = "WhRider", adapterId = "whisper", dest = "Orgrimmar", price = 20000 })
          assert(HasPrintRaw("New [NORM][Whisp] from WhRider"), "whisper chat notice must show [NORM][Whisp]")

          OS.MainWindow.SyncCastButton()
          local r1, r2, r3 = Strip(dr.rows[1].text:GetText()), Strip(dr.rows[2].text:GetText()), Strip(dr.rows[3].text:GetText())
          assert(r1:find("[NORM][OS] OsRider", 1, true), "row 1 mismatch: " .. r1)
          assert(r2:find("[NORM][W] WbRider", 1, true), "row 2 mismatch: " .. r2)
          assert(r3:find("[NORM][U] SuRider", 1, true), "row 3 mismatch: " .. r3)
          OS.MainWindow.queueScrollOffset = 1
          OS.MainWindow.SyncCastButton()
          local r4 = Strip(dr.rows[3].text:GetText())
          assert(r4:find("[NORM][Whisp] WhRider", 1, true), "scrolled row 3 mismatch: " .. r4)

          -- 2) Whisper -> Wuber upgrade updates queue row from [NORM][Whisp] to [NORM][W]
          OS.Emit("RIDE_REQUEST", { id = "BdWh02", rider = "WhRider", adapterId = "wuber", dest = "Orgrimmar", price = 20000 })
          OS.MainWindow.SyncCastButton()
          local r4u = Strip(dr.rows[3].text:GetText())
          assert(r4u:find("[NORM][W] WhRider", 1, true), "upgraded row 3 must show [NORM][W]: " .. r4u)
          OS.MainWindow.queueScrollOffset = 0

          -- 3) Quick Ride notice and drawer row show [QUICK][OS]
          OS.Driver.Close()
          MockState.time = MockState.time + 5
          MockState.prints = {}
          OS.db.driver.autoInvite = true
          OS.db.driver.acceptQuickRides = true
          OS.Driver.Open("Orgrimmar", 10000, 3, "BadgeQr")
          OS.Emit("RIDE_REQUEST", { id = "BdQr01", rider = "QrRider", adapterId = "native", dest = "Orgrimmar", price = 10000, isQuickRide = true })
          assert(HasPrintRaw("New [QUICK][OS] from QrRider"), "quick ride chat notice must show [QUICK][OS]")
          OS.MainWindow.SyncCastButton()
          local rq = Strip(dr.rows[1].text:GetText())
          assert(rq:find("[QUICK][OS] QrRider", 1, true), "quick ride row mismatch: " .. rq)
        `,
          "17j Drive queue drawer & incoming notice source badges"
        );
      });

      // 17k. OpenMap smooth-zoom pin scaling (lazy HookMap -> OnCanvasScaleChanged, continuous [0.85, 1.25] screen scale, zero anchor drift)
      runSub("17k", () => {
        const L11 = createLuaState();
        runLua(
          L11,
          `
          local OS = OpenSummon
          local WMP = OS.WorldMapPins
          local curZoom, curScale = 1, 0.08
          local fakeChild = CreateFrame("Frame", nil, UIParent)
          fakeChild:SetSize(1000, 500)
          fakeChild:SetScale(curScale)
          WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
          WorldMapFrame.ScrollContainer = {
            Child = fakeChild,
            GetCanvasScale = function() return curScale end,
          }
          WorldMapFrame.GetMapID = function() return 947 end
          WorldMapFrame.OnCanvasScaleChanged = function() end
          WorldMapFrame:Show()
          OpenMapAPI = {
            IsStitched = function() return true end,
            GetView = function() return 0.5, 0.5, curZoom end,
            WorldFromMap = function(_, x, y) return x, y end,
            MapFromWorld = function(_, u, v) return u, v end,
            ArtTopLevel = function() return 2800 end,
          }
          WMP._hooked = false
          OS.AdapterHost.ClearSightings()
          OS.AdapterHost.ReportDriver("native", { name = "Om Lock", dest = "Orgrimmar", mapID = 947, x = 0.42, y = 0.55, price = 25000, state = "open", faction = "H" })
          WMP.Refresh()
          assert(WMP._hooked == true, "Lazy HookMap must attach when WorldMapFrame appears after PLAYER_LOGIN")
          local p1 = WMP.pins[1]
          assert(p1 ~= nil and p1:IsShown(), "Pin 1 must show under OpenMap")

          local prevEff = 0
          local steps = { { 1, 0.08 }, { 8, 1.2 }, { 24, 20.0 } }
          for i = 1, #steps do
            curZoom, curScale = steps[i][1], steps[i][2]
            fakeChild:SetScale(curScale)
            WorldMapFrame:OnCanvasScaleChanged()
            local ps = p1:GetScale()
            local eff = curScale * ps
            assert(eff >= 0.849 and eff <= 1.251,
              "OpenMap zoom=" .. curZoom .. " scale=" .. curScale .. " effective screen scale out of [0.85,1.25]: " .. tostring(eff))
            assert(eff > prevEff, "Effective screen scale must grow monotonically as zoom increases: " .. tostring(eff) .. " vs " .. tostring(prevEff))
            prevEff = eff
            local anchorX = p1._lastPoint[4] * ps
            assert(math.abs(anchorX - 420) < 0.01, "Pin X anchor drifted at scale=" .. curScale .. ": " .. tostring(anchorX))
          end

          WMP.HideAll()
          OpenMapAPI = nil
          WorldMapFrame = nil
        `,
          "17k OpenMap smooth-zoom pin scaling & OnCanvasScaleChanged hook"
        );
      });

      // 17l. Wyft Bridge separate adapter, WyftRideH channel, [Y]/[W+Y]/[NORM][Y], 0c free rides, shared WUBER whisper routing & Wyft conflict isolation
      runSub("17l", () => {
        const L12 = createLuaState();
        runLua(
          L12,
          `
          local OS = OpenSummon
          local Host = OS.AdapterHost
          local function Strip(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.MainWindow.Create()
          OS.MainWindow.ShowTab("networks")

          -- 1) Registered separately as "wyft" in row #3
          local wb, wy = Host.Get("wuber"), Host.Get("wyft")
          assert(wy ~= nil and wy.id == "wyft" and wy.label == "Wyft Bridge (WYFT)", "WyftBridge must register separately as 'wyft'")
          assert(OS.MainWindow.panels.networks.rows[3].title:GetText():find("Wyft Bridge", 1, true), "Row #3 must show Wyft Bridge")
          assert(Host.IsEnabled("wyft") == true, "Wyft Bridge must be enabled by default")

          -- 2) Auto-joins WyftRideH, handles WUBER-prefix D~ on WyftRideH with 0 false drops on WuberBridge, and merges [W+Y]
          assert(MockState.channels["WyftRideH"] ~= nil, "WyftBridge must join WyftRideH")
          local wbDropBefore = wb:Stats().dropped
          local yId = MockState.channels["WyftRideH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~Orgrimmar~1454~452~638~25000~summon~open~1~3~H~1.0.10~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Wyft Peer", "", "", yId, yId .. ". WyftRideH")
          assert(wb:Stats().dropped == wbDropBefore, "WuberBridge must silently ignore WyftRideH messages (0 false drops)")
          local listY = Host.GetDrivers("", false)
          assert(#listY == 1 and listY[1].adapterId == "wyft" and listY[1].sources[1] == "wyft", "Wyft beacon must list driver on 'wyft'")

          -- Same driver also broadcasts on WuberRideH -> merges into single row with [wuber, wyft]
          local wId = MockState.channels["WuberRideH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~Orgrimmar~1454~452~638~25000~summon~open~1~3~H~1.0.10~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Wyft Peer", "", "", wId, wId .. ". WuberRideH")
          local listM = Host.GetDrivers("", false)
          assert(#listM == 1 and #listM[1].sources == 2 and listM[1].sources[1] == "wuber" and listM[1].sources[2] == "wyft", "Same driver on Wuber+Wyft must merge sources")
          OS.MainWindow.ShowTab("ride")
          OS.MainWindow.SetRideMode("drivers")
          local rTxt = Strip(OS.MainWindow.panels.ride.rows[1].text:GetText())
          assert(rTxt:find("[W+WY]", 1, true), "Merged Wuber+Wyft row must show [W+WY]: " .. rTxt)

          -- 3) 0c Free shift allowed on Wyft while Wuber skips <1g
          MockState.sentAddon = {}
          OS.db.driver.autoInvite = false
          OS.Driver.Open("Orgrimmar", 0, 3, "FreeWyft")
          local sentY, sentW = false, false
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "WUBER" and m.chatType == "CHANNEL" and m.msg:sub(1, 2) == "D~" then
              if m.target == yId then sentY = true elseif m.target == wId then sentW = true end
            end
          end
          assert(sentY == true and sentW == false, "0c Free shift must broadcast on WyftRideH and NOT on WuberRideH (sentY=" .. tostring(sentY) .. " sentW=" .. tostring(sentW) .. ")")

          -- 4) Shared WUBER-prefix WHISPER R~ produces ZERO duplicates and renders [NORM][Y] when Wyft wins
          MockState.sentAddon = {}
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "R~1~WyReqA~Orgrimmar~0~0~1.0.10", "WHISPER", "Wyft Rider")
          assert(#OS.Driver.queue == 1, "Shared WUBER whisper R~ must NOT duplicate queue entries, got " .. #OS.Driver.queue)
          local declines = 0
          for i = 1, #MockState.sentAddon do
            if MockState.sentAddon[i].prefix == "WUBER" and MockState.sentAddon[i].msg:sub(1, 2) == "N~" then declines = declines + 1 end
          end
          assert(declines == 0, "Shared WUBER whisper R~ must emit 0 stray N~ declines, got " .. declines)
          assert(OS.Driver.queue[1].adapterId == "wyft", "0c shift WUBER whisper R~ must route naturally to 'wyft', got " .. tostring(OS.Driver.queue[1].adapterId))
          OS.MainWindow.SyncCastButton()
          local qTxt = Strip(OS.MainWindow.miniHud.queueDrawer.rows[1].text:GetText())
          assert(qTxt:find("[NORM][WY] Wyft Rider", 1, true), "Wyft queue row must show [NORM][WY]: " .. qTxt)
          OS.Driver.Close()

          -- 5) Rider booking a Wyft-only driver routes A~ to 'wyft' (never dropped)
          Host.ClearSightings()
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~Orgrimmar~1454~452~638~0~summon~open~1~3~H~1.0.10~~0~1~EU-PvE~1~~~~~20~~~~~~~~~~~1~~~~~", "CHANNEL", "Free Wyft", "", "", yId, yId .. ". WyftRideH")
          local fDrv = Host.GetDrivers("", false)[1]
          assert(fDrv ~= nil and fDrv.adapterId == "wyft")
          assert(OS.Rider.BookDriver(fDrv) == true and OS.Rider.active.adapterId == "wyft")
          local rid = OS.Rider.active.id
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "A~1~" .. rid .. "~0~30", "WHISPER", "Free Wyft")
          assert(OS.Rider.active.status == "accepted", "Shared WUBER whisper A~ must route to active 'wyft' ride")
          OS.Rider.Cancel()

          -- 6) IsAddOnLoaded("Wyft") sets wyftConflict WITHOUT blocking WuberBridge
          C_AddOns = { IsAddOnLoaded = function(n) return n == "Wyft" end }
          local yf, wf = wy.ReachFacts(), wb.ReachFacts()
          assert(yf.wyftConflict == true and wf.wuberConflict == false, "Wyft conflict must NOT block WuberBridge")
          local okWyTx, errWyTx = wy:BroadcastShift(OS.Driver.GetShift())
          assert(not okWyTx and errWyTx == "wyft_conflict", "Wyft conflict must return wyft_conflict, got " .. tostring(errWyTx))
          C_AddOns = nil
        `,
          "17l WyftBridge separate adapter, [Y]/[W+Y]/[NORM][Y], 0c free, whisper routing & conflict isolation"
        );
      });

      // 17m. WoW Forever auto-ruleset detection (UnitGUID serverId), 3-peer majority learning, OPENSUM ruleset tag & cross-network eviction
      runSub("17m", () => {
        const L13 = createLuaState(`
          MockState.realm = ""
          MockState.normalizedRealm = ""
          MockState.guid = "Player-6939-00001234"
        `);
        runLua(
          L13,
          `
          local OS = OpenSummon
          local Host = OS.AdapterHost
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.MainWindow.Create()

          -- 1) Built-in WoW Forever UnitGUID server ID table on Auto (empty realm name)
          local cases = {
            { 6939, "EU-PvE" }, { 6940, "EU-PvP" }, { 6921, "US-PvE" },
            { 6922, "US-PvP" }, { 6943, "EU-RP-PvP" }, { 6928, "US-RP" }, { 6927, "US-RP-PvP" },
          }
          for i = 1, #cases do
            MockState.guid = "Player-" .. cases[i][1] .. "-00001234"
            assert(OS.DetectRuleset() == cases[i][2], "ServerId " .. cases[i][1] .. " must detect " .. cases[i][2] .. ", got " .. tostring(OS.DetectRuleset()))
          end
          MockState.guid = "Player-6939-00001234"
          OS.MainWindow.ShowTab("settings")
          assert(OS.MainWindow.panels.settings.rulesetBtn.text:GetText() == "Auto (EU-PvE)",
            "Settings rulesetBtn must show Auto (EU-PvE), got " .. tostring(OS.MainWindow.panels.settings.rulesetBtn.text:GetText()))
          OS.db.driver.ruleset = "US-PvP"
          assert(OS.DetectRuleset() == "US-PvP", "Manual ruleset override must beat auto-detection")
          OS.db.driver.ruleset = ""

          -- 2) 3-peer majority learning on unknown server ID 9999
          MockState.guid = "Player-9999-00001234"
          assert(OS.DetectRuleset() == "", "Unknown serverId 9999 must start empty")
          assert(OS.NoteServerClaim("peer1", "B9999") == false and OS.DetectRuleset() == "")
          assert(OS.NoteServerClaim("peer2", "B9999") == false and OS.DetectRuleset() == "")
          assert(OS.NoteServerClaim("peer3", "B9999") == true and OS.DetectRuleset() == "EU-PvP",
            "3 unique peers sending B9999 must learn EU-PvP")
          MockState.guid = "Player-6939-00001234"
          assert(OS.DetectRuleset() == "EU-PvE")

          -- 3) OPENSUM D~ broadcasts detected ruleset (p[15]) & server claim (p[18]), drops other rulesets, keeps same-server & legacy empty
          local na = Host.Get("native")
          MockState.sentAddon = {}
          OS.Driver.Open("Orgrimmar", 50000, 3, "RsTest")
          local natD = nil
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "OPENSUM" and m.msg:sub(1, 4) == "D~1~" then natD = m.msg end
          end
          assert(natD ~= nil, "Expected OPENSUM D~ beacon")
          local np = OS.Split(natD, "~")
          assert(np[15] == "EU-PvE" and np[18] == "A6939",
            "OPENSUM D~ must send EU-PvE in p[15] and A6939 in p[18], got p15=" .. tostring(np[15]) .. " p18=" .. tostring(np[18]))
          OS.Driver.Close()

          Host.ClearSightings()
          OS.ClearOtherRuleset()
          na.HandleMessage("D~1~Orgrimmar~1454~452~638~30000~open~3~0~H~0.4.1~~~US-PvP~~WL:60~G6922", "CHANNEL", "Wrong Rs", "OpenSummonH")
          assert(#Host.GetDrivers("", false) == 0, "OPENSUM D~ from US-PvP/G6922 must be dropped on EU-PvE/6939")
          na.HandleMessage("D~1~Orgrimmar~1454~452~638~30000~open~3~0~H~0.4.1~~~EU-PvP~~WL:60~B6939", "CHANNEL", "Same Srv", "OpenSummonH")
          assert(#Host.GetDrivers("", false) == 1, "OPENSUM D~ with matching serverId B6939 must be accepted")
          na.HandleMessage("D~1~Orgrimmar~1454~452~638~30000~open~3~0~H~0.4.0~~~~~~", "CHANNEL", "Legacy Empty", "OpenSummonH")
          assert(#Host.GetDrivers("", false) == 2, "Legacy v0.4.0 OPENSUM D~ with empty realm must still be accepted")

          -- 4) Cross-network eviction (Vam Porobleno): legacy OS + Union + Wuber D~ with f[29]="B" (EU-PvP) evicts across ALL adapters
          Host.ClearSightings()
          OS.ClearOtherRuleset()
          local wId = MockState.channels["WuberRideH"]
          local sId = MockState.channels["SummonersUnion"]
          na.HandleMessage("D~1~Gadgetzan~1446~515~280~15000~open~3~0~H~0.4.0~~~~~~", "CHANNEL", "Vam Porobleno", "OpenSummonH")
          OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~on~15000~60~Gadgetzan~Fast", "CHANNEL", "Vam Porobleno", "", "", sId, sId .. ". SummonersUnion")
          assert(#Host.GetDrivers("", false) == 1, "Expected Vam Porobleno initially listed via legacy OS+Union")
          local fw = {}
          for i = 1, 35 do fw[i] = "" end
          fw[1], fw[2], fw[3], fw[4], fw[5], fw[6], fw[7], fw[8], fw[9], fw[10], fw[11], fw[13], fw[14], fw[16], fw[29], fw[32] =
            "Gadgetzan", "1446", "515", "280", "15000", "summon", "open", "1", "3", "H", "2.9.31", "0", "1", "1", "B", "B6940"
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fw, "~"), "CHANNEL", "Vam Porobleno", "", "", wId, wId .. ". WuberRideH")
          assert(#Host.GetDrivers("", false) == 0, "Cross-ruleset WUBER D~ must evict Vam Porobleno across ALL adapters")
          na.HandleMessage("D~1~Gadgetzan~1446~515~280~15000~open~3~0~H~0.4.0~~~~~~", "CHANNEL", "Vam Porobleno", "OpenSummonH")
          OS.FireWowEvent("CHAT_MSG_ADDON", "SUMUNION", "1~S~on~15000~60~Gadgetzan~Fast", "CHANNEL", "Vam Porobleno", "", "", sId, sId .. ". SummonersUnion")
          assert(#Host.GetDrivers("", false) == 0, "IsOtherRuleset must block re-listing Vam Porobleno on OS/Union until cleared")
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "Q~1~H~0.4.1", "WHISPER", "Vam Porobleno")
          na.HandleMessage("D~1~Gadgetzan~1446~515~280~15000~open~3~0~H~0.4.0~~~~~~", "CHANNEL", "Vam Porobleno", "OpenSummonH")
          assert(#Host.GetDrivers("", false) == 1, "Inbound WHISPER must prove reachability and clear otherRs")
        `,
          "17m Forever auto-ruleset detection, 3-peer learning, OPENSUM ruleset tag & cross-network eviction"
        );
      });

      // 17n. v0.4.3: Option A OpenSummon* 12-word rotation, voice jump, Networks short codes, OpenSummons plural, [WY] & /os scanwuber 60s scanner
      runSub("17n", () => {
        const L14 = createLuaState(`
          MockState.realm = ""
          MockState.normalizedRealm = ""
          MockState.guid = "Player-6939-00001234"
        `);
        runLua(
          L14,
          `
          local OS = OpenSummon
          local Host = OS.AdapterHost
          local function Strip(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
          local function HasPrint(sub)
            for i = 1, #MockState.prints do if Strip(MockState.prints[i]):find(sub, 1, true) then return true end end
            return false
          end
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.MainWindow.Create()
          OS.MainWindow.ShowTab("networks")

          -- 1) Option A 12-word Horde & Alliance names, lengths (R1: 11..16, R34: 13..18 <= 31), round-trip & reject H1
          local na = Host.Get("native")
          local words = { "", "Amber", "Azure", "Coral", "Gold", "Jade", "Onyx", "Opal", "Pearl", "Ruby", "Sage", "Teal" }
          for _, fac in ipairs({ "H", "A" }) do
            for i = 1, 12 do
              local r1 = na.SlotName(i, fac)
              local exp1 = "OpenSummon" .. words[i] .. fac
              assert(r1 == exp1 and #r1 >= 11 and #r1 <= 16, "Slot " .. i .. " R1 mismatch: " .. tostring(r1))
              assert(na.FindSlot(r1, fac) == i, "FindSlot R1 round-trip failed for " .. r1)
              local idx34 = 33 * 12 + i
              if idx34 <= 400 then
                local r34 = na.SlotName(idx34, fac)
                assert(#r34 >= 13 and #r34 <= 18 and #r34 <= 31, "Slot " .. idx34 .. " R34 len invalid: " .. r34)
                assert(na.FindSlot(r34, fac) == idx34, "FindSlot R34 round-trip failed for " .. r34)
              end
            end
          end
          assert(na.FindSlot("OpenSummonH1", "H") == nil, "OpenSummonH1 must be rejected")

          -- 2) Networks tab short codes, OpenSummons plural & Ch: on row 1, ConnectionHealth OpenSummons ch, Rider OpenSummons.
          local np = OS.MainWindow.panels.networks
          assert(Strip(np.rows[1].title:GetText()):find("OpenSummons (OPENSUM) [OS]", 1, true), "Row 1 title mismatch: " .. np.rows[1].title:GetText())
          assert(Strip(np.rows[2].title:GetText()):find("Wuber Bridge (WUBER) [W]", 1, true), "Row 2 title mismatch: " .. np.rows[2].title:GetText())
          assert(Strip(np.rows[3].title:GetText()):find("Wyft Bridge (WYFT) [WY]", 1, true), "Row 3 title mismatch: " .. np.rows[3].title:GetText())
          assert(Strip(np.rows[4].title:GetText()):find("Summoners Union (SUMUNION) [U]", 1, true), "Row 4 title mismatch: " .. np.rows[4].title:GetText())
          assert(Strip(np.rows[5].title:GetText()):find("Public Chat (/Services) [Chat]", 1, true), "Row 5 title mismatch: " .. np.rows[5].title:GetText())
          assert(Strip(np.rows[1].meta:GetText()):find("Ch: OpenSummonH", 1, true), "Row 1 meta must show Ch: OpenSummonH, got: " .. np.rows[1].meta:GetText())
          local ch0 = Host.ConnectionHealth()
          local foundNa = false
          for i = 1, #ch0.rows do if ch0.rows[i].adapterId == "native" then foundNa = ch0.rows[i].label end end
          assert(foundNa == "OpenSummons ch", "ConnectionHealth native label must be 'OpenSummons ch', got " .. tostring(foundNa))
          OS.db.rider.autoAcceptInvite = false
          OS.Rider.active = { id = "PlrInv", driver = "InvLock", driverKey = "invlock", adapterId = "native", stage = "invited", status = "accepted", dest = "Orgrimmar", price = 10000 }
          MockState.prints = {}
          OS.FireWowEvent("PARTY_INVITE_REQUEST", "InvLock")
          assert(HasPrint("Click Accept Invite in OpenSummons."), "Rider invite prompt must say OpenSummons.")
          OS.Rider.active = nil; OS.db.rider.autoAcceptInvite = true

          -- 3) Native rotation: WRONG_PASSWORD -> leaves OpenSummonH -> joins OpenSummonAmberH after 4s -> D~ locks & persists -> p[19]=="2"
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", "7. OpenSummonH", "", "", 0, 7, "OpenSummonH")
          assert(MockState.channels["OpenSummonH"] == nil and na.ReachFacts().refusedReason == "WRONG_PASSWORD",
            "WRONG_PASSWORD must leave OpenSummonH and set refusedReason")
          MockState.time = MockState.time + 4.2
          OS.RunTickers()
          assert(MockState.channels["OpenSummonAmberH"] ~= nil and na.ActiveChannelName() == "OpenSummonAmberH" and na.ReachFacts().refusedReason == nil,
            "Native must rotate to OpenSummonAmberH after 4s and clear refusal, got " .. tostring(na.ActiveChannelName()))
          local ambId = MockState.channels["OpenSummonAmberH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "D~1~Orgrimmar~1454~452~638~20000~open~3~0~H~0.4.2~~~EU-PvE~~WL:60~A6939~2", "CHANNEL", "Amber Lock", "", "", ambId, ambId .. ". OpenSummonAmberH")
          assert(na.ReachFacts().locked == true and OS.db.stats.nativeLiveChannel["EU-PvE|H"].name == "OpenSummonAmberH",
            "D~ on OpenSummonAmberH must lock and persist nativeLiveChannel")
          MockState.sentAddon = {}
          OS.Driver.Open("Orgrimmar", 20000, 3, "VoiceTest")
          local natD = nil
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "OPENSUM" and m.msg:sub(1, 4) == "D~1~" then natD = m.msg end
          end
          assert(natD ~= nil and OS.Split(natD, "~")[19] == "2", "OPENSUM D~ must emit slot voice '2' in p[19], got " .. tostring(natD))
          OS.Driver.Close()

          -- 4) Fresh-slot 10s silence walk + channel voice jump
          Host.SetEnabled("native", false); Host.SetEnabled("native", true)
          MockState.channels["OpenSummonAmberH"] = nil; MockState.channels["OpenSummonAzureH"] = 12; MockState.channelById[12] = "OpenSummonAzureH"
          MockState.time = MockState.time + 15
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "12. OpenSummonAzureH", "", "", 0, 12, "OpenSummonAzureH")
          assert(na.ActiveChannelName() == "OpenSummonAzureH" and not na.ReachFacts().locked)
          OS.FireWowEvent("CHAT_MSG_ADDON", "OPENSUM", "D~1~Orgrimmar~1454~452~638~20000~open~3~0~H~0.4.2~~~EU-PvE~~WL:60~A6939~5", "CHANNEL", "Gold Lock", "", "", 12, "12. OpenSummonAzureH")
          assert(na.ActiveChannelName() == "OpenSummonGoldH", "Channel voice p[19]==5 must jump to OpenSummonGoldH, got " .. tostring(na.ActiveChannelName()))
          MockState.time = MockState.time + 10.5
          OS.RunTickers()
          MockState.time = MockState.time + 4.5
          OS.RunTickers()
          assert(na.ActiveChannelName() == "OpenSummonJadeH", "10s silence walk must advance slot 5 -> slot 6 (OpenSummonJadeH), got " .. tostring(na.ActiveChannelName()))

          -- 5) /os scanwuber guards, simultaneous join, ruleset filter, 60s report & safe cleanup preserving locked WuberLaneH
          local wb = Host.Get("wuber")
          OS.db.ui.testMode = true
          local okT, errT = OS.StartWuberScan()
          assert(not okT and errT == "test_mode", "scanwuber must refuse in Test Mode")
          OS.db.ui.testMode = false
          MockState.combat = true
          local okC, errC = OS.StartWuberScan()
          assert(not okC and errC == "restricted", "scanwuber must refuse in combat")
          MockState.combat = false

          MockState.channels = { General = 1, Trade = 2, WuberLaneH = 8 }
          MockState.channelById = { [1] = "General", [2] = "Trade", [8] = "WuberLaneH" }
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "8. WuberLaneH", "", "", 0, 8, "WuberLaneH")
          local fwb = {}
          for i = 1, 35 do fwb[i] = "" end
          fwb[1], fwb[2], fwb[3], fwb[4], fwb[5], fwb[6], fwb[7], fwb[8], fwb[9], fwb[10], fwb[11], fwb[13], fwb[16], fwb[29], fwb[32] =
            "Orgrimmar", "1454", "452", "638", "20000", "summon", "open", "1", "3", "H", "2.9.31", "0", "1", "A", "A6939"
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fwb, "~"), "CHANNEL", "Active Lane", "", "", 8, "8. WuberLaneH")
          assert(wb.ReachFacts().channel == "WuberLaneH" and wb.ReachFacts().locked == true)

          MockState.prints = {}
          SlashCmdList["OPENSUMMON"]("scanwuber")
          assert(OS._wuberScan.a == false, "scanwuber slash command must be removed")
          OS.StartWuberScan()
          assert(OS._wuberScan.a == true, "scanwuber must activate scanner")
          MockState.time = MockState.time + 4
          OS.RunTickers()
          assert(MockState.channels["WuberLiftH"] ~= nil and MockState.channels["WuberWayH"] ~= nil, "scanwuber must join remaining Round-1 Wuber slots")
          assert(wb.ReachFacts().channel == "WuberLaneH" and wb.ReachFacts().locked == true, "scanwuber must NOT disturb locked WuberLaneH")

          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", "WuberRideH", "", "", 0, 0, "WuberRideH")
          local liftId = MockState.channels["WuberLiftH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fwb, "~"), "CHANNEL", "Lift Match", "", "", liftId, liftId .. ". WuberLiftH")
          fwb[29], fwb[32] = "B", "B6940"
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(fwb, "~"), "CHANNEL", "Lift Other", "", "", liftId, liftId .. ". WuberLiftH")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Lift Peer", "", "", liftId, liftId .. ". WuberLiftH")

          MockState.time = MockState.time + 57
          OS.RunTickers()
          assert(OS._wuberScan.a == false, "scanwuber must finish & stop at 60s")
          assert(HasPrint("Wuber 12-slot scan complete (60s)"), "Missing scanwuber header")
          assert(HasPrint("#1 WuberRideH: Password locked"), "Missing plain-English refusal in scanwuber report")
          assert(HasPrint("#2 WuberLiftH: OK - 1 EU-PvE drv (Lift Match), 1 other-rs, 1 peers"), "Mismatch on WuberLiftH report line")
          assert(HasPrint("Summary:"), "Missing scanwuber summary line")
          assert(MockState.channels["WuberLiftH"] == nil and MockState.channels["WuberWayH"] == nil, "scanwuber must leave temp channels")
          assert(MockState.channels["WuberLaneH"] ~= nil and wb.ReachFacts().channel == "WuberLaneH" and wb.ReachFacts().locked == true,
            "scanwuber must preserve pre-joined locked WuberLaneH")

          -- Early abort via OS.StopWuberScan
          MockState.prints = {}
          OS.StartWuberScan()
          assert(OS._wuberScan.a == true)
          OS.StopWuberScan("stopped early")
          assert(OS._wuberScan.a == false and HasPrint("stopped early") and MockState.channels["WuberLaneH"] ~= nil)
        `,
          "17n v0.4.3 Option A rotation, [WY], Networks codes, OpenSummons brand & /os scanwuber 60s scanner"
        );
        // Permanent WoW Lua 5.1 compiler limit gate: MAXUPVALUES=60, MAXVARS=200 across all TOC .lua files
        const Lchk = lauxlib.luaL_newstate();
        try {
          lualib.luaL_openlibs(Lchk);
          const uName = (u) => {
            if (!u || !u.name) return "";
            if (typeof u.name === "string") return u.name;
            if (u.name instanceof Uint8Array) return to_jsstring(u.name);
            if (typeof u.name.getstr === "function") return to_jsstring(u.name.getstr());
            return String(u.name);
          };
          const tocPaths = readTocFiles();
          const overErrs = [];
          for (const fullPath of tocPaths) {
            const rel = path.relative(ADDON_DIR, fullPath);
            const src = fs.readFileSync(fullPath, "utf8");
            const st = lauxlib.luaL_loadbuffer(Lchk, to_luastring(src), null, to_luastring("@" + rel));
            if (st !== lua.LUA_OK) {
              overErrs.push(`${rel}: compile error: ${lua.lua_tojsstring(Lchk, -1)}`);
              lua.lua_pop(Lchk, 1);
              continue;
            }
            const cl = Lchk.stack[Lchk.top - 1].value;
            const walk = (p) => {
              let nups51 = 0;
              for (const u of (p.upvalues || [])) {
                if (uName(u) !== "_ENV") nups51++;
              }
              const nlocs = p.locvars ? p.locvars.length : 0;
              if (nups51 > 60) overErrs.push(`${rel}@${p.linedefined}: ${nups51} Lua 5.1 upvalues (>60)`);
              if (nlocs > 200) overErrs.push(`${rel}@${p.linedefined}: ${nlocs} Lua 5.1 locals (>200)`);
              if (p.p) for (const sub of p.p) walk(sub);
            };
            walk(cl.p);
            lua.lua_pop(Lchk, 1);
          }
          if (overErrs.length > 0) {
            throw new Error("Lua 5.1 compiler limit exceeded:\n" + overErrs.join("\n"));
          }
        } finally {
          lua.lua_close(Lchk);
        }
      });

      // 17o. Wuber 2.9.31 channel sync: LIVE+NEXT dual-slot, disabled skip, refused leave, look-down, echo watch, dynamic voice, cold-Q, f[35] packed relay & guards
      runSub("17o", () => {
        const makeState = (pre = "") => createLuaState(`
          MockState.realm = ""
          MockState.normalizedRealm = ""
          MockState.guid = "Player-6939-00001234"
          MockState.channels = { General = 1, Trade = 2, Services = 4, OpenSummonH = 7, SummonersUnion = 6 }
          MockState.channelById = { [1] = "General", [2] = "Trade", [4] = "Services", [6] = "SummonersUnion", [7] = "OpenSummonH" }
          ${pre}
        `);
        const helper = `
          local function MkD(dest, price, st, slot, f35, rs, tag)
            local f = {}
            for i = 1, 35 do f[i] = "" end
            f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[13], f[16] =
              dest or "Orgrimmar", "1454", "452", "638", tostring(price or 20000), "summon", st or "open", "1", "3", "H", "2.9.31", "0", "1"
            f[27] = slot and tostring(slot) or ""
            f[29] = rs or "A"
            f[32] = tag or "A6939"
            f[35] = f35 or ""
            return "D~1~" .. table.concat(f, "~")
          end
          local function CntSent(pfx, ct, chanSub, kindPfx)
            local n, last = 0, nil
            for i = 1, #MockState.sentAddon do
              local m = MockState.sentAddon[i]
              local chOk = true
              if chanSub then
                local nm = type(m.target) == "number" and MockState.channelById[m.target] or tostring(m.target or "")
                chOk = nm:lower() == chanSub:lower()
              end
              if m.prefix == pfx and (not ct or m.chatType == ct) and chOk and (not kindPfx or m.msg:sub(1, #kindPfx) == kindPfx) then
                n = n + 1; last = m
              end
            end
            return n, last
          end
        `;

        // 1) LIVE+NEXT dual-slot, disabled slot skip (#5), refused slot leave (#6 -> #7), cap-2 spare slot, X on both & leave NEXT on Close
        const L1 = makeState(`
          MockState.channels["WuberTripH"] = 8
          MockState.channelById[8] = "WuberTripH"
          MockState.channels["WuberRideH"] = 15
          MockState.channelById[15] = "WuberRideH"
          MockState.disabledChannels["WuberRideH"] = true
          MockState.channels["WuberLiftH"] = 16
          MockState.channelById[16] = "WuberLiftH"
          MockState.disabledChannels["WuberLiftH"] = true
          MockState.channels["WuberRoadH"] = 17
          MockState.channelById[17] = "WuberRoadH"
          MockState.disabledChannels["WuberRoadH"] = true
          MockState.channels["WuberFareH"] = 9
          MockState.channelById[9] = "WuberFareH"
          MockState.disabledChannels["WuberFareH"] = true
          MockState.refusedChannels["WuberRouteH"] = true
        `);
        runLua(L1, helper + `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          assert(wb.ActiveChannelName() == "WuberTripH", "Expected WuberTripH start, got " .. tostring(wb.ActiveChannelName()))
          OS.Driver.Open("Orgrimmar", 25000, 3, "Sync1")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Orgrimmar", 25000, "open", ""), "CHANNEL", "Test Warlock", "", "", 8, "8. WuberTripH")
          MockState.time = MockState.time + 4.5
          OS.RunTickers()
          -- NEXT skips disabled #5 WuberFareH, attempts #6 WuberRouteH (refused)
          assert(MockState.channels["WuberRouteH"] == nil, "Refused #6 WuberRouteH must not remain joined")
          MockState.time = MockState.time + 4.5
          OS.RunTickers()
          MockState.time = MockState.time + 4.5
          OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "WuberWheelH", "NEXT must skip disabled #5 & refused #6 to land on #7 WuberWheelH, got " .. tostring(wb.ReachFacts().nextChannel))
          -- Refused notice on NEXT leaves slot and moves to next usable slot (#8 WuberLaneH)
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "NOT_ALLOWED_IN_CHANNEL", "", "", "WuberWheelH", "", "", 0, 0, "WuberWheelH")
          assert(MockState.channels["WuberWheelH"] == nil, "Refused NEXT slot must be left immediately")
          MockState.time = MockState.time + 4.5
          OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "WuberLaneH", "NEXT must walk to WuberLaneH after WuberWheelH refusal, got " .. tostring(wb.ReachFacts().nextChannel))

          -- 2) Dual-channel broadcasting ("Both names"): peer D/Q on NEXT does NOT lock LIVE onto NEXT, triggers copy D with f[27]=="4"
          MockState.sentAddon = {}
          local nxId = MockState.channels["WuberLaneH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 8), "CHANNEL", "Lane Peer", "", "", nxId, nxId .. ". WuberLaneH")
          assert(wb.ReachFacts().channel == "WuberTripH" and wb.ReachFacts().locked == false, "Peer D on NEXT must NOT lock or switch LIVE")
          MockState.time = MockState.time + 2.5
          OS.RunTickers()
          local cpN, cpM = CntSent("WUBER", "CHANNEL", "WuberLaneH", "D~1~")
          assert(cpN >= 1 and OS.Split(cpM.msg, "~")[29] == "4", "Copy D on NEXT must carry f[27]=='4' (LIVE slot), got n=" .. cpN .. " msg=" .. tostring(cpM and cpM.msg))
          -- Close sends X on BOTH LIVE and NEXT (since nxBcast==true) and leaves NEXT
          MockState.sentAddon = {}
          local liveId = MockState.channels["WuberTripH"]
          OS.Driver.Close()
          local xLive, xNext = 0, 0
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "WUBER" and m.chatType == "CHANNEL" and m.msg:sub(1, 4) == "X~1~" then
              if m.target == liveId then xLive = xLive + 1
              elseif m.target == nxId then xNext = xNext + 1 end
            end
          end
          assert(xLive >= 1 and xNext >= 1, "CloseShift must send X on both LIVE (" .. xLive .. ") and NEXT (" .. xNext .. ")")
          assert(MockState.channels["WuberLaneH"] == nil, "CloseShift must leave NEXT")

          -- Verify cap - 2 spare slot guard (18/20 channels -> must NOT join NEXT or set channelCapHit)
          for i = 1, 8 do local nm = "Custom" .. i; MockState.channels[nm] = 30 + i; MockState.channelById[30 + i] = nm end
          OS.Driver.Open("Orgrimmar", 25000, 3, "CapTest")
          MockState.time = MockState.time + 5
          OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "" and wb.ReachFacts().channelCapHit == false, "NEXT must respect cap-2 spare slots without marking channelCapHit")
          OS.Driver.Close()
        `, "17o-1/2 LIVE+NEXT dual-slot, disabled skip, refused leave, Both names & cap-2");

        // 3) Driver look-down: #8 WuberLaneH -> leaves sticky disabled zombie #1 WuberRideH (WRONG_PASSWORD -> lock), probes #2 WuberLiftH (WRONG_PASSWORD -> lock), echoes on #3 WuberRoadH
        const L2 = makeState(`
          MockState.channels["WuberLaneH"] = 12
          MockState.channelById[12] = "WuberLaneH"
          MockState.channels["WuberRideH"] = 13
          MockState.channelById[13] = "WuberRideH"
          MockState.disabledChannels["WuberRideH"] = true
          for i, nm in ipairs({"WuberLiftH","WuberRoadH","WuberTripH","WuberFareH","WuberRouteH","WuberWheelH"}) do
            MockState.channels[nm] = 13 + i
            MockState.channelById[13 + i] = nm
            MockState.disabledChannels[nm] = true
          end
          MockState.refusedChannels["WuberRideH"] = true
          MockState.refusedChannels["WuberLiftH"] = true
        `);
        runLua(L2, helper + `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          assert(wb.ActiveChannelName() == "WuberLaneH")
          OS.Driver.Open("Orgrimmar", 25000, 3, "LookTest")
          -- Un-disable #2..#7 after shift opened on #8 so regular look-downs can test #1 (sticky disabled), #2 (locked), #3 (open)
          for _, nm in ipairs({"WuberLiftH","WuberRoadH","WuberTripH","WuberFareH","WuberRouteH","WuberWheelH"}) do
            local id = MockState.channels[nm]; MockState.channels[nm] = nil; if id then MockState.channelById[id] = nil end
            MockState.disabledChannels[nm] = nil
          end
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Orgrimmar", 25000, "open", ""), "CHANNEL", "Test Warlock", "", "", 12, "12. WuberLaneH")
          -- 1st regular look-down (~90s +-10%): leaves sticky disabled zombie #1 WuberRideH + waits 1s + rejoins (#1 refused -> WRONG_PASSWORD locks #1)
          MockState.time = MockState.time + 102
          OS.RunTickers()
          MockState.time = MockState.time + 2
          OS.RunTickers()
          MockState.time = MockState.time + 2
          OS.RunTickers()
          assert(MockState.channels["WuberRideH"] == nil, "Look-down must leave sticky disabled #1 zombie before probing it")
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", "WuberRideH", "", "", 0, 0, "WuberRideH")
          assert(wb.ActiveChannelName() == "WuberLaneH", "Failed #1 look-down must keep LIVE on WuberLaneH")
          -- 2nd regular look-down (~180s +-10%, driven by S.tLook without waiting for BroadcastShift): probes #2 WuberLiftH (WRONG_PASSWORD -> lock)
          MockState.time = MockState.time + 205
          OS.RunTickers()
          MockState.time = MockState.time + 2
          OS.RunTickers()
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", "WuberLiftH", "", "", 0, 0, "WuberLiftH")
          assert(wb.ActiveChannelName() == "WuberLaneH", "Failed #2 look-down must keep LIVE on WuberLaneH")
          -- 3rd regular look-down (~300s +-10%): skips locked #1/#2 and probes #3 WuberRoadH
          MockState.time = MockState.time + 335
          OS.RunTickers()
          MockState.time = MockState.time + 2
          OS.RunTickers()
          local rdId = MockState.channels["WuberRoadH"]
          assert(rdId ~= nil, "Look-down must skip locked #1/#2 and probe #3 WuberRoadH")
          -- Self D echo on #3 promotes WuberRoadH to LIVE, leaves WuberLaneH, persists wuberLiveChannel, broadcasts f[27]=="3"
          MockState.sentAddon = {}
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Orgrimmar", 25000, "open", ""), "CHANNEL", "Test Warlock", "", "", rdId, rdId .. ". WuberRoadH")
          assert(wb.ActiveChannelName() == "WuberRoadH" and wb.ReachFacts().locked == true, "Self D echo on #3 must promote WuberRoadH to LIVE")
          assert(MockState.channels["WuberLaneH"] == nil, "Look-down promotion must leave old LIVE WuberLaneH")
          assert(OS.db.stats.wuberLiveChannel["EU-PvE|H"].name == "WuberRoadH", "Must persist promoted WuberRoadH")
          local prN, prM = CntSent("WUBER", "CHANNEL", "WuberRoadH", "D~1~")
          assert(prN >= 1 and OS.Split(prM.msg, "~")[29] == "3", "Promoted LIVE must broadcast fresh D with f[27]=='3'")
          OS.Driver.Close()
        `, "17o-3 driver look-down");

        // 4) Continuous echo health watch on locked LIVE (2 missed echoes -> control test NEXT; outage enters 120s rest with f[27]=="", after rest echo promotes + re-beacons)
        const L3 = makeState(`
          MockState.channels["WuberTripH"] = 8
          MockState.channelById[8] = "WuberTripH"
          MockState.channels["WuberRideH"] = 15
          MockState.channelById[15] = "WuberRideH"
          MockState.disabledChannels["WuberRideH"] = true
          MockState.channels["WuberLiftH"] = 16
          MockState.channelById[16] = "WuberLiftH"
          MockState.disabledChannels["WuberLiftH"] = true
          MockState.channels["WuberRoadH"] = 17
          MockState.channelById[17] = "WuberRoadH"
          MockState.disabledChannels["WuberRoadH"] = true
        `);
        runLua(L3, helper + `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 4), "CHANNEL", "Peer One", "", "", 8, "8. WuberTripH")
          assert(wb.ReachFacts().locked == true and wb.ActiveChannelName() == "WuberTripH")
          OS.Driver.Open("Orgrimmar", 25000, 3, "EchoTest")
          MockState.time = MockState.time + 5
          OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "WuberFareH", "Expected NEXT=WuberFareH, got " .. tostring(wb.ReachFacts().nextChannel))
          -- Miss #1 (10s after open D) -> still on WuberTripH
          MockState.time = MockState.time + 7
          OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberTripH", "Single missed echo must keep LIVE")
          -- Miss #2 -> control-tests NEXT (WuberFareH); let control test time out (outage) -> stays on WuberTripH and enters 120s outage rest with f[27]==""
          wb:BroadcastShift(OS.Driver.GetShift())
          MockState.time = MockState.time + 11
          OS.RunTickers()
          assert(CntSent("WUBER", "CHANNEL", "WuberFareH", "D~1~") >= 1, "2nd missed echo must control-test NEXT")
          MockState.time = MockState.time + 11
          OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberTripH", "Outage on NEXT control test must keep LIVE intact")
          assert(wb.BuildBeaconFields(OS.Driver.GetShift())[27] == "", "During 120s outage rest f[27] must be empty")
          -- Advance past 120s outage rest (and let any ~90s look-down settle & rejoin NEXT WuberFareH) -> trigger control-test NEXT -> echo self D on WuberFareH promotes NEXT to LIVE, leaves WuberTripH & immediately re-beacons f[27]=="5"
          MockState.time = MockState.time + 125
          OS.RunTickers()
          for _ = 1, 5 do MockState.time = MockState.time + 5; OS.RunTickers() end
          assert(wb.ReachFacts().nextChannel == "WuberFareH", "NEXT WuberFareH must be restored after outage rest, got " .. tostring(wb.ReachFacts().nextChannel))
          MockState.sentAddon = {}
          for _ = 1, 2 do
            if CntSent("WUBER", "CHANNEL", "WuberFareH", "D~1~") >= 1 then break end
            wb:BroadcastShift(OS.Driver.GetShift())
            MockState.time = MockState.time + 11
            OS.RunTickers()
          end
          assert(CntSent("WUBER", "CHANNEL", "WuberFareH", "D~1~") >= 1, "Post-rest missed echoes must control-test NEXT WuberFareH")
          MockState.sentAddon = {}
          local nxId = MockState.channels["WuberFareH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Orgrimmar", 25000, "open", 4), "CHANNEL", "Test Warlock", "", "", nxId, nxId .. ". WuberFareH")
          assert(wb.ActiveChannelName() == "WuberFareH" and MockState.channels["WuberTripH"] == nil, "NEXT echo must promote WuberFareH & leave dead WuberTripH")
          assert(OS.db.stats.wuberLiveChannel["EU-PvE|H"].name == "WuberFareH")
          local neN, neM = CntSent("WUBER", "CHANNEL", "WuberFareH", "D~1~")
          assert(neN >= 1 and OS.Split(neM.msg, "~")[29] == "5", "Promoted NEXT must immediately broadcast fresh D with f[27]=='5'")
          OS.Driver.Close()
        `, "17o-4 continuous echo health watch");

        // 5) Dynamic rider voice sync (locked non-driving rider switches on 3+ voices >2x; driving client starts at lowest usable #1 and puts voice cluster on Slot #2)
        const L4 = makeState(`
          MockState.channels["WuberTripH"] = 8
          MockState.channelById[8] = "WuberTripH"
        `);
        runLua(L4, helper + `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 4), "CHANNEL", "Stay One", "", "", 8, "8. WuberTripH")
          assert(wb.ReachFacts().locked == true and wb.ActiveChannelName() == "WuberTripH")
          -- 2 voices for slot 11 must NOT switch locked rider
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 11), "WHISPER", "Hop V1")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 11), "WHISPER", "Hop V2")
          assert(wb.ActiveChannelName() == "WuberTripH", "2 voices must NOT switch locked rider")
          -- 3rd voice (3 > 1*2) switches locked rider to WuberHopH (#11)
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 11), "WHISPER", "Hop V3")
          assert(wb.ActiveChannelName() == "WuberHopH", "3 voices (>2x majority) must switch locked rider to WuberHopH, got " .. tostring(wb.ActiveChannelName()))
          -- Opening driver shift starts at lowest usable #1 WuberRideH (respecting JOIN_GAP=4s after Hop V3 join); let Slot #2 join #11, then advance >60s past Slot #2 hysteresis so 4 voices for #12 keep LIVE on #1 while migrating Slot #2 to #12
          OS.Driver.Open("Orgrimmar", 25000, 3, "DriveIgnores")
          MockState.time = MockState.time + 4.5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberRideH", "Driver shift open must start at lowest usable #1 WuberRideH, got " .. tostring(wb.ActiveChannelName()))
          MockState.time = MockState.time + 5; OS.RunTickers()
          MockState.time = MockState.time + 65
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 12), "WHISPER", "Way V1")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 12), "WHISPER", "Way V2")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 12), "WHISPER", "Way V3")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 12), "WHISPER", "Way V4")
          assert(wb.ActiveChannelName() == "WuberRideH", "Driving client must keep LIVE Slot #1 on WuberRideH (never voice-switch LIVE)")
          assert(wb.ReachFacts().nextChannel == "WuberWayH" and wb.ReachFacts().nextVoice == true, "Driving client must join most-active #12 WuberWayH in Slot #2")
          OS.Driver.Close()
        `, "17o-5 dynamic rider voice sync");

        // 6) Cold-ask Q instant whisper reply inside 15s Q_QUIET (1/30s/rider, 6/60s total), retry & plain Q respect Q_QUIET
        const L5 = makeState(`
          MockState.channels["WuberTripH"] = 8
          MockState.channelById[8] = "WuberTripH"
        `);
        runLua(L5, helper + `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.Driver.Open("Orgrimmar", 25000, 3, "ColdQ")
          local aCh = wb.ActiveChannelName()
          local aId = MockState.channels[aCh]
          MockState.sentAddon = {}
          -- Cold-ask Q with f[8]=="Ab12" answers by WHISPER immediately inside 15s Q_QUIET
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31~Ab12", "CHANNEL", "Cold One", "", "", aId, aId .. ". " .. aCh)
          local w1 = CntSent("WUBER", "WHISPER", "Cold One", "D~1~")
          assert(w1 == 1, "Cold-ask Q must reply immediately by whisper, got " .. w1)
          -- Same rider within 30s is rate-limited
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31~Cd34", "CHANNEL", "Cold One", "", "", aId, aId .. ". " .. aCh)
          assert(CntSent("WUBER", "WHISPER", "Cold One", "D~1~") == 1, "Same rider within 30s must be rate-limited")
          -- Retry f[8]=="Ef562" must NOT trigger instant whisper reply
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31~Ef562", "CHANNEL", "Cold Retry", "", "", aId, aId .. ". " .. aCh)
          assert(CntSent("WUBER", "WHISPER", "Cold Retry", "D~1~") == 0, "Retry cold-ask Q must not whisper-reply")
          -- 5 more unique riders reach 6/60s budget; 7th is blocked
          for i = 2, 7 do
            OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31~Ax0" .. i, "CHANNEL", "Cold R" .. i, "", "", aId, aId .. ". " .. aCh)
          end
          assert(CntSent("WUBER", "WHISPER", "Cold R6", "D~1~") == 1, "6th cold-Q within 60s must reply")
          assert(CntSent("WUBER", "WHISPER", "Cold R7", "D~1~") == 0, "7th cold-Q within 60s must be capped")
          -- Plain Q inside 15s Q_QUIET must not channel-reply
          MockState.time = MockState.time + 4
          OS.RunTickers()
          assert(CntSent("WUBER", "CHANNEL", aCh, "D~1~") == 0, "Plain Q inside 15s Q_QUIET must not broadcast D")
          OS.Driver.Close()
        `, "17o-6 cold-ask Q whisper reply");

        // 7) Wuber 2.9.31 f[35] packed driver relay (open row decoded, gone 'g' skipped, legacy Name| still works)
        const L6 = makeState(`
          MockState.channels["WuberTripH"] = 8
          MockState.channelById[8] = "WuberTripH"
        `);
        runLua(L6, helper + `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          MockState.sentAddon = {}
          -- Open row: nd=3 (50000='D0S'), st=0 (o), mark=1 -> head=25 ('P'); idx='1', age='0A' -> "P10AD0SEmi Lthxwtg@Orgrimmar"
          -- Gone row: nd=0, st=3 (g), mark=1 -> head=7 ('7'); idx='1', age='05' -> "7105Gone Lock@Orgrimmar"
          -- Legacy row: "Leg Lock|d|100"
          local f35 = "P10AD0SEmi Lthxwtg@Orgrimmar;7105Gone Lock@Orgrimmar;Leg Lock|d|100"
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 4, f35), "CHANNEL", "Relay Src", "", "", 8, "8. WuberTripH")
          MockState.time = MockState.time + 5
          OS.RunTickers()
          assert(CntSent("WUBER", "WHISPER", "Emi Lthxwtg", "Q~1~") == 1, "Must decode packed open f[35] row and whisper Q to Emi Lthxwtg")
          assert(CntSent("WUBER", "WHISPER", "Leg Lock", "Q~1~") == 1, "Legacy Name| f[35] format must still work")
          assert(CntSent("WUBER", "WHISPER", "Gone Lock", "Q~1~") == 0, "Packed 'g' gone row must be skipped")
        `, "17o-7 f[35] packed relay decode");

        // 8) Co-residency (IsWuberLoaded) & Test Mode emit 0 NEXT joins, 0 look-down probes, 0 cold-Q replies
        const L7 = makeState(`
          MockState.channels["WuberTripH"] = 8
          MockState.channelById[8] = "WuberTripH"
        `);
        runLua(L7, helper + `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          -- Test Mode
          OS.db.ui.testMode = true
          MockState.joinedAttempts = {}; MockState.sentAddon = {}
          OS.Driver.Open("Orgrimmar", 25000, 3, "TM")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31~Tm01", "CHANNEL", "Tm Rider", "", "", 8, "8. WuberTripH")
          MockState.time = MockState.time + 15
          OS.RunTickers()
          assert(#MockState.joinedAttempts == 0 and #MockState.sentAddon == 0 and wb.ReachFacts().nextChannel == "", "Test Mode must emit 0 NEXT/look-down/cold-Q")
          OS.Driver.Close()
          OS.db.ui.testMode = false
          -- Co-residency (Wuber loaded)
          C_AddOns = { IsAddOnLoaded = function(n) return n == "Wuber" end }
          IsAddOnLoaded = C_AddOns.IsAddOnLoaded
          MockState.joinedAttempts = {}; MockState.sentAddon = {}
          OS.Driver.Open("Orgrimmar", 25000, 3, "CoRes")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31~Cr01", "CHANNEL", "Cr Rider", "", "", 8, "8. WuberTripH")
          MockState.time = MockState.time + 15
          OS.RunTickers()
          local wubJoins = 0
          for i = 1, #MockState.joinedAttempts do
            if tostring(MockState.joinedAttempts[i]):sub(1, 5):lower() == "wuber" then wubJoins = wubJoins + 1 end
          end
          assert(wubJoins == 0 and CntSent("WUBER", "WHISPER", "Cr Rider", "D~1~") == 0 and wb.ReachFacts().nextChannel == "", "Co-resident Wuber must emit 0 NEXT/look-down/cold-Q")
          OS.Driver.Close()
        `, "17o-8 co-residency and Test Mode guards");
      });

      // 17p. Wuber 2.9.31 walk startup parity: no 24h saved slot, drivers start lowest usable, 6h persisted refusals, 3s START_LOOK & 30m->2h->8h skip ladder
      runSub("17p", () => {
        const makeState = (pre = "") => createLuaState(`
          MockState.realm = ""
          MockState.normalizedRealm = ""
          MockState.guid = "Player-6939-00001234"
          MockState.channels = { General = 1, Trade = 2, Services = 4, OpenSummonH = 7, SummonersUnion = 6 }
          MockState.channelById = { [1] = "General", [2] = "Trade", [4] = "Services", [6] = "SummonersUnion", [7] = "OpenSummonH" }
          ${pre}
        `);

        // 1) No 24h stuck saved slot: 2h-old wuberLiveChannel ignored -> #1 WuberRideH; fresh 10m used for rider
        const L1 = makeState(`
          OpenSummonDB = { schemaVersion = 2, stats = { wuberLiveChannel = { ["EU-PvE|H"] = { name = "WuberLaneH", slot = 8, ts = 1735500000 - 7200 } } } }
        `);
        runLua(L1, `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          assert(OS.AdapterHost.Get("wuber").ActiveChannelName() == "WuberRideH", "2h-old saved wuberLiveChannel must be ignored")
        `, "17p-1a stale 2h saved ignored");

        const L1b = makeState(`
          OpenSummonDB = { schemaVersion = 2, stats = { wuberLiveChannel = { ["EU-PvE|H"] = { name = "WuberTripH", slot = 4, ts = 1735500000 - 600 } } } }
        `);
        runLua(L1b, `
          local OS = OpenSummon
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          assert(OS.AdapterHost.Get("wuber").ActiveChannelName() == "WuberTripH", "Fresh 10m saved wuberLiveChannel must still be used for non-driving rider")
        `, "17p-1b fresh 10m saved used for rider");

        // 2) Drivers never start on saved wuberLiveChannel (even 5m fresh)
        const L2 = makeState(`
          OpenSummonDB = { schemaVersion = 2, stats = { wuberLiveChannel = { ["EU-PvE|H"] = { name = "WuberLaneH", slot = 8, ts = 1735500000 - 300 } } } }
        `);
        runLua(L2, `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          local H = OS.AdapterHost
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          assert(wb.ActiveChannelName() == "WuberLaneH", "Rider starts on fresh 5m saved WuberLaneH")
          OS.Driver.Open("Orgrimmar", 25000, 3, "DrvStart")
          H.SetEnabled("wuber", false)
          H.SetEnabled("wuber", true)
          assert(wb.ActiveChannelName() == "WuberRideH", "Driver must ignore saved wuberLiveChannel and start at #1 WuberRideH, got " .. tostring(wb.ActiveChannelName()))
          OS.Driver.Close()
        `, "17p-2 driver ignores saved channel");

        // 3) 6h persisted refusal: pending until later slot echoes, rider retries #1 fresh across /reload, driver recalls capped at 30m & expires after 21601s
        const L3 = makeState();
        runLua(L3, `
          local OS = OpenSummon
          local H = OS.AdapterHost
          local wb = H.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          assert(wb.ActiveChannelName() == "WuberRideH")
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "NOT_ALLOWED_IN_CHANNEL", "", "", "WuberRideH", "", "", 0, 0, "WuberRideH")
          local rf0 = OS.db.stats.wuberRefusedChannels and OS.db.stats.wuberRefusedChannels["EU-PvE|H"]
          assert(not rf0 or rf0["wuberrideh"] == nil, "Refusal must stay pending until a later slot echoes")
          -- Walk to #2 WuberLiftH and receive echo -> commits refusal to wuberRefusedChannels
          MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberLiftH")
          local liftId = MockState.channels["WuberLiftH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Test Warlock", "", "", liftId, liftId .. ". WuberLiftH")
          assert(OS.db.stats.wuberRefusedChannels["EU-PvE|H"]["wuberrideh"] ~= nil, "Refusal must persist once later slot echoes")
          -- Non-driving rider /reload ignores prior-session #1 refusal (retries #1 fresh)
          H.SetEnabled("wuber", false)
          MockState.time = MockState.time + 5
          H.SetEnabled("wuber", true)
          assert(wb.ActiveChannelName() == "WuberRideH", "Non-driving rider must retry #1 WuberRideH fresh across sessions, got " .. tostring(wb.ActiveChannelName()))
          -- Driver /reload recalls persisted refusal (capped 30m) and skips #1 to #2 WuberLiftH
          OS.Driver.Open("Orgrimmar", 25000, 3, "RefDrv")
          H.SetEnabled("wuber", false)
          MockState.time = MockState.time + 5
          H.SetEnabled("wuber", true)
          assert(wb.ActiveChannelName() == "WuberLiftH", "Driver must recall persisted 6h refusal and skip #1 to #2 WuberLiftH, got " .. tostring(wb.ActiveChannelName()))
          -- Advance past 6h (21601s) -> refusal expires and driver tries #1 again
          MockState.epoch = MockState.epoch + 21601
          H.SetEnabled("wuber", false)
          MockState.time = MockState.time + 5
          H.SetEnabled("wuber", true)
          assert(wb.ActiveChannelName() == "WuberRideH", "Expired 6h refusal must allow #1 WuberRideH again, got " .. tostring(wb.ActiveChannelName()))
          OS.Driver.Close()
        `, "17p-3 6h persisted refusal");

        // 4) New shift START_LOOK = 3s waits for LIVE echo, re-checks persisted refused slot & clears refusal on echo
        const L4 = makeState(`
          MockState.channels["WuberTripH"] = 8
          MockState.channelById[8] = "WuberTripH"
          OpenSummonDB = { schemaVersion = 2, stats = { wuberRefusedChannels = { ["EU-PvE|H"] = { wuberrideh = 1735500000 - 120 } } } }
        `);
        runLua(L4, `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          assert(wb.ActiveChannelName() == "WuberTripH")
          OS.Driver.Open("Orgrimmar", 25000, 3, "StartLook3s")
          assert(wb.ActiveChannelName() == "WuberLiftH", "Driver shift open with #1 refused must start at lowest usable #2 WuberLiftH, got " .. tostring(wb.ActiveChannelName()))
          -- Without LIVE echo yet, 3s probe waits (does not probe #1 prematurely)
          MockState.time = MockState.time + 3.5
          OS.RunTickers()
          assert(MockState.channels["WuberRideH"] == nil, "START_LOOK=3s must wait for LIVE echo before probing #1")
          -- Deliver LIVE echo on #2 WuberLiftH -> next 3s tick probes #1 WuberRideH
          local f = {}; for i = 1, 35 do f[i] = "" end
          f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[13], f[16], f[29], f[32] =
            "Orgrimmar", "1454", "452", "638", "25000", "summon", "open", "1", "3", "H", "2.9.31", "0", "1", "A", "A6939"
          local lId = MockState.channels["WuberLiftH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(f, "~"), "CHANNEL", "Test Warlock", "", "", lId, lId .. ". WuberLiftH")
          MockState.time = MockState.time + 3.5
          OS.RunTickers()
          MockState.time = MockState.time + 4.5
          OS.RunTickers()
          local rId = MockState.channels["WuberRideH"]
          assert(rId ~= nil, "START_LOOK=3s must probe persisted refused #1 WuberRideH after LIVE echo")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "D~1~" .. table.concat(f, "~"), "CHANNEL", "Test Warlock", "", "", rId, rId .. ". WuberRideH")
          assert(wb.ActiveChannelName() == "WuberRideH", "Echo on #1 must promote to WuberRideH")
          assert(OS.db.stats.wuberRefusedChannels["EU-PvE|H"]["wuberrideh"] == nil, "Echo on #1 must clear persisted refusal")
          OS.Driver.Close()
        `, "17p-4 3s START_LOOK clears refusal");

        // 5) Session skip ladder: #2 goes 30m -> 2h -> 8h; #1 stays capped at 30m
        const L5 = makeState();
        runLua(L5, `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          local function LockCur(ch)
            OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", ch, "", "", 0, 0, ch)
            MockState.time = MockState.time + 5; OS.RunTickers()
          end
          assert(wb.ActiveChannelName() == "WuberRideH")
          LockCur("WuberRideH") -- #1 lock 1 -> 1800s
          assert(wb.ActiveChannelName() == "WuberLiftH")
          LockCur("WuberLiftH") -- #2 lock 1 -> 1800s
          assert(wb.ActiveChannelName() == "WuberRoadH")
          -- At +1700s, #1 and #2 still skipped
          MockState.time = MockState.time + 1700; OS.RunTickers()
          wb.ResetWalk(true); MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberRoadH", "At +1700s #1/#2 must remain skipped, got " .. tostring(wb.ActiveChannelName()))
          -- At +1805s, both expired -> back to #1
          MockState.time = MockState.time + 105; OS.RunTickers()
          wb.ResetWalk(true); MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberRideH", "At +1805s #1 must clear, got " .. tostring(wb.ActiveChannelName()))
          LockCur("WuberRideH") -- #1 lock 2 -> STILL 1800s (capped!)
          assert(wb.ActiveChannelName() == "WuberLiftH")
          LockCur("WuberLiftH") -- #2 lock 2 -> 7200s (2h!)
          assert(wb.ActiveChannelName() == "WuberRoadH")
          -- After 1805s: #1 clears (capped 30m), #2 STILL skipped (2h)
          MockState.time = MockState.time + 1805; OS.RunTickers()
          wb.ResetWalk(true); MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberRideH", "#1 2nd lock must stay capped at 30m")
          LockCur("WuberRideH") -- #1 lock 3 -> skips to #3 because #2 is locked 2h
          assert(wb.ActiveChannelName() == "WuberRoadH", "#2 2nd lock must still be skipped at 30m, got " .. tostring(wb.ActiveChannelName()))
          -- After 7100s total since #2 lock 2: #2 still skipped
          MockState.time = MockState.time + 5295; OS.RunTickers()
          wb.ResetWalk(true); MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberRideH")
          LockCur("WuberRideH")
          assert(wb.ActiveChannelName() == "WuberRoadH", "#2 2nd lock must still be skipped at +7100s")
          -- After 7205s total: #2 clears (#1 still skipped from 110s ago -> ResetWalk lands straight on #2!)
          MockState.time = MockState.time + 110; OS.RunTickers()
          wb.ResetWalk(true); MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberLiftH", "#2 2nd lock must clear at +7205s, got " .. tostring(wb.ActiveChannelName()))
          LockCur("WuberLiftH") -- #2 lock 3 -> 28800s (8h!)
          assert(wb.ActiveChannelName() == "WuberRoadH")
          -- After 28700s: #2 still skipped
          MockState.time = MockState.time + 28700; OS.RunTickers()
          wb.ResetWalk(true); MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberRideH")
          LockCur("WuberRideH")
          assert(wb.ActiveChannelName() == "WuberRoadH", "#2 3rd lock must still be skipped at +28700s")
          -- After 28805s: #2 clears (#1 still skipped from 110s ago -> ResetWalk lands straight on #2!)
          MockState.time = MockState.time + 110; OS.RunTickers()
          wb.ResetWalk(true); MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberLiftH", "#2 3rd lock must clear at +28805s, got " .. tostring(wb.ActiveChannelName()))
        `, "17p-5 session skip ladder 30m->2h->8h");
      });

      // 17q. Phase 2: Slot #2 Most Active Channel (Wuber + Wyft), hysteresis, M.lx outbox deferral, Wyft->Wuber OwnN isolation & Slot #1 walk-parity fixes
      runSub("17q", () => {
        const makeState = (pre = "") => createLuaState(`
          MockState.realm = ""
          MockState.normalizedRealm = ""
          MockState.guid = "Player-6939-00001234"
          MockState.channels = { General = 1, Trade = 2, Services = 4, OpenSummonH = 7, SummonersUnion = 6, WuberRideH = 8, WyftRideH = 9 }
          MockState.channelById = { [1] = "General", [2] = "Trade", [4] = "Services", [6] = "SummonersUnion", [7] = "OpenSummonH", [8] = "WuberRideH", [9] = "WyftRideH" }
          ${pre}
        `);
        const helper = `
          local function MkD(dest, price, st, slot, rs, tag)
            local f = {}
            for i = 1, 35 do f[i] = "" end
            f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9], f[10], f[11], f[13], f[16] =
              dest or "Orgrimmar", "1454", "452", "638", tostring(price ~= nil and price or 20000), "summon", st or "open", "1", "3", "H", "2.9.31", "0", "1"
            f[27] = slot and tostring(slot) or ""
            f[29] = rs or "A"
            f[32] = tag or "A6939"
            return "D~1~" .. table.concat(f, "~")
          end
          local function CntSent(pfx, ct, chanSub, kindPfx)
            local n, last = 0, nil
            for i = 1, #MockState.sentAddon do
              local m = MockState.sentAddon[i]
              local chOk = true
              if chanSub then
                local nm = type(m.target) == "number" and MockState.channelById[m.target] or tostring(m.target or "")
                chOk = nm:lower() == chanSub:lower()
              end
              if m.prefix == pfx and (not ct or m.chatType == ct) and chOk and (not kindPfx or m.msg:sub(1, #kindPfx) == kindPfx) then
                n = n + 1; last = m
              end
            end
            return n, last
          end
        `;

        // 1) Slot #2 Most Active Channel (Wuber >=10000 + Wyft 0c), 1-account spoof rejected, hysteresis (tie & <60s hold; >60s + 4v3 migrates w/ X & fresh LIVE D), price < MP teardown
        const L1 = makeState();
        runLua(L1, helper + `
          local OS = OpenSummon
          local wb, wy = OS.AdapterHost.Get("wuber"), OS.AdapterHost.Get("wyft")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.Driver.Open("Orgrimmar", 25000, 3, "Slot2Test")
          assert(wb.ActiveChannelName() == "WuberRideH" and wy.ActiveChannelName() == "WyftRideH")
          -- 1-account whisper & channel spoof for #6 must NOT qualify for Slot #2 -> falls back to NEXT #2 WuberLiftH
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 6), "WHISPER", "Spoof One")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 6), "CHANNEL", "Spoof Two", "", "", 8, "8. WuberRideH")
          -- Wait: 2 distinct accounts (1 channel + 1 whisper) = c==2 with chOk==true -> test 1-account alone first on Wyft (shared WUBER prefix on WyftRideH)!
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 0, "open", 6), "CHANNEL", "Single Wyft", "", "", 9, "9. WyftRideH")
          MockState.time = MockState.time + 4.5; OS.RunTickers()
          assert(wy.ReachFacts().nextChannel == "WyftLiftH" and wy.ReachFacts().nextVoice == false, "1-account channel spoof must be rejected; Wyft must fall back to NEXT #2 WyftLiftH, got " .. tostring(wy.ReachFacts().nextChannel))
          -- 2nd distinct channel voice on Wyft qualifies #6 WyftRouteH immediately + sends copy D (f[27]=="1")
          MockState.sentAddon = {}
          MockState.time = MockState.time + 5
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 0, "open", 6), "CHANNEL", "Second Wyft", "", "", 9, "9. WyftRideH")
          assert(wy.ReachFacts().nextChannel == "WyftRouteH" and wy.ReachFacts().nextVoice == true, "2 channel voices must join #6 WyftRouteH in Slot #2")
          local wyCN, wyCM = CntSent("WUBER", "CHANNEL", "WyftRouteH", "D~1~")
          assert(wyCN >= 1 and OS.Split(wyCM.msg, "~")[29] == "1", "Voice-chosen Wyft Slot #2 must immediately send copy D with f[27]=='1'")

          -- Wuber: 1 whisper spoof alone on #7 rejected; 3 whispers on #6 already beaten by 2 channel-backed voices above -> add 3rd voice for #6 WuberRouteH
          assert(wb.ReachFacts().nextChannel == "WuberRouteH" and wb.ReachFacts().nextVoice == true, "2 channel-backed voices must join #6 WuberRouteH in Slot #2, got " .. tostring(wb.ReachFacts().nextChannel))
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 6), "WHISPER", "Wub V3")
          -- 3 voices for #7 (3-vs-3 tie) within <60s -> must hold incumbent #6
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 7), "WHISPER", "Whl V1")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 7), "WHISPER", "Whl V2")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 7), "WHISPER", "Whl V3")
          assert(wb.ReachFacts().nextChannel == "WuberRouteH", "3-vs-3 tie must hold incumbent #6 WuberRouteH")
          -- 4th voice for #7 while <60s cooldown active -> STILL holds incumbent #6
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 7), "WHISPER", "Whl V4")
          assert(wb.ReachFacts().nextChannel == "WuberRouteH", "<60s cooldown must hold incumbent #6 WuberRouteH even on 4-vs-3")
          -- Advance >60s -> strict 4-vs-3 win migrates Slot #2 to #7 WuberWheelH, sends X on old #6, fresh D on LIVE #1, copy D on new #7
          local oldRtId = MockState.channels["WuberRouteH"]
          MockState.time = MockState.time + 65
          MockState.sentAddon = {}
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 7), "WHISPER", "Whl V4")
          assert(wb.ReachFacts().nextChannel == "WuberWheelH" and wb.ReachFacts().nextVoice == true, ">60s + 4-vs-3 must migrate Slot #2 to WuberWheelH, got " .. tostring(wb.ReachFacts().nextChannel))
          assert(MockState.channels["WuberRouteH"] == nil, "Migrating Slot #2 must leave old #6 WuberRouteH")
          local xOld = 0
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "WUBER" and m.chatType == "CHANNEL" and m.target == oldRtId and m.msg:sub(1, 4) == "X~1~" then xOld = xOld + 1 end
          end
          local dLive = CntSent("WUBER", "CHANNEL", "WuberRideH", "D~1~")
          local dNewN, dNewM = CntSent("WUBER", "CHANNEL", "WuberWheelH", "D~1~")
          assert(xOld >= 1 and dLive >= 1 and dNewN >= 1 and OS.Split(dNewM.msg, "~")[29] == "1", "Migration must send X on old #6 (" .. xOld .. "), fresh D on LIVE #1 (" .. dLive .. "), and copy D (f[27]=='1') on new #7 (" .. dNewN .. ")")

          -- Lowering shift price to 0 (< MP=10000): Wuber tears down Slot #2 with X + leaves it and sends X on LIVE; Wyft stays broadcasting at 0c
          MockState.sentAddon = {}
          local whId = MockState.channels["WuberWheelH"]
          OS.Driver.SetPrice(0)
          local xWubLive, xWubNx = 0, 0
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "WUBER" and m.chatType == "CHANNEL" and m.msg:sub(1, 4) == "X~1~" then
              if m.target == 8 then xWubLive = xWubLive + 1 elseif m.target == whId then xWubNx = xWubNx + 1 end
            end
          end
          assert(xWubLive >= 1 and xWubNx >= 1 and MockState.channels["WuberWheelH"] == nil, "Lowering price < MP must send X on both Wuber LIVE & Slot #2 and leave Slot #2")
          assert(wy.ReachFacts().nextChannel == "WyftRouteH", "Wyft (minPrice=0) must keep Slot #2 active on 0c shift")
          -- CloseShift on 0c shift (after +5s to refill ChannelOutbox burst tokens spent by SetPrice) sends X on both Wyft LIVE and Wyft Slot #2 and leaves Wyft Slot #2
          MockState.time = MockState.time + 5; OS.RunTickers()
          MockState.sentAddon = {}
          local wyNxId = MockState.channels["WyftRouteH"]
          OS.Driver.Close()
          local xWyLive, xWyNx = 0, 0
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "WUBER" and m.chatType == "CHANNEL" and m.msg:sub(1, 4) == "X~1~" then
              if m.target == 9 then xWyLive = xWyLive + 1 elseif m.target == wyNxId then xWyNx = xWyNx + 1 end
            end
          end
          assert(xWyLive >= 1 and xWyNx >= 1 and MockState.channels["WyftRouteH"] == nil, "CloseShift must send X on both Wyft LIVE & Slot #2 and leave Slot #2")
        `, "17q-1 Slot #2 Most Active Channel, hysteresis, Wyft 0c & price<MP teardown");

        // 2) obTok==0 CloseShift defers LeaveChan so Outbox.FlushCloseNow / Drain delivers X on Slot #2
        const L2 = makeState();
        runLua(L2, helper + `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.AdapterHost.SetEnabled("wyft", false)
          OS.Driver.Open("Orgrimmar", 25000, 3, "OutboxDefer")
          MockState.time = MockState.time + 5
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 6), "WHISPER", "Ob V1")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 6), "WHISPER", "Ob V2")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 20000, "open", 6), "WHISPER", "Ob V3")
          MockState.time = MockState.time + 4.5; OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "WuberRouteH", "Expected Slot #2 WuberRouteH, got " .. tostring(wb.ReachFacts().nextChannel))
          -- Drain all 6 ChannelOutbox burst tokens right before CloseShift
          for i = 1, 7 do
            OS.ChannelOutbox.Enqueue("OPENSUM", "W", "W~1~Loc" .. i .. "~10000~H~30", "CHANNEL", 7, "OpenSummonH", { adapterId = "native", coalesceKey = "W" .. i })
          end
          MockState.sentAddon = {}
          local rtId = MockState.channels["WuberRouteH"]
          OS.Driver.Close()
          assert(MockState.channels["WuberRouteH"] == rtId, "When obTok==0 queues X (sn==0), M.lx must defer LeaveChan so X is not dropped")
          local flushed = OS.ChannelOutbox.FlushCloseNow()
          assert(flushed >= 1, "FlushCloseNow must deliver queued X while Slot #2 is still joined")
          local xSent = 0
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "WUBER" and m.target == rtId and m.msg:sub(1, 4) == "X~1~" then xSent = xSent + 1 end
          end
          assert(xSent >= 1, "Queued X on Slot #2 must be delivered on FlushCloseNow")
          MockState.time = MockState.time + 3.5; OS.RunTickers()
          assert(MockState.channels["WuberRouteH"] == nil, "Deferred LeaveChan must leave Slot #2 after 3s")
        `, "17q-2 obTok==0 deferred CloseShift leave");

        // 3) Wyft->Wuber OwnN cross-bridge isolation & <1g whisper voice filter + async YOU_JOINED copy D + chanIndex==0 guard + OnIC refusal mark
        const L3 = makeState();
        runLua(L3, helper + `
          local OS = OpenSummon
          local wb, wy = OS.AdapterHost.Get("wuber"), OS.AdapterHost.Get("wyft")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          -- Seed Wyft known driver and run Wyft WhisperDiscoveryRound -> only wyft has wdDrv["wyftonly*"]
          OS.db.stats.wyftKnownDrivers = {
            wyftonly1 = { name = "Wyft Only1", rawName = "Wyft Only1", ts = MockState.epoch, ruleset = "EU-PvE", faction = "H" },
            wyftonly2 = { name = "Wyft Only2", rawName = "Wyft Only2", ts = MockState.epoch, ruleset = "EU-PvE", faction = "H" },
            wyftonly3 = { name = "Wyft Only3", rawName = "Wyft Only3", ts = MockState.epoch, ruleset = "EU-PvE", faction = "H" },
          }
          wy:WhisperDiscoveryRound(true)
          for i = 1, 4 do MockState.time = MockState.time + 1.2; OS.RunTickers() end
          OS.Driver.Open("Orgrimmar", 25000, 3, "IsoTest")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Orgrimmar", 25000, "open", ""), "CHANNEL", "Test Warlock", "", "", 8, "8. WuberRideH")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Orgrimmar", 25000, "open", ""), "CHANNEL", "Test Warlock", "", "", 9, "9. WyftRideH")
          MockState.time = MockState.time + 5
          -- Whispered D replies from Wyft-queried drivers (even with price 25000) must go ONLY to Wyft, NOT leak into Wuber S.vcs
          for i = 1, 3 do
            OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 25000, "open", 6), "WHISPER", "Wyft Only" .. i)
          end
          MockState.time = MockState.time + 4.5; OS.RunTickers()
          assert(wy.ReachFacts().nextChannel == "WyftRouteH" and wy.ReachFacts().nextVoice == true, "Wyft must receive its own whisper discovery replies and pick #6 WyftRouteH, got " .. tostring(wy.ReachFacts().nextChannel))
          assert(wb.ReachFacts().nextChannel ~= "WuberRouteH", "Wuber must NOT leak Wyft whisper discovery voices into Wuber Slot #2, got " .. tostring(wb.ReachFacts().nextChannel))
          -- Unsolicited <1g (0c) whispered D from 3 drivers must NOT pollute Wuber S.vcs
          for i = 1, 3 do
            OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 0, "open", 7), "WHISPER", "Free Drv" .. i)
          end
          MockState.time = MockState.time + 4.5; OS.RunTickers()
          assert(wb.ReachFacts().nextChannel ~= "WuberWheelH", "<1g whispered Ds must not pollute Wuber Slot #2 voices")
          OS.Driver.Close()

          -- Async YOU_JOINED on voice-chosen S.nP sends copy D once; YOU_CHANGED does not double-send; chanIndex==0 ignored
          OS.AdapterHost.SetEnabled("wyft", false)
          OS.Driver.Open("Orgrimmar", 25000, 3, "AsyncSlot2")
          MockState.time = MockState.time + 4.5; OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "WuberLiftH", "Pre-voice NEXT fallback should be WuberLiftH")
          MockState.time = MockState.time + 5
          function JoinTemporaryChannel(name) MockState.joinedAttempts[#MockState.joinedAttempts + 1] = name end
          function JoinChannelByName(name) JoinTemporaryChannel(name) end
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 25000, "open", 8), "WHISPER", "As V1")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 25000, "open", 8), "WHISPER", "As V2")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 25000, "open", 8), "WHISPER", "As V3")
          MockState.sentAddon = {}
          -- chanIndex==0 YOU_CHANGED must be ignored
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_CHANGED", "", "", "WuberLaneH", "", "", 0, 0, "WuberLaneH")
          assert(wb.ReachFacts().nextChannel == "", "YOU_CHANGED with chanIndex==0 must be ignored")
          -- Real async YOU_JOINED (chanIndex==14) sends exactly 1 copy D (f[27]=="1")
          MockState.channels["WuberLaneH"] = 14; MockState.channelById[14] = "WuberLaneH"
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "14. WuberLaneH", "", "", 0, 14, "WuberLaneH")
          assert(wb.ReachFacts().nextChannel == "WuberLaneH" and wb.ReachFacts().nextVoice == true)
          local c1, m1 = CntSent("WUBER", "CHANNEL", "WuberLaneH", "D~1~")
          assert(c1 == 1 and OS.Split(m1.msg, "~")[29] == "1", "Async YOU_JOINED on voice Slot #2 must send exactly 1 copy D with f[27]=='1', got " .. c1)
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_CHANGED", "", "", "14. WuberLaneH", "", "", 0, 14, "WuberLaneH")
          assert(CntSent("WUBER", "CHANNEL", "WuberLaneH", "D~1~") == 1, "YOU_CHANGED on same Slot #2 must not double-send copy D")
          OS.Driver.Close()
        `, "17q-3 Wyft->Wuber OwnN isolation, <1g filter & async Slot #2 YOU_JOINED");

        // 4) #1186 Slot #1 parity: co-residency IsWL() guards, FnJS lowest slot, LOAD_QUIET=30s, outage rest when S.nx==nil (18/20), minPrice=10000 active-driver gate & NEXT copy ping-pong guard
        const L4 = makeState(`
          MockState.channels["WuberLiftH"] = 11
          MockState.channelById[11] = "WuberLiftH"
        `);
        runLua(L4, helper + `
          local OS = OpenSummon
          local wb, wy = OS.AdapterHost.Get("wuber"), OS.AdapterHost.Get("wyft")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          -- FnJS prefers lowest joined usable slot (#1 WuberRideH over #2 WuberLiftH)
          assert(wb.ActiveChannelName() == "WuberRideH", "FnJS must pick lowest joined slot #1 WuberRideH over #2 WuberLiftH, got " .. tostring(wb.ActiveChannelName()))

          -- Free shift (price=0 < MP=10000): Wuber does NOT join NEXT or suppress rider RecV; Wyft (MP=0) joins NEXT normally
          MockState.channels["WuberLiftH"] = nil; MockState.channelById[11] = nil
          OS.Driver.Open("Orgrimmar", 0, 3, "FreeGate")
          MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "", "Wuber must NOT join NEXT on <10000c shift")
          assert(wy.ReachFacts().nextChannel == "WyftLiftH", "Wyft (minPrice=0) must join NEXT on 0c shift")
          OS.Driver.Close()

          -- NEXT copy ping-pong guard: peer D on NEXT #2 with f[27]=="1" (another Slot #1 driver's copy) must NOT trigger M.sc()
          OS.AdapterHost.SetEnabled("wyft", false)
          OS.Driver.Open("Orgrimmar", 25000, 3, "PingPong")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Orgrimmar", 25000, "open", ""), "CHANNEL", "Test Warlock", "", "", 8, "8. WuberRideH")
          MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "WuberLiftH", "Expected NEXT WuberLiftH, got " .. tostring(wb.ReachFacts().nextChannel))
          MockState.sentAddon = {}
          local lId = MockState.channels["WuberLiftH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 25000, "open", 1), "CHANNEL", "Other S1 Drv", "", "", lId, lId .. ". WuberLiftH")
          MockState.time = MockState.time + 3; OS.RunTickers()
          assert(CntSent("WUBER", "CHANNEL", "WuberLiftH", "D~1~") == 0, "Copy D with f[27]=='1' on NEXT #2 must NOT trigger ping-pong M.sc()")
          OS.Driver.Close()

          -- Outage rest when S.nx==nil (18/20 cap): 2 missed echoes must NOT blindly AdvS-skip LIVE
          for i = 1, 12 do local nm = "Fill" .. i; MockState.channels[nm] = 30 + i; MockState.channelById[30 + i] = nm end
          OS.Driver.Open("Orgrimmar", 25000, 3, "CapRest")
          MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "", "18/20 cap must leave S.nx nil")
          -- Miss #1 + Miss #2 with S.nx==nil -> enters 120s outage rest, keeps LIVE WuberRideH intact, sets f[27]==""
          MockState.time = MockState.time + 11; OS.RunTickers()
          wb:BroadcastShift(OS.Driver.GetShift())
          MockState.time = MockState.time + 11; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberRideH" and MockState.channels["WuberRideH"] ~= nil, "Echo miss with S.nx==nil must NOT blindly AdvS-skip LIVE")
          assert(wb.BuildBeaconFields(OS.Driver.GetShift())[27] == "", "Outage rest with S.nx==nil must clear f[27]")
          OS.Driver.Close()
          for i = 1, 12 do local nm = "Fill" .. i; MockState.channels[nm] = nil; MockState.channelById[30 + i] = nil end

          -- LOAD_QUIET = 30s: YOU_LEFT & ArmE silence inside 30s after LOADING_SCREEN_DISABLED must NOT leave/skip LIVE
          OS.AdapterHost.SetEnabled("wuber", false)
          MockState.channels["WuberRideH"] = 8; MockState.channelById[8] = "WuberRideH"
          OS.AdapterHost.SetEnabled("wuber", true)
          OS.FireWowEvent("LOADING_SCREEN_ENABLED")
          OS.FireWowEvent("LOADING_SCREEN_DISABLED")
          MockState.time = MockState.time + 12; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberRideH" and MockState.channels["WuberRideH"] ~= nil, "LOAD_QUIET=30s must suppress ArmE silence skip")
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "8. WuberRideH", "", "", 0, 8, "WuberRideH")
          assert(wb.ActiveChannelName() == "WuberRideH", "LOAD_QUIET=30s must suppress YOU_LEFT failover")

          -- Co-residency IsWL() guard: OnCN/OnPw/OnCU must NOT leave Wuber's channel or write refusals, and LkLv must NOT mask conflict via S.lock=true
          MockState.time = MockState.time + 35
          C_AddOns = { IsAddOnLoaded = function(n) return n == "Wuber" end }
          IsAddOnLoaded = C_AddOns.IsAddOnLoaded
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 25000, "open", 1), "CHANNEL", "CoRes Peer", "", "", 8, "8. WuberRideH")
          assert(wb.ReachFacts().locked == false and wb.ReachFacts().wuberConflict == true, "Co-resident LkLv must NOT set S.lock=true and mask wuberConflict")
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "WRONG_PASSWORD", "", "", "8. WuberRideH", "", "", 0, 8, "WuberRideH")
          OS.FireWowEvent("CHANNEL_PASSWORD_REQUEST", "WuberRideH")
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE_USER", "PASSWORD_CHANGED", "", "", "8. WuberRideH", "", "", 0, 8, "WuberRideH")
          assert(MockState.channels["WuberRideH"] == 8, "Co-resident OnCN/OnPw/OnCU must NEVER call LeaveChan on Wuber's channel")
        `, "17q-4 #1186 Slot #1 parity: FnJS, free-shift gate, ping-pong, S.nx==nil outage rest, LOAD_QUIET & co-residency");

        // 5) Reviewer regressions: THROTTLED/MUTED/YOU_LEFT do not persist 6h refusal, combat/loading does not wedge S.lC/S.nP, LkLv preserves START_LOOK=3s, async shift-open emits 0 ghost D on old rider slot
        const L5 = makeState();
        runLua(L5, helper + `
          local OS = OpenSummon
          local wb = OS.AdapterHost.Get("wuber")
          OS.FireWowEvent("ADDON_LOADED", "OpenSummon")
          OS.FireWowEvent("PLAYER_LOGIN")
          OS.AdapterHost.SetEnabled("wyft", false)
          -- THROTTLED on #1 WuberRideH walks to #2, echo on #2 must NOT persist 6h refusal for #1
          OS.FireWowEvent("CHAT_MSG_CHANNEL_NOTICE", "THROTTLED", "", "", "WuberRideH", "", "", 0, 0, "WuberRideH")
          MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ActiveChannelName() == "WuberLiftH")
          local id2 = MockState.channels["WuberLiftH"]
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", "Q~1~1~~~~~~2.9.31", "CHANNEL", "Test Warlock", "", "", id2, id2 .. ". WuberLiftH")
          local rft = OS.db.stats.wuberRefusedChannels and OS.db.stats.wuberRefusedChannels["EU-PvE|H"]
          assert(not rft or rft["wuberrideh"] == nil, "THROTTLED must NEVER persist 6h refusal in wuberRefusedChannels")

          -- Async shift-open from rider slot #4 WuberTripH emits 0 ghost D on #4
          OS.AdapterHost.SetEnabled("wuber", false)
          MockState.channels["WuberRideH"] = nil; MockState.channelById[8] = nil
          MockState.channels["WuberLiftH"] = nil; MockState.channelById[id2] = nil
          MockState.channels["WuberTripH"] = 12; MockState.channelById[12] = "WuberTripH"
          MockState.time = MockState.time + 5
          OS.AdapterHost.SetEnabled("wuber", true)
          assert(wb.ActiveChannelName() == "WuberTripH")
          local origJoin = JoinTemporaryChannel
          function JoinTemporaryChannel(name) MockState.joinedAttempts[#MockState.joinedAttempts + 1] = name end
          function JoinChannelByName(name) JoinTemporaryChannel(name) end
          MockState.sentAddon = {}
          OS.Driver.Open("Orgrimmar", 25000, 3, "NoGhost")
          local gD = 0
          for i = 1, #MockState.sentAddon do
            local m = MockState.sentAddon[i]
            if m.prefix == "WUBER" and m.target == 12 and m.msg:sub(1, 4) == "D~1~" then gD = gD + 1 end
          end
          assert(gD == 0 and MockState.channels["WuberTripH"] == nil, "Async shift-open must leave old rider slot #4 and emit 0 ghost D on it, got gD=" .. gD)
          OS.Driver.Close()
          JoinTemporaryChannel = origJoin; JoinChannelByName = origJoin

          -- LkLv preserves START_LOOK=3s & LOADING_SCREEN_ENABLED/DISABLED mid-probe does not wedge S.lC/Slot #2
          OS.db.stats.wuberRefusedChannels = { ["EU-PvE|H"] = { wuberrideh = MockState.epoch - 60 } }
          OS.AdapterHost.SetEnabled("wuber", false)
          MockState.time = MockState.time + 5
          OS.AdapterHost.SetEnabled("wuber", true)
          MockState.time = MockState.time + 5
          OS.Driver.Open("Orgrimmar", 25000, 3, "LkPreserve")
          assert(wb.ActiveChannelName() == "WuberLiftH")
          local lid = MockState.channels["WuberLiftH"]
          assert(lid ~= nil, "WuberLiftH must be joined synchronously on shift open")
          -- Peer D triggers LkLv on #2 right after open -> must NOT kill START_LOOK=3s timer
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Kargath", 25000, "open", 2), "CHANNEL", "Peer Two", "", "", lid, lid .. ". WuberLiftH")
          OS.FireWowEvent("CHAT_MSG_ADDON", "WUBER", MkD("Orgrimmar", 25000, "open", ""), "CHANNEL", "Test Warlock", "", "", lid, lid .. ". WuberLiftH")
          assert(wb.ReachFacts().locked == true)
          MockState.time = MockState.time + 3.5; OS.RunTickers()
          MockState.time = MockState.time + 1.0; OS.RunTickers()
          -- Now WuberRideH is being probed (S.lC active); trigger LOADING_SCREEN_ENABLED/DISABLED mid-probe -> must unwedge S.lC & restore Slot #2
          assert(MockState.channels["WuberRideH"] ~= nil, "LkLv must preserve START_LOOK=3s so #1 WuberRideH is probed")
          OS.FireWowEvent("LOADING_SCREEN_ENABLED")
          OS.FireWowEvent("LOADING_SCREEN_DISABLED")
          MockState.time = MockState.time + 5; OS.RunTickers()
          assert(wb.ReachFacts().nextChannel == "WuberRoadH", "Post-loading unwedge must restore NEXT Slot #2 (WuberRoadH), got " .. tostring(wb.ReachFacts().nextChannel))
          OS.Driver.Close()
        `, "17q-5 reviewer regressions: FlSl non-persist, async shift-open 0 ghost D, LkLv preserves START_LOOK & loading unwedge");
      });

      if (subErrs.length > 0) {
        throw new Error(`Suite 17 failed (${subErrs.length} sub-block(s)):\n  - ` + subErrs.join("\n  - "));
      }
    },
  },
];

let passed = 0;
for (const s of suites) {
  activeStates = [];
  s.run();
  checkAndReleaseStates(s.name);
  console.log(`PASS: ${s.name}`);
  passed++;
}
console.log(`\nALL ${passed}/${suites.length} LUA TEST SUITES PASSED (fengari).`);
