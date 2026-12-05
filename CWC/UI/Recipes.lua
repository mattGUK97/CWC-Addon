local ADDON, CWC = ...
local T = CWC.Theme

-- The recipe window: everything a guild mate can craft in one profession, grouped by the kind of item
-- it makes. Hover a recipe for its tooltip; shift-click to link the item in chat.

local W, H = 540, 620
local ROW_H = 28
local win
local current = { name = nil, prof = nil }
local rows = {}

local function call(fn, ...)
  if not fn then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  return unpack(r, 2)
end

local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then
    local n = call(C_Spell.GetSpellName, id)
    if n then return n end
  end
  if C_Spell and C_Spell.GetSpellInfo then
    local info = call(C_Spell.GetSpellInfo, id)
    if type(info) == "table" and info.name then return info.name end
  end
  if GetSpellInfo then return (call(GetSpellInfo, id)) end
  return nil
end

local function spellIcon(id)
  if C_Spell and C_Spell.GetSpellTexture then
    local t = call(C_Spell.GetSpellTexture, id)
    if t then return t end
  end
  if GetSpellTexture then return (call(GetSpellTexture, id)) end
  return nil
end

-- Name, icon, group and quality for one recipe.
local function describe(r)
  local name, icon, group, quality
  if r.item then
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _, itemType, itemSubType, _, itemIcon, classID = call(getInstant, r.item)
    icon = itemIcon
    if classID == 2 or classID == 4 then -- weapons and armour: grouped by their kind
      group = itemType and itemSubType and itemSubType ~= itemType and (itemType .. ": " .. itemSubType) or itemType
    else
      group = itemType
    end
    local getName = (C_Item and C_Item.GetItemNameByID) or nil
    name = call(getName, r.item)
    quality = call(C_Item and C_Item.GetItemQualityByID, r.item)
  end
  name = name or spellName(r.id) or ("Recipe " .. r.id)
  icon = icon or spellIcon(r.id) or T.fallbackIcon
  group = group or (r.item and "Other" or "Enchantments and other")
  return name, icon, group, quality
end

local function qualityColour(q)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  if c and q ~= 1 then return c.r, c.g, c.b end -- common items stay in the normal text colour
  return T.c.cream[1], T.c.cream[2], T.c.cream[3]
end

local function timeAgo(t)
  local d = time() - (t or 0)
  if d < 120 then return "just now" end
  local function plural(n, unit) return n .. " " .. unit .. (n == 1 and "" or "s") .. " ago" end
  if d < 3600 then return plural(math.floor(d / 60), "minute") end
  if d < 86400 then return plural(math.floor(d / 3600), "hour") end
  return plural(math.floor(d / 86400), "day")
end

local function getRow(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, win.area.child)
  r:SetHeight(ROW_H)
  r.hl = r:CreateTexture(nil, "BACKGROUND")
  r.hl:SetAllPoints()
  r.hl:SetColorTexture(T.c.gold[1], T.c.gold[2], T.c.gold[3], 0.08)
  r.hl:Hide()
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(22, 22)
  r.icon:SetPoint("LEFT", 6, 0)
  r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.name = T.Text(r, "bold", 13)
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
  r.name:SetPoint("RIGHT", r, "RIGHT", -8, 0)
  r.name:SetWordWrap(false)
  r.head = T.Text(r, "bold", 11, T.c.gold)
  r.head:SetPoint("BOTTOMLEFT", 6, 5)
  r.rule = r:CreateTexture(nil, "ARTWORK")
  r.rule:SetColorTexture(T.c.line[1], T.c.line[2], T.c.line[3], 0.8)
  r.rule:SetHeight(T.PixelSize(1)); T.NoSnap(r.rule)
  r.rule:SetPoint("BOTTOMLEFT", 6, 2)
  r.rule:SetPoint("BOTTOMRIGHT", -6, 2)
  r:SetScript("OnEnter", function(self)
    if not self.recipe then return end
    self.hl:Show()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.recipe.item then
      GameTooltip:SetItemByID(self.recipe.item)
    else
      GameTooltip:SetSpellByID(self.recipe.id)
    end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function(self)
    self.hl:Hide()
    GameTooltip:Hide()
  end)
  r:SetScript("OnClick", function(self)
    if not self.recipe or not IsModifiedClick or not IsModifiedClick("CHATLINK") then return end
    local link
    if self.recipe.item then
      local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
      link = select(2, call(getInfo, self.recipe.item))
    end
    if not link and C_Spell and C_Spell.GetSpellLink then link = call(C_Spell.GetSpellLink, self.recipe.id) end
    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
  end)
  rows[i] = r
  return r
