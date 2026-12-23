local ADDON, CWC = ...

-- Armory data: what everyone is wearing and their talents in both specs. Each copy of CWC reads its own
-- character and shares it with the guild, so anyone's gear can be looked up even when they're offline.
-- UI\Armory.lua shows it. Players without CWC can be inspected when they're close by.
--
-- Saved in CWC_Account.gear[name] = { at = time, p = payload }, with the payload kept as it was sent:
--   version ~ item level ~ race ID ~ sex ~ hidden (1 helm, 2 cloak) ~ spec in use ~ gear ~ spec 1 ~ spec 2
--   gear is "slot=item,slot=item", where item is the game's own item text without its empty end.
--   a spec is "31.20.0;spell:rank:max,spell:rank;...", with the talents of each tree in turn.
-- Guild mates inspected by this computer are kept in CWC_Account.inspected and never shared.
--
-- Messages (from 0.10.0; older copies ignore them):
--   GER|name|at|part/total|payload part     someone's gear
--   GRQ|name|at                             (whisper) send me this character of yours if it's newer
--   GSY|since                               (whisper) send me everyone's gear newer than this
--   GSD|                                    (whisper) that's everything
--   GRA|                                    (guild, from an officer) everyone send me your gear

local MIN_VERSION = "0.10.0"
local PART = 170                 -- payload characters per message
local MAX_PARTS = 30
local SHARE_DELAY, SHARE_GAP = 20, 120
local SYNC_MARGIN = 86400        -- a day's allowance, so nothing slips between two catch-ups
local INSPECT_KEEP = 45 * 86400

-- Slots in the order they're listed, and what the game calls them.
CWC.GEAR_SLOTS = {
  { id = 1, name = "Head" }, { id = 2, name = "Neck" }, { id = 3, name = "Shoulders" }, { id = 15, name = "Back" },
  { id = 5, name = "Chest" }, { id = 9, name = "Wrists" }, { id = 16, name = "Main hand" }, { id = 17, name = "Off hand" },
  { id = 18, name = "Ranged" }, { id = 10, name = "Hands" }, { id = 6, name = "Waist" }, { id = 7, name = "Legs" },
  { id = 8, name = "Feet" }, { id = 11, name = "Ring 1" }, { id = 12, name = "Ring 2" }, { id = 13, name = "Trinket 1" },
  { id = 14, name = "Trinket 2" }, { id = 19, name = "Tabard" },
}
CWC.GEAR_SLOT_NAME = {}
for _, s in ipairs(CWC.GEAR_SLOTS) do CWC.GEAR_SLOT_NAME[s.id] = s.name end

-- Slots an enchanter can enchant. Head, legs and shoulders only take special quest or reputation
-- enchants, so a missing one there isn't counted against anyone.
local ENCHANTABLE = { [15] = true, [5] = true, [9] = true, [10] = true, [8] = true, [16] = true }

local function hidden(v) return issecretvalue ~= nil and issecretvalue(v) end

---------------------------------------------------------------------------------------------------
-- Storage
---------------------------------------------------------------------------------------------------

local function store(kind)
  CWC_Account[kind] = CWC_Account[kind] or {}
  return CWC_Account[kind]
end
local guests = {} -- people inspected this session who aren't in the guild (raid pick-ups)

local function splitOn(s, sep)
  local out = {}
  for part in string.gmatch(s .. sep, "([^" .. sep .. "]*)" .. sep) do table.insert(out, part) end
  return out
end

local function parseSpec(s)
  if not s or s == "" then return nil end
  local f = splitOn(s, ";")
  local spec = { points = {}, trees = {} }
  for n in string.gmatch(f[1] or "", "%d+") do table.insert(spec.points, tonumber(n)) end
  if #spec.points ~= 3 then return nil end
  for t = 1, 3 do
    spec.trees[t] = {}
    for entry in string.gmatch(f[t + 1] or "", "[^,]+") do
      local spell, rank, max = string.match(entry, "^(%d+):(%d+):?(%d*)$")
      if spell then
        table.insert(spec.trees[t], { spell = tonumber(spell), rank = tonumber(rank), max = tonumber(max) or tonumber(rank) })
      end
    end
  end
  return spec
end

local function validPayload(p)
  return type(p) == "string" and #p <= PART * MAX_PARTS and string.find(p, "^1~[%w:;%.,=~%-]*$") ~= nil
end

