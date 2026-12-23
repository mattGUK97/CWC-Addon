local ADDON, CWC = ...

-- Recipe sharing. When you open your own profession window, CWC records which recipes you know and
-- shares the list with guild mates, so they can see what you can craft (UI\Recipes.lua shows it).
--
-- Saved in CWC_Account.recipes[characterName][professionName] = { at = time, list = { { id, item }, ... } }
-- where id is the recipe (a spell) and item is the item it makes, when there is one.
--
-- Messages (from 0.9.9; older copies ignore them):
--   RCP|name|profession|at|part/total|id:item,id,id:item,...   one recipe list, split into parts
--   RQR|name|profession                                           asks the owner to send a list

local GATHERING = { Skinning = true, Herbalism = true, Fishing = true }
local RESPOND_EVERY = 60 -- seconds between answering requests for the same list

local function store()
  CWC_Account.recipes = CWC_Account.recipes or {}
  return CWC_Account.recipes
end

-- The recipe list for a character's profession, or nil.
function CWC.GetRecipes(name, prof)
  local byChar = CWC_Account and CWC_Account.recipes and CWC_Account.recipes[name]
  return byChar and byChar[prof] or nil
end

-- True for professions that have nothing to craft.
function CWC.IsGatheringProfession(prof)
  return GATHERING[prof] == true
end

local function sharing()
  return not (CWC_Account and CWC_Account.settings and CWC_Account.settings.shareProfessions == false)
end

---------------------------------------------------------------------------------------------------
-- Reading the open profession window
---------------------------------------------------------------------------------------------------

local function call(fn, ...)
  if not fn then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  return unpack(r, 2)
end

-- True when the open window shows someone else's profession (a chat link, a guild list or an NPC).
local function viewingSomeoneElse()
  local t = C_TradeSkillUI
  if not t then return false end
  return call(t.IsTradeSkillLinked) == true or call(t.IsTradeSkillGuild) == true or call(t.IsNPCCrafting) == true
end

local function openProfessionName()
  local t = C_TradeSkillUI
  if t then
    local info = call(t.GetBaseProfessionInfo)
    if type(info) == "table" and type(info.professionName) == "string" and info.professionName ~= "" then
      return info.professionName
    end
    info = call(t.GetChildProfessionInfo)
    if type(info) == "table" and type(info.parentProfessionName) == "string" and info.parentProfessionName ~= "" then
      return info.parentProfessionName
    end
  end
  local name = call(GetTradeSkillLine)
  if type(name) == "string" and name ~= "" and name ~= "UNKNOWN" then return name end
  return nil
end

local function outputItem(recipeID)
  local t = C_TradeSkillUI
  local data = call(t.GetRecipeOutputItemData, recipeID)
  if type(data) == "table" and tonumber(data.itemID) then return tonumber(data.itemID) end
  local schematic = call(t.GetRecipeSchematic, recipeID, false)
  if type(schematic) == "table" and tonumber(schematic.outputItemID) then return tonumber(schematic.outputItemID) end
  return nil
end

-- The learned recipes in the open window, as a sorted list of { id, item }.
local function readOpenRecipes()
  local list = {}
  local t = C_TradeSkillUI
  if t and t.GetAllRecipeIDs then
    local ids = call(t.GetAllRecipeIDs)
    if type(ids) ~= "table" then return nil end
    for _, id in ipairs(ids) do
      local info = call(t.GetRecipeInfo, id)
      if type(info) == "table" and info.learned then
        table.insert(list, { id = id, item = outputItem(id) })
      end
    end
  elseif GetNumTradeSkills and GetTradeSkillInfo then
    -- Older trade skill window.
    local n = call(GetNumTradeSkills) or 0
    for i = 1, n do
      local _, kind = call(GetTradeSkillInfo, i)
      if kind and kind ~= "header" and kind ~= "subheader" then
        local link = call(GetTradeSkillRecipeLink, i)
        local id = link and tonumber(string.match(link, "enchant:(%d+)"))
        local itemLink = call(GetTradeSkillItemLink, i)
        local item = itemLink and tonumber(string.match(itemLink, "item:(%d+)"))
        if id then table.insert(list, { id = id, item = item }) end
      end
    end
  else
    return nil
  end
  table.sort(list, function(a, b) return a.id < b.id end)
  return list