end

local function setRow(r, y, recipe, name, icon, quality)
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", win.area.child, "TOPLEFT", 0, -y)
  r:SetPoint("TOPRIGHT", win.area.child, "TOPRIGHT", 0, -y)
  r.recipe = recipe
  if recipe then
    r.head:Hide()
    r.rule:Hide()
    r.icon:Show()
    r.name:Show()
    r.icon:SetTexture(icon)
    r.name:SetText(name)
    r.name:SetTextColor(qualityColour(quality))
    r:EnableMouse(true)
  else
    r.icon:Hide()
    r.name:Hide()
    r.head:Show()
    r.rule:Show()
    r.head:SetText(string.upper(name))
    r:EnableMouse(false)
  end
  r:Show()
end

function CWC.RefreshRecipes()
  if not win or not win:IsShown() then return end
  local name, prof = current.name, current.prof
  win.icon:SetTexture(T.ProfIcon(prof))
  win.title:SetText(prof)

  -- Whose recipes, with their skill in this profession.
  local rec
  for _, r in ipairs(CWC.AllRecords and CWC.AllRecords() or {}) do
    if r.name == name then rec = r break end
  end
  local skill = ""
  for _, p in ipairs(rec and rec.professions or {}) do
    if p.name == prof then skill = "  ·  " .. p.skill .. " / " .. p.max end
  end
  win.who:SetText(name .. skill)
  if rec and rec.classFile then win.who:SetTextColor(T.ClassColour(rec.classFile)) end

  local entry = CWC.GetRecipes(name, prof)
  local own = CWC_Characters and CWC_Characters[name] ~= nil
  for _, r in ipairs(rows) do r:Hide() end
  if not entry then
    win.meta:SetText("")
    win.search:Hide()
    win.empty:Show()
    if own then
      win.empty:SetText("Open your " .. prof .. " window once and CWC will save your recipes and share them with the guild.")
    else
      win.empty:SetText(name .. " hasn't shared their " .. prof .. " recipes yet.\n\n"
        .. "CWC has asked for them: if " .. name .. " is online with CWC 0.9.9 or newer, they'll appear here in a few seconds. "
        .. "Otherwise they'll appear once " .. name .. " opens their " .. prof .. " window with the latest CWC.")
      CWC.RequestRecipes(name, prof)
    end
    win.area.child:SetHeight(1)
    win.area.bar.Update()
    return
  end

  win.empty:Hide()
  win.search:Show()
  local filter = string.lower(strtrim(win.search:GetText() or ""))
  -- Group the recipes by kind, A to Z, and the recipes in each group A to Z.
  local groups, order = {}, {}
  for _, r in ipairs(entry.list) do
    local rname, icon, group, quality = describe(r)
    if filter == "" or string.find(string.lower(rname), filter, 1, true) or string.find(string.lower(group), filter, 1, true) then
      if not groups[group] then
        groups[group] = {}
        table.insert(order, group)
      end
      table.insert(groups[group], { recipe = r, name = rname, icon = icon, quality = quality })
    end
  end
  table.sort(order)
  local y, i, shown = 0, 0, 0
  for _, g in ipairs(order) do
    table.sort(groups[g], function(a, b) return a.name < b.name end)
    i = i + 1
    setRow(getRow(i), y, nil, g)
    y = y + ROW_H + 2
    for _, e in ipairs(groups[g]) do
      i = i + 1
      setRow(getRow(i), y, e.recipe, e.name, e.icon, e.quality)
      y = y + ROW_H
      shown = shown + 1
    end
    y = y + 6
  end
  local total = #entry.list
  local count = (filter ~= "" and (shown .. " of " .. total) or tostring(total)) .. (total == 1 and " recipe" or " recipes")
  win.meta:SetText(count .. "  ·  updated " .. timeAgo(entry.at) .. (own and "  ·  updates when you open the profession window" or ""))
  if shown == 0 and filter ~= "" then
    win.empty:SetText("No recipes match \"" .. filter .. "\".")
    win.empty:Show()
  end
  win.area.child:SetHeight(math.max(1, y))
  win.area.bar.Update()