local parsed = {}
local function parse(p)
  local g = parsed[p]
  if g then return g end
  if not validPayload(p) then return nil end
  local f = splitOn(p, "~")
  local hide = tonumber(f[5]) or 0
  g = {
    itemLevel = tonumber(f[2]), raceID = tonumber(f[3]), sex = tonumber(f[4]),
    hideHelm = hide % 2 == 1, hideCloak = hide >= 2,
    active = tonumber(f[6]) or 1, items = {}, count = 0,
    specs = { parseSpec(f[8]), nil },
  }
  g.specs[2] = parseSpec(f[9])
  for entry in string.gmatch(f[7] or "", "[^,]+") do
    local slot, item = string.match(entry, "^(%d+)=(%d[%d:%-]*)$")
    slot = tonumber(slot)
    if slot and CWC.GEAR_SLOT_NAME[slot] then
      g.items[slot] = "item:" .. item
      if slot ~= 19 then g.count = g.count + 1 end
    end
  end
  parsed[p] = g
  return g
end

-- Someone's gear as a table, or nil: their own CWC's copy first, otherwise the last time they were
-- inspected. Second result: when it's from. Third: true when it came from inspecting them.
function CWC.GetGear(name)
  if not name or not CWC_Account then return nil end
  local e = CWC_Account.gear and CWC_Account.gear[name]
  if e then
    local g = parse(e.p)
    if g then return g, e.at, false, e.p end
  end
  e = (CWC_Account.inspected and CWC_Account.inspected[name]) or guests[name]
  if e then
    local g = parse(e.p)
    if g then return g, e.at, true, e.p end
  end
  return nil
end

-- Everyone the Armory can list: the roster, plus guild mates without CWC who've been inspected. With
-- withGuests, also anyone from outside the guild inspected this session.
function CWC.ArmoryRecords(withGuests)
  local out, seen = {}, {}
  for _, rec in ipairs(CWC.AllRecords()) do
    table.insert(out, rec)
    seen[rec.name or ""] = true
  end
  local function add(list, guest)
    for name, e in pairs(list or {}) do
      if not seen[name] then
        seen[name] = true
        table.insert(out, { name = name, classFile = e.classFile, className = e.className, race = e.race,
          level = e.level, inspectedOnly = true, guest = guest })
      end
    end
  end
  add(CWC_Account.inspected, false)
  if withGuests then add(guests, true) end
  return out
end

function CWC.ForgetGear(name)
  if CWC_Account.gear then CWC_Account.gear[name] = nil end
  if CWC_Account.inspected then CWC_Account.inspected[name] = nil end
end

-- Clearing received records (Settings) clears received gear too, keeping this computer's own characters.
function CWC.ClearRemoteGear()
  for name in pairs(store("gear")) do
    if not (CWC_Characters and CWC_Characters[name]) then CWC_Account.gear[name] = nil end
  end
  CWC_Account.inspected = {}
  CWC_Account.gearSync = nil
end

local function refresh()
  if CWC.RefreshArmory then pcall(CWC.RefreshArmory) end
end

---------------------------------------------------------------------------------------------------
-- Checking gear
---------------------------------------------------------------------------------------------------

-- Details of an item, or nil while the game is still loading it (GET_ITEM_INFO_RECEIVED follows).
function CWC.GearItem(link)
  local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not fn then return nil end
  local ok, name, full, quality, level, _, _, _, _, equipLoc, icon = pcall(fn, link)
  if not ok or not name then return nil end
  local detail = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
  if detail then
    local okD, d = pcall(detail, link)
    if okD and tonumber(d) and tonumber(d) > 0 then level = d end
  end
  return { name = name, link = full, quality = quality or 1, level = level or 0, equipLoc = equipLoc, icon = icon }
end

local function equipLoc(link)
  local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not fn then return nil end
  local ok, _, _, _, loc = pcall(fn, link)
  return ok and loc or nil
end

function CWC.GearEnchant(link)
  local id = tonumber(string.match(link or "", "^item:%d+:(%d+)"))
  return id and id > 0 and id or nil
end

-- True when this item could have an enchanter's enchant on it.
function CWC.GearCanEnchant(slot, link)
  if ENCHANTABLE[slot] then return true end
  if slot ~= 17 then return false end
  local loc = equipLoc(link)
  return loc == "INVTYPE_SHIELD" or loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND"
end