end

local function sameList(a, b)
  if not a or not b or #a ~= #b then return false end
  for i = 1, #a do
    if a[i].id ~= b[i].id or a[i].item ~= b[i].item then return false end
  end
  return true
end

---------------------------------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------------------------------

-- Splits one list into messages that each fit the addon message limit.
local function encode(name, prof, entry)
  local clean = CWC.SyncClean
  local items = {}
  for _, r in ipairs(entry.list) do
    table.insert(items, r.item and (r.id .. ":" .. r.item) or tostring(r.id))
  end
  local headLen = #("RCP|" .. clean(name) .. "|" .. clean(prof) .. "|" .. entry.at .. "|99/99|")
  local room = CWC.SYNC_MAX_LEN - headLen
  local chunks, cur = {}, ""
  for _, it in ipairs(items) do
    if cur == "" then
      cur = it
    elseif #cur + 1 + #it <= room then
      cur = cur .. "," .. it
    else
      table.insert(chunks, cur)
      cur = it
    end
  end
  table.insert(chunks, cur) -- an empty list is still sent, as one empty part
  local out = {}
  for i, c in ipairs(chunks) do
    table.insert(out, "RCP|" .. clean(name) .. "|" .. clean(prof) .. "|" .. entry.at .. "|" .. i .. "/" .. #chunks .. "|" .. c)
  end
  return out
end

local function sendList(name, prof, target)
  local entry = CWC.GetRecipes(name, prof)
  if not entry or not CWC.SyncSend then return end
  for _, m in ipairs(encode(name, prof, entry)) do CWC.SyncSend(m, target) end
end

-- After a catch-up request: every list (ours and cached) that changed since `since`.
function CWC.RelayRecipesTo(target, since)
  -- Our own lists are only passed on when sharing is on; cached guild lists always are.
  for name, profs in pairs(store()) do
    local own = CWC_Characters and CWC_Characters[name] ~= nil
    local rec = own and CWC_Characters[name] or (CWC_Account.remote and CWC_Account.remote[name])
    -- Only guild characters' lists are passed on.
    if name ~= target and (not own or sharing()) and CWC.InOurGuild and CWC.InOurGuild(rec) then
      for prof, entry in pairs(profs) do
        if since <= 0 or (entry.at or 0) >= since then sendList(name, prof, target) end
      end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Capturing your own recipes
---------------------------------------------------------------------------------------------------

local pendingSend = {}

function CWC.CaptureRecipes()
  if CWC.GuildState and CWC.GuildState() ~= "member" then return end
  if viewingSomeoneElse() then return end
  local prof = openProfessionName()
  local me = CWC.PlayerName and CWC.PlayerName()
  if not prof or not me or not (CWC_Characters and CWC_Characters[me]) then return end
  local list = readOpenRecipes()
  if not list or #list == 0 then return end -- the window can be empty for a moment while it loads
  local mine = store()
  mine[me] = mine[me] or {}
  local old = mine[me][prof]
  if old and sameList(old.list, list) then return end
  mine[me][prof] = { at = time(), list = list }
  if CWC.RefreshRecipes then pcall(CWC.RefreshRecipes) end
  if CWC.RefreshRoster then pcall(CWC.RefreshRoster) end
  -- Shared a few seconds later, so learning several recipes in a row sends one update.
  if sharing() and not pendingSend[prof] then
    pendingSend[prof] = true
    C_Timer.After(8, function()
      pendingSend[prof] = nil
      sendList(me, prof)
    end)
  end
end

local captureQueued = false
local function queueCapture()
  if captureQueued then return end
  captureQueued = true
  C_Timer.After(1.5, function()
    captureQueued = false
    pcall(CWC.CaptureRecipes)
  end)
end
for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED" }) do
  CWC.On(ev, queueCapture)
end

---------------------------------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------------------------------

local partial = {}    -- lists arriving in parts, by sender and list
local answered = {}   -- when each list was last sent in answer to a request
local asked = {}      -- when we last asked for each list

local function parseList(payload)
  local list = {}
  for it in string.gmatch(payload or "", "[^,]+") do
    local id, item = string.match(it, "^(%d+):(%d+)$")
    if not id then id = string.match(it, "^(%d+)$") end
    id = tonumber(id)
    if id then table.insert(list, { id = id, item = tonumber(item) }) end
  end
  return list
end

local function split(msg)
  local out = {}
  for field in string.gmatch(msg .. "|", "([^|]*)|") do table.insert(out, field) end
  return out
end

function CWC.OnRecipeMessage(msg, from, channel)
  local p = split(msg)
  if p[1] == "RQR" then
    -- Someone wants one of our lists.
    local name, prof = p[2], p[3]
    if not name or not prof or not (CWC_Characters and CWC_Characters[name]) or not sharing() then return end
    if not (CWC.InOurGuild and CWC.InOurGuild(CWC_Characters[name])) then return end
    local key = name .. "|" .. prof
    if answered[key] and GetTime() - answered[key] < RESPOND_EVERY then return end
    if not CWC.GetRecipes(name, prof) then return end
    answered[key] = GetTime()
    sendList(name, prof)
    return
  end

  -- RCP|name|prof|at|part/total|payload
  local name, prof, at = p[2], p[3], tonumber(p[4])
  local part, total = string.match(p[5] or "", "^(%d+)/(%d+)$")
  part, total = tonumber(part), tonumber(total)
  if not name or name == "" or not prof or prof == "" or not at or not part or not total then return end
  if total < 1 or total > 60 or part < 1 or part > total then return end
  if CWC_Characters and CWC_Characters[name] then return end -- our own lists only change here
  -- Only for characters already known to be in the guild.
  local known = CWC_Account.remote and CWC_Account.remote[name]
  if not (known and CWC.InOurGuild and CWC.InOurGuild(known)) then return end
  if at > time() + 3600 then return end
  local existing = CWC.GetRecipes(name, prof)
  if existing and (existing.at or 0) >= at then return end

  local key = from .. "|" .. name .. "|" .. prof .. "|" .. at
  local buf = partial[key]
  if not buf then
    buf = { total = total, parts = {}, got = 0, started = GetTime() }
    partial[key] = buf
  end
  if not buf.parts[part] then
    buf.parts[part] = p[6] or ""
    buf.got = buf.got + 1
    buf.started = GetTime() -- long lists are paced, so the wait is counted from the latest part
  end
  if buf.got < buf.total then return end
  partial[key] = nil

  local list = {}
  for i = 1, buf.total do
    for _, r in ipairs(parseList(buf.parts[i])) do table.insert(list, r) end
  end
  local all = store()
  all[name] = all[name] or {}
  all[name][prof] = { at = at, list = list }
  if CWC.RefreshRecipes then pcall(CWC.RefreshRecipes) end
  if CWC.RefreshRoster then pcall(CWC.RefreshRoster) end
end

-- Asks the owner for a list we don't have yet (they answer if they're online).
function CWC.RequestRecipes(name, prof)
  if not CWC.SyncSend or not name or not prof then return end
  local key = name .. "|" .. prof
  if asked[key] and GetTime() - asked[key] < 30 then return end
  asked[key] = GetTime()
  CWC.SyncSend("RQR|" .. CWC.SyncClean(name) .. "|" .. CWC.SyncClean(prof))
end

-- Lists that stop arriving are dropped a minute after their last part.
C_Timer.NewTicker(60, function()
  for key, buf in pairs(partial) do
    if GetTime() - buf.started > 60 then partial[key] = nil end
  end
end)

-- Clearing received records (Settings) clears received recipe lists too, keeping this computer's own.
function CWC.ClearRemoteRecipes()
  for name in pairs(store()) do
    if not (CWC_Characters and CWC_Characters[name]) then CWC_Account.recipes[name] = nil end
  end
end