end

local function build()
  win = T.Panel(UIParent, T.c.bg, { 0.55, 0.42, 0.24, 1 })
  _G.CWCRecipes = win
  win:SetSize(W, H)
  win:SetPoint("CENTER", UIParent, "CENTER", 260, 0)
  win:SetFrameStrata("DIALOG")
  win:SetToplevel(true)
  win:SetClampedToScreen(true)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:Hide()
  table.insert(UISpecialFrames, "CWCRecipes") -- Escape closes it

  win.icon = win:CreateTexture(nil, "ARTWORK")
  win.icon:SetSize(44, 44)
  win.icon:SetPoint("TOPLEFT", 18, -16)
  win.title = T.Text(win, "heading", 18, T.c.gold)
  win.title:SetPoint("TOPLEFT", win.icon, "TOPRIGHT", 12, -2)
  win.title:SetPoint("RIGHT", win, "RIGHT", -50, 0)
  win.who = T.Text(win, "bold", 14, T.c.cream)
  win.who:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -4)
  win.who:SetPoint("RIGHT", win, "RIGHT", -50, 0)

  local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function() win:Hide() end)

  win.meta = T.Text(win, "body", 12, T.c.muted)
  win.meta:SetPoint("TOPLEFT", 18, -72)
  win.meta:SetPoint("RIGHT", win, "RIGHT", -18, 0)
  win.meta:SetWordWrap(true)

  win.search = T.Input(win, W - 36, 40)
  win.search:SetPoint("TOPLEFT", 18, -98)
  win.search.hint = T.Text(win.search, "body", 13, T.c.muted)
  win.search.hint:SetPoint("LEFT", 8, 0)
  win.search.hint:SetText("Search recipes")
  win.search:SetScript("OnTextChanged", function(self)
    self.hint:SetShown((self:GetText() or "") == "")
    CWC.RefreshRecipes()
  end)
  win.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  win.area = T.ScrollArea(win, ROW_H * 3)
  win.area:SetPoint("TOPLEFT", 14, -136)
  win.area:SetPoint("BOTTOMRIGHT", -10, 34)

  win.empty = T.Text(win, "body", 13, T.c.cream)
  win.empty:SetPoint("TOPLEFT", 24, -150)
  win.empty:SetPoint("RIGHT", win, "RIGHT", -24, 0)
  win.empty:SetWordWrap(true)
  win.empty:SetSpacing(3)

  local foot = T.Text(win, "body", 12, T.c.muted)
  foot:SetPoint("BOTTOMLEFT", 18, 12)
  foot:SetPoint("RIGHT", win, "RIGHT", -18, 0)
  foot:SetText("Hover a recipe to see the item. Shift-click to link it in chat.")
end

-- Opens the recipe window for one character's profession.
function CWC.ShowRecipes(name, prof)
  if not name or not prof then return end
  if not win then build() end
  if current.name ~= name or current.prof ~= prof then
    win.search:SetText("")
    win.area.bar.ScrollTo(0)
  end
  current.name, current.prof = name, prof
  win:Show()
  win:Raise()
  CWC.RefreshRecipes()
end

-- Item names and icons can arrive a moment after the window opens.
local itemRefresh = false
CWC.On("GET_ITEM_INFO_RECEIVED", function()
  if itemRefresh or not win or not win:IsShown() then return end
  itemRefresh = true
  C_Timer.After(0.3, function()
    itemRefresh = false
    CWC.RefreshRecipes()
  end)
end)