-- What a raid leader wants to know: average item level, items that are green or worse, enchantable items
-- without an enchant, and empty slots. loading is true while the game is still fetching some items.
function CWC.AuditGear(g)
  if g.audit then return g.audit end
  local a = { low = {}, plain = {}, empty = {}, loading = false }
  local total, slots = 0, 0
  local twoHand = g.items[16] and equipLoc(g.items[16]) == "INVTYPE_2HWEAPON"
  for _, s in ipairs(CWC.GEAR_SLOTS) do
    local link = g.items[s.id]
    if s.id ~= 19 then
      if link then
        local info = CWC.GearItem(link)
        slots = slots + 1
        if info then
          total = total + info.level
          if info.quality <= 2 then table.insert(a.low, { slot = s.name, name = info.name, quality = info.quality }) end
        else
          a.loading = true
        end
        if CWC.GearCanEnchant(s.id, link) and not CWC.GearEnchant(link) then table.insert(a.plain, s.name) end
      elseif not (s.id == 17 and twoHand) then
        slots = slots + 1
        table.insert(a.empty, s.name)
      end
    end
  end
  a.itemLevel = g.itemLevel or (not a.loading and slots > 0 and math.floor(total / slots)) or nil
  if not a.loading then g.audit = a end
  return a
end

---------------------------------------------------------------------------------------------------
-- Reading a character (yours, or someone close by)
---------------------------------------------------------------------------------------------------

-- The part of an item link that says exactly which item it is: its enchant, suffix and bonuses. The
-- wearer's level and spec are left out, and so is the item's own serial number unless its suffix needs it.
local function packItem(link)
  local s = string.match(link, "item:([%d:%-]+)")
  if not s then return nil end
  local f = splitOn(s, ":")
  if not f[7] or f[7] == "" or f[7] == "0" then f[8] = "" end
  f[9], f[10] = "", ""
  for i = 1, #f do if f[i] == "0" and i > 1 and i < 12 then f[i] = "" end end
  return (table.concat(f, ":"):gsub(":+$", ""))
end

local function packGear(unit)
  local parts = {}
  for _, s in ipairs(CWC.GEAR_SLOTS) do
    local ok, link = pcall(GetInventoryItemLink, unit, s.id)
    if ok and not hidden(link) and type(link) == "string" then
      local item = packItem(link)
      if item then table.insert(parts, s.id .. "=" .. item) end
    end
  end
  return table.concat(parts, ","), #parts
end

local function packSpec(configID)
  local ok, points, _, trees = pcall(CWC.ReadTraitPoints, configID)
  if not ok or not points then return "" end
  local out = { table.concat(points, ".") }
  for t = 1, 3 do
    local list = {}
    for _, n in ipairs(trees and trees[t] or {}) do
      if n.rank > 0 and n.spell then
        table.insert(list, n.spell .. ":" .. n.rank .. (n.max ~= n.rank and (":" .. n.max) or ""))
      end
    end
    table.insert(out, table.concat(list, ","))
  end
  return table.concat(out, ";")
end

local function numberOr(v, default)
  if hidden(v) then return default end
  return tonumber(v) or default
end

local function ownPayload()
  local gear, count = packGear("player")
  if count == 0 then return nil end
  local _, _, raceID = UnitRace("player")
  local ilvl
  if GetAverageItemLevel then
    local overall, worn = GetAverageItemLevel()
    ilvl = worn or overall
  end
  local hide = 0
  if ShowingHelm and ShowingHelm() == false then hide = hide + 1 end
  if ShowingCloak and ShowingCloak() == false then hide = hide + 2 end

  local S = C_SpecializationInfo or {}
  local okA, active = pcall(S.GetActiveSpecGroup or GetActiveSpecGroup or function() return 1 end)
  active = okA and tonumber(active) or 1
  local specs = { "", "" }
  if S.GetCombatConfigIDForSpecGroup then
    for i = 1, 2 do
      local ok, id = pcall(S.GetCombatConfigIDForSpecGroup, i)
      if ok and tonumber(id) and tonumber(id) > 0 then specs[i] = packSpec(id) end
    end
  end
  if specs[active] == "" then specs[active] = packSpec() end
  return table.concat({ "1", ilvl and math.floor(ilvl) or "", numberOr(raceID, ""), numberOr(UnitSex("player"), ""),
    hide, active, gear, specs[1], specs[2] }, "~")
end

-- Whether a character of yours may be shared: only ones in Coping with Caffeine.
local function sharable(name)
  local rec = CWC_Characters and CWC_Characters[name]
  return rec ~= nil and CWC.InOurGuild(rec)
end

---------------------------------------------------------------------------------------------------
-- Sharing
---------------------------------------------------------------------------------------------------

local function sendGear(name, target)
  local e = CWC_Account.gear and CWC_Account.gear[name]
  if not e or not validPayload(e.p) then return end
  local total = math.ceil(#e.p / PART)
  for i = 1, total do
    CWC.SyncSend("GER|" .. CWC.SyncClean(name) .. "|" .. e.at .. "|" .. i .. "/" .. total .. "|"
      .. string.sub(e.p, (i - 1) * PART + 1, i * PART), target)
  end
end

local lastShared, lastSharedAt
local shareQueued = false

-- Sends the current character's gear to the guild. Also called by Core\Sync.lua once an instance stops
-- blocking addon messages.
function CWC.ShareGear()
  local me = CWC.PlayerName()
  local e = me and CWC_Account.gear and CWC_Account.gear[me]
  if not e or not sharable(me) then return end
  lastShared, lastSharedAt = e.p, GetTime()
  sendGear(me)
end

-- Shares a change after a short wait, and not more than every couple of minutes, so swapping a weapon
-- back and forth doesn't fill the guild channel.
local function queueShare()
  if shareQueued then return end
  shareQueued = true
  local wait = SHARE_DELAY
  if lastSharedAt then wait = math.max(wait, SHARE_GAP - (GetTime() - lastSharedAt)) end
  C_Timer.After(wait, function()
    shareQueued = false
    local e = CWC_Account.gear and CWC_Account.gear[CWC.PlayerName() or ""]
    if e and e.p ~= lastShared then CWC.ShareGear() end
  end)
end

-- Reads your gear and talents. Returns true when they were read, changed or not.
function CWC.CaptureGear()
  if CWC.GuildState and CWC.GuildState() ~= "member" then return false end
  local me = CWC.PlayerName()
  if not me then return false end
  local p = ownPayload()
  if not p or not validPayload(p) then return false end
  local old = store("gear")[me]
  if not old or old.p ~= p then
    CWC_Account.gear[me] = { at = math.max(time(), old and old.at + 1 or 0), p = p }
    refresh()
  end
  return true
end

local captureQueued = false
local function queueCapture()
  if captureQueued then return end
  captureQueued = true
  C_Timer.After(2, function()
    captureQueued = false
    if CWC.CaptureGear() then queueShare() end
  end)
end
for _, ev in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE" }) do
  CWC.On(ev, queueCapture)
end

-- At login your gear is always shared, in case nobody was online the last time it changed. Characters
-- are sent first (Core\Sync.lua, after 8 seconds), because gear is only accepted for a known one.
local function firstShare(tries)
  if CWC.CaptureGear() then
    CWC.ShareGear()
  elseif tries > 0 then
    C_Timer.After(10, function() firstShare(tries - 1) end)
  end
end

---------------------------------------------------------------------------------------------------
-- Catching up
---------------------------------------------------------------------------------------------------

local askedPeer, askedAt
local caughtUp = false

-- Asks one online guild mate on a new enough CWC for everything we've missed. If they log off or can't
-- answer, someone else is asked a few minutes later.
local function catchUp()
  if caughtUp or not IsInGuild() or (CWC.GuildState and CWC.GuildState() ~= "member") then return end
  local peers = {}
  for name, v in pairs(CWC_Account.peerVersions or {}) do
    if v.version ~= "older" and CWC.CompareVersions(v.version, MIN_VERSION) >= 0 and CWC.IsGuildMateOnline(name) == true
      and name ~= CWC.PlayerName() then
      table.insert(peers, name)
    end
  end
  if #peers == 0 then return end
  askedPeer, askedAt = peers[math.random(#peers)], time()
  local since = CWC_Account.gearSync and math.max(0, CWC_Account.gearSync - SYNC_MARGIN) or 0
  CWC.SyncSend("GSY|" .. since, askedPeer)
end

CWC.On("PLAYER_LOGIN", function()
  C_Timer.After(12, function() firstShare(5) end)
  C_Timer.After(25, catchUp)
  C_Timer.NewTicker(300, catchUp)
  -- Inspections of guild mates are dropped after a while, or once they share their own gear.
  for name, e in pairs(CWC_Account.inspected or {}) do
    if time() - (e.at or 0) > INSPECT_KEEP or (CWC_Account.gear and CWC_Account.gear[name]) then
      CWC_Account.inspected[name] = nil
    end
  end
end)

local requested = {}
-- Asks the owner for one character's latest gear, when that character is online.
function CWC.RequestGear(name)
  if not name or (CWC_Characters and CWC_Characters[name]) then return end
  if CWC.IsGuildMateOnline(name) ~= true then return end
  local peer = CWC_Account.peerVersions and CWC_Account.peerVersions[name]
  if not peer or peer.version == "older" or CWC.CompareVersions(peer.version, MIN_VERSION) < 0 then return end
  if requested[name] and GetTime() - requested[name] < 60 then return end
  requested[name] = GetTime()
  local e = CWC_Account.gear and CWC_Account.gear[name]
  CWC.SyncSend("GRQ|" .. CWC.SyncClean(name) .. "|" .. (e and e.at or 0), name)
end

-- Officers: asks everyone online for their latest gear.
function CWC.RequestAllGear()
  CWC.SyncSend("GRA|")
end

local partial = {}
local answered = {}
local function tooSoon(key, seconds)
  if answered[key] and GetTime() - answered[key] < seconds then return true end
  answered[key] = GetTime()
  return false
end

local function receiveGear(p, from)
  local name, at = p[2], tonumber(p[3])
  local part, total = string.match(p[4] or "", "^(%d+)/(%d+)$")
  part, total = tonumber(part), tonumber(total)
  if not name or name == "" or not at or not part or total < 1 or total > MAX_PARTS or part < 1 or part > total then return end
  if CWC_Characters and CWC_Characters[name] then return end -- our own characters are only read here
  local known = CWC_Account.remote and CWC_Account.remote[name]
  if not (known and CWC.InOurGuild(known)) then return end
  if at > time() + 3600 then return end
  local old = store("gear")[name]
  if old and (old.at or 0) >= at then return end

  local key = from .. "|" .. name .. "|" .. at
  local buf = partial[key]
  if not buf or buf.total ~= total then
    buf = { total = total, parts = {}, got = 0 }
    partial[key] = buf
  end
  buf.last = GetTime()
  if not buf.parts[part] then
    buf.parts[part] = p[5] or ""
    buf.got = buf.got + 1
  end
  if buf.got < total then return end
  partial[key] = nil
  local payload = table.concat(buf.parts)
  if not parse(payload) then return end
  CWC_Account.gear[name] = { at = at, p = payload }
  if CWC_Account.inspected then CWC_Account.inspected[name] = nil end
  refresh()
end

C_Timer.NewTicker(60, function()
  for key, buf in pairs(partial) do
    if GetTime() - buf.last > 60 then partial[key] = nil end
  end
end)

function CWC.OnGearMessage(msg, from, channel)
  local p = splitOn(msg, "|")
  local kind = p[1]
  if kind == "GER" then
    receiveGear(p, from)
  elseif kind == "GRQ" and channel == "WHISPER" then
    local name, at = p[2], tonumber(p[3]) or 0
    if not name or not sharable(name) then return end
    local e = CWC_Account.gear and CWC_Account.gear[name]
    if e and e.at > at and not tooSoon("GRQ|" .. from .. "|" .. name, 10) then sendGear(name, from) end
  elseif kind == "GSY" and channel == "WHISPER" then
    if tooSoon("GSY|" .. from, 120) then return end
    local since = tonumber(p[2]) or 0
    for name, e in pairs(store("gear")) do
      local remote = CWC_Account.remote and CWC_Account.remote[name]
      if name ~= from and (e.at or 0) >= since and (sharable(name) or (remote and CWC.InOurGuild(remote))) then
        sendGear(name, from)
      end
    end
    CWC.SyncSend("GSD|", from)
  elseif kind == "GSD" and channel == "WHISPER" then
    if askedPeer and from == askedPeer then
      CWC_Account.gearSync = askedAt
      caughtUp = true
    end
  elseif kind == "GRA" and channel == "GUILD" then
    CWC.WhenRankKnown(from, 3, function(rank)
      if rank > 1 or tooSoon("GRA|" .. from, 60) then return end
      C_Timer.After(1 + math.random() * 9, function()
        CWC.CaptureGear()
        local me = CWC.PlayerName()
        if me and sharable(me) then sendGear(me, from) end
      end)
    end)
  end
end

---------------------------------------------------------------------------------------------------
-- Inspecting people close by
---------------------------------------------------------------------------------------------------

local queue, current = {}, nil
local progress = { done = 0, total = 0, read = 0 }

local function same(a, b)
  local ok, r = pcall(function() return a == b end)
  return ok and r
end

local function readUnit(unit)
  local name = CWC.NormalizeName(GetUnitName(unit, true))
  local gear, count = packGear(unit)
  if not name or count == 0 then return nil end
  local race, _, raceID = UnitRace(unit)
  local className, classFile = UnitClass(unit)
  local id = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1
  local p = table.concat({ "1", "", numberOr(raceID, ""), numberOr(UnitSex(unit), ""), 0, 1, gear, packSpec(id), "" }, "~")
  if not validPayload(p) then return nil end
  local entry = { at = time(), p = p, race = race, className = className, classFile = classFile, level = UnitLevel(unit) }
  local guild = GetGuildInfo(unit)
  local ours = type(guild) == "string" and not hidden(guild) and string.lower(guild) == string.lower(CWC.GUILD_NAME)
  if CWC_Characters and CWC_Characters[name] then return name end
  if ours then
    store("inspected")[name] = entry
  else
    guests[name] = entry
  end
  return name
end

local nextInspect
local function finish(name)
  local job = current
  current = nil
  progress.done = progress.done + 1
  if name then progress.read = progress.read + 1 end
  if job and job.callback then pcall(job.callback, name) end
  refresh()
  C_Timer.After(0.6, nextInspect)
end

nextInspect = function()
  if current then return end
  local job = table.remove(queue, 1)
  if not job then
    refresh()
    return
  end
  current = job
  local ok, can = pcall(function()
    return UnitExists(job.unit) and same(UnitGUID(job.unit), job.guid) and CanInspect(job.unit)
  end)
  if not ok or not can or (InCombatLockdown and InCombatLockdown()) then return finish(nil) end
  pcall(NotifyInspect, job.unit)
  C_Timer.After(3, function() if current == job then finish(nil) end end)
end

CWC.On("INSPECT_READY", function(guid)
  local job = current
  if not job or not same(guid, job.guid) then return end
  C_Timer.After(0.4, function()
    if current ~= job then return end
    local ok, name = pcall(function()
      return same(UnitGUID(job.unit), job.guid) and readUnit(job.unit) or nil
    end)
    finish(ok and name or nil)
  end)
end)

function CWC.InspectProgress()
  if current or #queue > 0 then return progress.done, progress.total end
  return nil
end

local function enqueue(unit, callback)
  if #queue == 0 and not current then progress.done, progress.total, progress.read = 0, 0, 0 end
  table.insert(queue, { unit = unit, guid = UnitGUID(unit), callback = callback })
  progress.total = progress.total + 1
  nextInspect()
end

-- Inspects your target. callback(name) gets nil if it didn't work.
function CWC.InspectTarget(callback)
  local ok, player = pcall(function() return UnitExists("target") and UnitIsPlayer("target") end)
  if not ok or not player then return false, "Target a player first." end
  if UnitIsUnit("target", "player") then return false, "That's you. Pick yourself from the list instead." end
  local okC, can = pcall(CanInspect, "target")
  if not okC or not can then return false, "You can't inspect them from here. Move closer and try again." end
  enqueue("target", callback)
  return true
end

-- Names and units of everyone in your party or raid, you included.
function CWC.GroupUnits()
  local out = {}
  local raid = IsInRaid and IsInRaid()
  local n = GetNumGroupMembers and GetNumGroupMembers() or 0
  if n > 0 then
    for i = 1, raid and n or n - 1 do
      local unit = (raid and "raid" or "party") .. i
      local name = CWC.NormalizeName(GetUnitName(unit, true))
      if name then out[name] = unit end
    end
  end
  local me = CWC.PlayerName()
  if me then out[me] = "player" end
  return out
end

-- Inspects everyone in your group whose own CWC hasn't shared their gear. Returns how many were queued,
-- and how many are too far away.
function CWC.InspectGroup()
  local queued, far = 0, 0
  for name, unit in pairs(CWC.GroupUnits()) do
    if unit ~= "player" and not (CWC_Account.gear and CWC_Account.gear[name]) then
      local ok, can = pcall(CanInspect, unit)
      if ok and can then
        enqueue(unit)
        queued = queued + 1
      else
        far = far + 1
      end
    end
  end
  return queued, far
end
