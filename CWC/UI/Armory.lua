local ADDON, CWC = ...
local T = CWC.Theme

-- Armory page: pick anyone in the guild to see their gear, both specs and a 3D view of them. The Guild
-- Master and Officers also get Raid Check, a table of everyone's gear at a glance.
-- The data comes from Core\Armory.lua.

local GREEN, AMBER, RED = { 0.5, 0.85, 0.5 }, { 1, 0.72, 0.3 }, { 1, 0.42, 0.36 }
local LEFT_SLOTS = { 1, 2, 3, 15, 5, 9, 16, 17, 18 }
local RIGHT_SLOTS = { 10, 6, 7, 8, 11, 12, 13, 14, 19 }
local TOP = 36                -- where the page's panels start, below the heading
local LIST_W, LIST_ROW = 220, 26
local CHECK_ROW = 32
local DRESSING_SCENE = 596    -- the game's own dressing room, for its camera and lighting

local ui = { listRows = {}, slots = {}, checkRows = {}, heads = {}, talentIcons = {} }
local selected                -- the character being shown
local mode, tab = "profile", "gear"
local query = ""
local view = { facing = 0, zoom = 1 }
local checkSort, checkDir = "low", -1
local message, messageAt      -- a short line about the last inspect

local function settings() return CWC_Account.settings end

local function isOfficer()
  local rec = CWC_Characters and CWC_Characters[CWC.PlayerName() or ""]
  return rec ~= nil and (rec.role == "Guild Master" or rec.role == "Officer")
end

local function qualityColour(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
  if c then return c.r, c.g, c.b end
  return T.c.cream[1], T.c.cream[2], T.c.cream[3]
end

local function timeAgo(t)
  local d = time() - (t or 0)
  if d < 60 then return "just now" end
  local function plural(n, unit) return n .. " " .. unit .. (n == 1 and "" or "s") .. " ago" end
  if d < 3600 then return plural(math.floor(d / 60), "minute") end
  if d < 86400 then return plural(math.floor(d / 3600), "hour") end
  if d < 30 * 86400 then return plural(math.floor(d / 86400), "day") end
  return "on " .. date("%d %b %Y", t)
end

local function specName(classFile, spec)
  if not spec then return nil end
  local best = 1
  for i = 2, 3 do if spec.points[i] > spec.points[best] then best = i end end
  if spec.points[best] == 0 then return "No talents yet" end
  local trees = CWC.TALENT_TREES[string.upper(classFile or "")] or {}
  return (trees[best] or "Tree " .. best) .. " (" .. table.concat(spec.points, "/") .. ")"
end

-- The spec from someone's roster details. A few records from old versions hold other text there.
local function savedSpec(rec)
  local spec = rec.spec
  return type(spec) == "string" and string.find(spec, "%(%d+/%d+/%d+%)") and spec or nil
end

local function findRecord(name)
  for _, rec in ipairs(CWC.ArmoryRecords()) do
    if rec.name == name then return rec end
  end
  return nil
end

-- Gear from someone's own CWC is as fresh as their last login, because any change would have been sent.
local function freshness(rec, at, inspected)
  if inspected then return at end
  return math.max(at or 0, rec.lastScanned or 0)
end

local function setMessage(text)
  message, messageAt = text, GetTime()
  CWC.RefreshArmory()
  C_Timer.After(8.5, function() CWC.RefreshArmory() end)
end

local function toggle(button, on)
  button.on = on
  local line, text = on and T.c.gold or T.c.line, on and T.c.gold or T.c.cream
  button:SetBackdropBorderColor(line[1], line[2], line[3], 1)
  button.text:SetTextColor(text[1], text[2], text[3], 1)
end

-- A button that stays lit while it's switched on.
local function toggleButton(parent, label, width, onClick)
  local b = T.Button(parent, label, width, onClick)
  b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1) end)
  b:SetScript("OnLeave", function(self) toggle(self, self.on) end)
  return b
end

---------------------------------------------------------------------------------------------------
-- 3D model
---------------------------------------------------------------------------------------------------

-- Two ways to draw someone. When they're you or close by, the game can draw them exactly as they are.
-- Otherwise your own character's body is drawn as their race and dressed in their gear. The game gives
-- addons no way to choose the body's sex, face or hair, so that one is labelled as a gear preview.

local model = { run = 0 }

local function makeScene(parent)
  local ok, scene = pcall(CreateFrame, "ModelScene", nil, parent, "ModelSceneMixinTemplate")
  if not ok or not scene then return nil end
  local okT = pcall(scene.TransitionToModelSceneID, scene, DRESSING_SCENE,
    CAMERA_TRANSITION_TYPE_IMMEDIATE or 1, CAMERA_MODIFICATION_TYPE_DISCARD or 1, true)
  -- The dressing room has a differently sized and placed spot for each race, and hands out the one for your
  -- own. Everyone is drawn in the human one, so the framing is the same whoever is looking.
  local okA, actor = pcall(function()
    return scene:GetPlayerActor(nil, nil, "Human", 3) or scene:GetPlayerActor()
  end)
  if not okT or not okA or not actor then
    scene:Hide()
    return nil
  end
  return scene, actor
end

local function applyView()
  if model.real and model.real:IsShown() then
    pcall(model.real.SetFacing, model.real, view.facing)
    if model.real.SetCamDistanceScale then pcall(model.real.SetCamDistanceScale, model.real, 1.3 * view.zoom) end
  end
  if model.scene and model.scene:IsShown() then
    pcall(model.actor.SetYaw, model.actor, (model.baseYaw or 0) + view.facing)
    if model.fov then pcall(model.scene.SetCameraFieldOfView, model.scene, model.fov * view.zoom) end
  end
end

-- A body drawn far too big fills the view with its legs. Bring one like that back to a normal height.
local MAX_HEIGHT, NORMAL_HEIGHT = 3.2, 2.1
local function fitBody(actor)
  pcall(function()
    local _, _, bottom, _, _, top = actor:GetActiveBoundingBox()
    local height = top and bottom and top - bottom or 0
    if height > 0 and height * actor:GetScale() > MAX_HEIGHT then actor:SetScale(NORMAL_HEIGHT / height) end
  end)
end

-- The unit to draw someone from, when the game can see them.
local function unitFor(name)
  if name == CWC.PlayerName() then return "player" end
  local function is(unit)
    local ok, yes = pcall(function()
      return UnitExists(unit) and UnitIsPlayer(unit) and UnitIsVisible(unit)
        and CWC.NormalizeName(GetUnitName(unit, true)) == name
    end)
    return ok and yes
  end
  if is("target") then return "target" end
  local unit = CWC.GroupUnits()[name]
  if unit and is(unit) then return unit end
  return nil
end

-- Armour first, then weapons in the hand they belong in. Hunters are shown holding their ranged weapon.
local function dress(actor, rec, g)
  local pending = false
  local function wear(slot, hand)
    local link = g.items[slot]
    if not link then return end
    local ok, r = pcall(actor.TryOn, actor, link, hand)
    if ok and r == ((Enum and Enum.ItemTryOnReason and Enum.ItemTryOnReason.DataPending) or 3) then pending = true end
  end
  for _, slot in ipairs({ 3, 5, 9, 10, 6, 7, 8, 19 }) do wear(slot) end
  if not g.hideHelm then wear(1) end
  if not g.hideCloak then wear(15) end
  if string.upper(rec.classFile or "") == "HUNTER" and g.items[18] then
    wear(18)
  else
    wear(16, "MAINHANDSLOT")
    wear(17, "SECONDARYHANDSLOT")
  end
  if actor.SetSheathed then pcall(actor.SetSheathed, actor, false) end
  return pending
end

local function drawRebuilt(rec, g, run)
  if model.scene == nil then
    local scene, actor = makeScene(ui.stage)
    model.scene, model.actor = scene or false, actor
    if scene then
      scene:ClearAllPoints()
      scene:SetPoint("TOPLEFT", 2, -2)
      scene:SetPoint("BOTTOMRIGHT", -2, 44)
      local ok, fov = pcall(scene.GetCameraFieldOfView, scene)
      model.fov = ok and tonumber(fov) or nil
      local okY, yaw = pcall(actor.GetYaw, actor)
      model.baseYaw = okY and tonumber(yaw) or 0
    end
  end
  if not model.scene then return false end
  local scene, actor = model.scene, model.actor
  scene:Show()
  scene:SetAlpha(0) -- the body arrives wearing your own gear, so it stays out of sight until it's dressed
  pcall(actor.Show, actor)
  local function load(raceID)
    local ok, r = pcall(actor.SetModelByUnit, actor, "player", false, true, false, true, false, raceID)
    return ok and r ~= false
  end
  local asRace = g.raceID and load(g.raceID)
  if not asRace and not load(nil) then return false end
  model.asRace = asRace
  applyView()

  local waited, dressed = 0, 0
  local function step()
    if run ~= model.run or not ui.page:IsVisible() then return end
    waited = waited + 0.25
    local okL, loaded = pcall(actor.IsLoaded, actor)
    local ready = not okL or loaded ~= false
    for _, link in pairs(g.items) do
      if not CWC.GearItem(link) then ready = false end
    end
    if ready or waited > 6 then
      if dressed == 0 then pcall(actor.Undress, actor) end
      local pending = dress(actor, rec, g)
      fitBody(actor)
      applyView()
      dressed = dressed + 1
      if dressed == 2 or not pending then scene:SetAlpha(1) end
      if dressed >= 4 then
        scene:SetAlpha(1)
        return
      end
    end
    C_Timer.After(dressed > 0 and 0.5 or 0.25, step)
  end
  C_Timer.After(0.25, step)
  return true
end

local SEX = { [2] = "male", [3] = "female" }

local function showModel(rec, g, payload)
  local unit = rec and unitFor(rec.name)
  -- Someone who was drawn for real stays that way when you look away from them.
  if model.key and rec and not unit and model.realName == rec.name then return end
  local key = rec and (rec.name .. "|" .. (unit and "real" or "") .. "|" .. (payload or "none")) or "nobody"
  if key == model.key then return end
  model.key = key
  model.realName = unit and rec.name or nil
  model.run = model.run + 1
  view.facing, view.zoom = 0, 1
  model.real:Hide()
  if model.scene then model.scene:Hide() end
  ui.stageText:SetText("")
  ui.modelNote:SetText("")
  if not rec then return end

  if unit then
    model.real:Show()
    pcall(model.real.ClearModel, model.real)
    pcall(model.real.SetUnit, model.real, unit)
    applyView()
    C_Timer.After(0.3, applyView)
    ui.modelNote:SetText("Real look  ·  drag to turn, scroll to zoom")
  elseif g and drawRebuilt(rec, g, model.run) then
    local note = "Gear preview  ·  drag to turn, scroll to zoom"
    if not model.asRace then
      note = note .. "\nTheir race can't be drawn here, so this is yours."
    elseif g.sex and SEX[g.sex] and g.sex ~= UnitSex("player") then
      note = note .. "\nThis character is " .. SEX[g.sex] .. ", but the game can only draw yours here."
    end
    ui.modelNote:SetText(note)
  elseif g then
    ui.stageText:SetText("The 3D view isn't available right now.")
  else
    ui.stageText:SetText("No gear yet")
  end
end

local function buildStage(parent)
  local stage = T.Card(parent)
  ui.stage = stage
  local mark = stage:CreateTexture(nil, "BORDER")
  mark:SetTexture(CWC.logoPath)
  mark:SetSize(170, 170)
  mark:SetPoint("CENTER", 0, 20)
  mark:SetAlpha(0.05)

  model.real = CreateFrame("DressUpModel", nil, stage)
  model.real:SetPoint("TOPLEFT", 2, -2)
  model.real:SetPoint("BOTTOMRIGHT", -2, 44)
  model.real:Hide()
  if model.real.HasScript and model.real:HasScript("OnModelLoaded") then
    model.real:SetScript("OnModelLoaded", applyView)
  end

  -- One see-through frame on top takes the mouse for both kinds of model.
  local mouse = CreateFrame("Frame", nil, stage)
  mouse:SetPoint("TOPLEFT", 2, -2)
  mouse:SetPoint("BOTTOMRIGHT", -2, 2)
  mouse:SetFrameLevel(stage:GetFrameLevel() + 30)
  mouse:EnableMouse(true)
  mouse:EnableMouseWheel(true)
  local lastX
  mouse:SetScript("OnMouseDown", function() lastX = GetCursorPosition() end)
  mouse:SetScript("OnMouseUp", function() lastX = nil end)
  mouse:SetScript("OnHide", function() lastX = nil end)
  mouse:SetScript("OnUpdate", function(self)
    if not lastX then return end
    local x = GetCursorPosition()
    view.facing = view.facing + (x - lastX) / self:GetEffectiveScale() * 0.012
    lastX = x
    applyView()
  end)
  mouse:SetScript("OnMouseWheel", function(_, delta)
    view.zoom = math.max(0.45, math.min(1.5, view.zoom - delta * 0.08))
    applyView()
  end)

  ui.modelNote = T.Text(mouse, "body", 11, T.c.muted)
  ui.modelNote:SetPoint("BOTTOMLEFT", 8, 6)
  ui.modelNote:SetPoint("BOTTOMRIGHT", -8, 6)
  ui.modelNote:SetJustifyH("CENTER")
  ui.modelNote:SetWordWrap(true)
  ui.stageText = T.Text(mouse, "body", 13, T.c.muted)
  ui.stageText:SetPoint("CENTER", 0, 20)
  ui.stageText:SetWidth(200)
  ui.stageText:SetJustifyH("CENTER")
  ui.stageText:SetWordWrap(true)
  return stage
end

---------------------------------------------------------------------------------------------------
-- Gear slots
---------------------------------------------------------------------------------------------------

-- For the right-hand column, where the game has no room to put your own item on the right and would swap the
-- two round. The tooltips go to the left of the slot instead: their item first, then yours, like everywhere else.
local function placeTooltips(row)
  local tip, first, second = GameTooltip, ShoppingTooltip1, ShoppingTooltip2
  if tip:GetOwner() ~= row or not tip:IsShown() then return end
  local scale = tip:GetEffectiveScale()
  local width = tip:GetWidth()
  local after = tip
  -- With two of yours to compare (rings and trinkets), the game puts the second next to theirs.
  for _, mine in ipairs({ second or false, first or false }) do
    if mine and mine:IsShown() then
      mine:ClearAllPoints()
      mine:SetPoint("TOPLEFT", after, "TOPRIGHT", 0, 0)
      width = width + mine:GetWidth() * mine:GetEffectiveScale() / scale
      after = mine
    end
  end
  local rowLeft = row:GetLeft() * row:GetEffectiveScale() / scale
  tip:ClearAllPoints()
  tip:SetPoint("BOTTOMLEFT", row, "TOPLEFT", math.max(0, rowLeft - width) - rowLeft, 0)
end

local function buildSlot(parent, slot, right)
  local r = CreateFrame("Button", nil, parent)
  r.slot = slot
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  r.bg:SetColorTexture(1, 1, 1, 0.03)
  r.edge = r:CreateTexture(nil, "BORDER")
  r.edge:SetPoint("LEFT", 5, 0)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetPoint("CENTER", r.edge, "CENTER", 0, 0)
  r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.name = T.Text(r, "bold", 12)
  r.name:SetWordWrap(true)
  r.info = T.Text(r, "body", 11, T.c.muted)
  r.info:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
  r:SetScript("OnEnter", function(self)
    self.bg:SetColorTexture(1, 1, 1, 0.08)
    if not self.link then return end
    GameTooltip:SetOwner(self, right and "ANCHOR_NONE" or "ANCHOR_RIGHT")
    if right then GameTooltip:SetPoint("BOTTOMRIGHT", self, "TOPLEFT", 0, 0) end
    pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
    GameTooltip:Show()
    -- Your own item can appear a moment later, or when Shift is pressed, so this keeps up while you hover.
    if right then self:SetScript("OnUpdate", function() pcall(placeTooltips, self) end) end
  end)
  r:SetScript("OnLeave", function(self)
    self:SetScript("OnUpdate", nil)
    self.bg:SetColorTexture(1, 1, 1, 0.03)
    GameTooltip:Hide()
  end)
  -- Shift-click links the item in chat, like anywhere else in the game.
  r:SetScript("OnClick", function(self)
    if self.fullLink and HandleModifiedItemClick then pcall(HandleModifiedItemClick, self.fullLink) end
  end)
  return r
end

local function fillSlot(r, g)
  local link = g and g.items[r.slot]
  r.link, r.fullLink = link, nil
  local slotName = CWC.GEAR_SLOT_NAME[r.slot]
  local info = link and CWC.GearItem(link)
  T.Font(r.name, "bold", 12)
  if info then
    r.fullLink = info.link
    local cr, cg, cb = qualityColour(info.quality)
    r.edge:SetColorTexture(cr, cg, cb, 0.9)
    r.icon:SetTexture(info.icon or T.fallbackIcon)
    r.icon:Show()
    r.name:SetTextColor(cr, cg, cb, 1)
    -- A long name drops a size to stay on one line, and wraps if it still doesn't fit.
    if T.Measure(r.name, info.name) > (r.textW or 180) then T.Font(r.name, "bold", 11) end
    r.name:SetText(info.name)
    if r.slot == 19 then
      r.info:SetText(slotName)
      r.info:SetTextColor(T.c.muted[1], T.c.muted[2], T.c.muted[3], 1)
    else
      local text, col = slotName .. "  ·  item level " .. info.level, T.c.muted
      if CWC.GearCanEnchant(r.slot, link) and not CWC.GearEnchant(link) then
        text, col = "Item level " .. info.level .. "  ·  no enchant", AMBER
      end
      r.info:SetText(text)
      r.info:SetTextColor(col[1], col[2], col[3], 1)
    end
  else
    r.edge:SetColorTexture(1, 1, 1, 0.07)
    r.icon:Hide()
    r.name:SetText(slotName)
    r.name:SetTextColor(T.c.muted[1], T.c.muted[2], T.c.muted[3], 1)
    r.info:SetTextColor(T.c.muted[1], T.c.muted[2], T.c.muted[3], 0.8)
    local twoHand = r.slot == 17 and g and g.items[16] and CWC.GearItem(g.items[16])
    if link then
      r.info:SetText("Loading")
    elseif not g then
      r.info:SetText("Not known yet")
    elseif twoHand and twoHand.equipLoc == "INVTYPE_2HWEAPON" then
      r.info:SetText("Using a two-hander")
    else
      r.info:SetText("Empty")
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Talents
---------------------------------------------------------------------------------------------------

local function talentIcon(i)
  local b = ui.talentIcons[i]
  if b then return b end
  b = CreateFrame("Frame", nil, ui.talents)
  b:SetSize(32, 32)
  b:EnableMouse(true)
  b.edge = b:CreateTexture(nil, "BORDER")
  b.edge:SetAllPoints()
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1)
  b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.tag = b:CreateTexture(nil, "OVERLAY")
  b.tag:SetColorTexture(0, 0, 0, 0.85)
  b.tag:SetSize(13, 13)
  b.tag:SetPoint("BOTTOMRIGHT", 2, -2)
  b.rank = b:CreateFontString(nil, "OVERLAY", nil, 2)
  T.Font(b.rank, "bold", 11)
  b.rank:SetPoint("CENTER", b.tag, "CENTER", 0, 0)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetSpellByID, GameTooltip, self.talent.spell)
    GameTooltip:AddLine("Rank " .. self.talent.rank .. " of " .. self.talent.max, T.c.gold[1], T.c.gold[2], T.c.gold[3])
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  ui.talentIcons[i] = b
  return b
end

local function spellIcon(id)
  local fn = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
  local ok, icon = pcall(fn, id)
  return ok and icon or T.fallbackIcon
end

local function fillTalents(rec, g, inspected)
  for _, b in ipairs(ui.talentIcons) do b:Hide() end
  local used = 0
  for i, card in ipairs(ui.specCards) do
    local spec = g and g.specs[i]
    local active = g and g.active == i
    card.title:SetText(active and "SPEC " .. i .. "  ·  IN USE" or "SPEC " .. i)
    if inspected then card.title:SetText(i == 1 and "SPEC IN USE" or "OTHER SPEC") end
    card.name:SetText(specName(rec and rec.classFile, spec) or "Not known")
    local why = ""
    if not g then
      why = "Their talents show up once their gear does."
    elseif not spec and inspected then
      why = i == 2 and "Inspecting only shows the spec someone is using." or "Their talents couldn't be read."
    elseif not spec then
      why = i == 2 and "They don't have a second spec." or "Their talents couldn't be read."
      if i == 2 then card.name:SetText("None") end
    end
    card.why:SetText(why)
    local trees = CWC.TALENT_TREES[string.upper(rec and rec.classFile or "")] or {}
    local colW = math.max(100, ((card:GetWidth() or 380) - 32) / 3)
    local perRow = math.max(1, math.floor(colW / 38))
    for t = 1, 3 do
      local head = card.trees[t]
      head:ClearAllPoints()
      head:SetPoint("TOPLEFT", 16 + (t - 1) * colW, -66)
      head:SetWidth(colW - 6)
      head:SetText(spec and ((trees[t] or "Tree " .. t) .. "\n" .. spec.points[t] .. (spec.points[t] == 1 and " point" or " points")) or "")
      for n, talent in ipairs(spec and spec.trees[t] or {}) do
        used = used + 1
        local b = talentIcon(used)
        b.talent = talent
        b.icon:SetTexture(spellIcon(talent.spell))
        local full = talent.rank >= talent.max
        local c = full and T.c.gold or GREEN
        b.edge:SetColorTexture(c[1], c[2], c[3], 0.9)
        b.rank:SetText(talent.rank)
        b.rank:SetTextColor(c[1], c[2], c[3], 1)
        b:SetFrameLevel(card:GetFrameLevel() + 3)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", card, "TOPLEFT", 16 + (t - 1) * colW + ((n - 1) % perRow) * 38,
          -104 - math.floor((n - 1) / perRow) * 40)
        b:Show()
      end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Character list
---------------------------------------------------------------------------------------------------

local function listRow(i)
  local r = ui.listRows[i]
  if r then return r end
  r = CreateFrame("Button", nil, ui.listArea.child)
  r:SetHeight(LIST_ROW)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * LIST_ROW)
  r:SetPoint("RIGHT", ui.listArea.child, "RIGHT", 0, 0)
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  r.level = T.Text(r, "body", 12, T.c.muted)
  r.level:SetPoint("RIGHT", -6, 0)
  r.level:SetWidth(24)
  r.level:SetJustifyH("RIGHT")
  r.name = T.Text(r, "bold", 12)
  r.name:SetPoint("LEFT", 8, 0)
  r:SetScript("OnClick", function(self) CWC.SelectArmory(self.who) end)
  r:SetScript("OnEnter", function(self) if self.who ~= selected then self.bg:SetColorTexture(1, 1, 1, 0.05) end end)
  r:SetScript("OnLeave", function(self) if self.who ~= selected then self.bg:SetColorTexture(1, 1, 1, 0) end end)
  ui.listRows[i] = r
  return r
end

local function fillList()
  local list = {}
  for _, rec in ipairs(CWC.ArmoryRecords()) do
    local hay = string.lower((rec.name or "") .. " " .. (rec.className or "") .. " " .. (rec.spec or ""))
    if rec.name and (query == "" or string.find(hay, query, 1, true)) then
      table.insert(list, { rec = rec, has = CWC.GetGear(rec.name) ~= nil })
    end
  end
  table.sort(list, function(a, b)
    if a.has ~= b.has then return a.has end
    return string.lower(a.rec.name) < string.lower(b.rec.name)
  end)
  local w = ui.listArea.sf:GetWidth() or 180
  for i, e in ipairs(list) do
    local r = listRow(i)
    r.who = e.rec.name
    local cr, cg, cb = T.ClassColour(e.rec.classFile)
    r.name:SetTextColor(cr, cg, cb, e.has and 1 or 0.45) -- faded: no gear to show yet
    T.Font(r.name, "bold", 12)
    if T.Measure(r.name, e.rec.name) > w - 44 then T.Font(r.name, "bold", 11) end
    r.name:SetText(e.rec.name)
    r.level:SetText(e.rec.level or "")
    local g = T.c.gold
    if e.rec.name == selected then
      r.bg:SetColorTexture(g[1], g[2], g[3], 0.16)
    else
      r.bg:SetColorTexture(1, 1, 1, 0)
    end
    r:Show()
  end
  for i = #list + 1, #ui.listRows do ui.listRows[i]:Hide() end
  ui.listArea.child:SetHeight(math.max(1, #list * LIST_ROW))
  ui.listArea.bar.Update()
  ui.listEmpty:SetShown(#list == 0)
end

---------------------------------------------------------------------------------------------------
-- Profile
---------------------------------------------------------------------------------------------------

local function stat(i, label)
  local s = { label = T.Text(ui.profile, "bold", 10, T.c.gold), value = T.Text(ui.profile, "bold", 17, T.c.cream) }
  s.label:SetPoint("TOPRIGHT", ui.profile, "TOPRIGHT", -16 - (4 - i) * 100, -15)
  s.label:SetWidth(96)
  s.label:SetJustifyH("RIGHT")
  s.label:SetText(label)
  s.value:SetPoint("TOPRIGHT", s.label, "BOTTOMRIGHT", 0, -4)
  s.value:SetJustifyH("RIGHT")
  function s.Set(text, col)
    col = col or T.c.cream
    s.value:SetText(text)
    s.value:SetTextColor(col[1], col[2], col[3], 1)
  end
  return s
end

local function countColour(n) return n == 0 and GREEN or (n < 3 and AMBER or RED) end

local function fillProfile()
  local rec = selected and findRecord(selected)
  local g, at, inspected, payload
  if rec then g, at, inspected, payload = CWC.GetGear(rec.name) end
  if not rec then
    ui.name:SetText("Pick a character")
    ui.name:SetTextColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1)
    ui.sub:SetText("")
  else
    ui.name:SetText(rec.name)
    ui.name:SetTextColor(T.ClassColour(rec.classFile))
    local who = {}
    if rec.level then table.insert(who, "Level " .. rec.level) end
    if CWC.IsText(rec.race) then table.insert(who, rec.race) end
    if CWC.IsText(rec.className) then table.insert(who, rec.className) end
    local spec = g and specName(rec.classFile, g.specs[g.active] or g.specs[1]) or savedSpec(rec)
    ui.sub:SetText(table.concat(who, " ") .. (spec and ("  ·  " .. spec) or ""))
  end

  local audit = g and CWC.AuditGear(g)
  if audit then
    local wait = audit.loading
    ui.stats[1].Set(audit.itemLevel or "-")
    ui.stats[2].Set(wait and "-" or #audit.low, not wait and countColour(#audit.low))
    ui.stats[3].Set(#audit.plain, countColour(#audit.plain))
    ui.stats[4].Set(#audit.empty, countColour(#audit.empty))
  else
    for _, s in ipairs(ui.stats) do s.Set("-", T.c.muted) end
  end

  local status = ""
  if g and inspected then
    status = "Inspected " .. timeAgo(at)
  elseif g then
    status = "Updated " .. timeAgo(freshness(rec, at))
  elseif rec then
    status = "No gear yet. It arrives once they log in with CWC 0.10.0 or newer."
  end
  if message and GetTime() - messageAt < 8 then status = message end
  ui.status:SetText(status)

  toggle(ui.gearTab, tab == "gear")
  toggle(ui.talentTab, tab == "talents")
  ui.gear:SetShown(tab == "gear")
  ui.talents:SetShown(tab == "talents")
  if tab == "gear" then
    for _, r in ipairs(ui.slots) do fillSlot(r, g) end
    showModel(rec, g, payload)
  else
    fillTalents(rec, g, inspected)
  end
end

---------------------------------------------------------------------------------------------------
-- Raid Check
---------------------------------------------------------------------------------------------------

local CHECK_COLS = {
  { key = "name", label = "Character", w = 200 },
  { key = "spec", label = "Spec", w = 220 },
  { key = "itemLevel", label = "Item level", w = 90 },
  { key = "low", label = "Green or worse", w = 120 },
  { key = "plain", label = "No enchant", w = 100 },
  { key = "empty", label = "Empty slots", w = 100 },
  { key = "at", label = "Updated", w = 150 },
}

local function checkList()
  local group = settings().raidCheckGroup and CWC.GroupUnits() or nil
  local list, without = {}, 0
  for _, rec in ipairs(CWC.ArmoryRecords()) do
    if rec.name and (not group or group[rec.name]) and (not settings().raidCheck60 or (rec.level or 0) >= 60) then
      local g, at, inspected = CWC.GetGear(rec.name)
      local e = { rec = rec, name = string.lower(rec.name), g = g, inspected = inspected }
      if g then
        local a = CWC.AuditGear(g)
        e.audit = a
        e.itemLevel, e.low, e.plain, e.empty = a.itemLevel or 0, #a.low, #a.plain, #a.empty
        e.at = freshness(rec, at, inspected)
        e.specText = specName(rec.classFile, g.specs[g.active] or g.specs[1]) or savedSpec(rec) or "Unknown"
        e.spec = e.specText
      else
        without = without + 1
        e.specText = savedSpec(rec) or "Unknown"
      end
      table.insert(list, e)
      if group then group[rec.name] = nil end
    end
  end
  -- Any guild member in the group CWC knows nothing about still gets a row, so nobody is missed.
  for name, unit in pairs(group or {}) do
    local level = UnitLevel(unit)
    if not settings().raidCheck60 or (tonumber(level) or 0) >= 60 then
      local className, classFile = UnitClass(unit)
      without = without + 1
      table.insert(list, { rec = { name = name, className = className, classFile = classFile, level = level },
        name = string.lower(name), specText = "Unknown" })
    end
  end
  table.sort(list, function(a, b)
    if (a.g ~= nil) ~= (b.g ~= nil) then return a.g ~= nil end -- no gear yet: always at the bottom
    local x, y = a[checkSort], b[checkSort]
    if x ~= y and x ~= nil and y ~= nil then
      if checkDir == 1 then return x < y end
      return x > y
    end
    return a.name < b.name
  end)
  return list, without
end

local function layoutCheckCols()
  local natural = 0
  for _, c in ipairs(CHECK_COLS) do natural = natural + c.w end
  local scale = math.max(1, (ui.checkArea.sf:GetWidth() or natural) - 16) / natural
  local x = 12
  for _, c in ipairs(CHECK_COLS) do
    c.x, c.width = x, c.w * scale
    x = x + c.width
  end
end

local function checkRow(i)
  local r = ui.checkRows[i]
  if r then return r end
  r = CreateFrame("Button", nil, ui.checkArea.child)
  r:SetHeight(CHECK_ROW)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * CHECK_ROW)
  r:SetPoint("RIGHT", ui.checkArea.child, "RIGHT", 0, 0)
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  r.shade = i % 2 == 0 and 0.03 or 0
  r.bg:SetColorTexture(1, 1, 1, r.shade)
  r.cells = {}
  for _, c in ipairs(CHECK_COLS) do
    r.cells[c.key] = T.Text(r, (c.key == "spec" or c.key == "at") and "body" or "bold", 13)
  end
  r:SetScript("OnClick", function(self) CWC.SelectArmory(self.e.rec.name) end)
  r:SetScript("OnLeave", function(self)
    self.bg:SetColorTexture(1, 1, 1, self.shade)
    GameTooltip:Hide()
  end)
  r:SetScript("OnEnter", function(self)
    self.bg:SetColorTexture(T.c.gold[1], T.c.gold[2], T.c.gold[3], 0.12)
    local a = self.e.audit
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    GameTooltip:AddLine(self.e.rec.name, T.ClassColour(self.e.rec.classFile))
    if not a then
      GameTooltip:AddLine("No gear yet. Ask them to update CWC, or use Inspect my group when they're in your group.", 0.8, 0.8, 0.8, true)
    else
      if #a.low > 0 then
        GameTooltip:AddLine("Green or worse", T.c.gold[1], T.c.gold[2], T.c.gold[3])
        for _, it in ipairs(a.low) do
          local cr, cg, cb = qualityColour(it.quality)
          GameTooltip:AddLine(it.slot .. ": " .. it.name, cr, cg, cb)
        end
      end
      if #a.plain > 0 then
        GameTooltip:AddLine("No enchant", T.c.gold[1], T.c.gold[2], T.c.gold[3])
        GameTooltip:AddLine(table.concat(a.plain, ", "), 0.9, 0.9, 0.9, true)
      end
      if #a.empty > 0 then
        GameTooltip:AddLine("Empty slots", T.c.gold[1], T.c.gold[2], T.c.gold[3])
        GameTooltip:AddLine(table.concat(a.empty, ", "), 0.9, 0.9, 0.9, true)
      end
      if #a.low + #a.plain + #a.empty == 0 and not a.loading then
        GameTooltip:AddLine("Nothing to flag", GREEN[1], GREEN[2], GREEN[3])
      end
    end
    GameTooltip:AddLine("Click to see their gear", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  ui.checkRows[i] = r
  return r
end

local function fillCheck()
  toggle(ui.only60, settings().raidCheck60)
  toggle(ui.onlyGroup, settings().raidCheckGroup)
  layoutCheckCols()
  for _, h in ipairs(ui.heads) do
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", ui.check, "TOPLEFT", 16 + h.col.x, -58)
    h:SetSize(h.col.width - 6, 24)
    local on = checkSort == h.col.key
    h.text:SetText(string.upper(h.col.label) .. (on and (checkDir == 1 and "  ^" or "  v") or ""))
  end

  local list, without = checkList()
  for i, e in ipairs(list) do
    local r = checkRow(i)
    r.e = e
    local function cell(key, text, col)
      local fs = r.cells[key]
      for _, c in ipairs(CHECK_COLS) do
        if c.key == key then
          fs:ClearAllPoints()
          fs:SetPoint("LEFT", c.x, 0)
          fs:SetWidth(c.width - 8)
        end
      end
      col = col or T.c.cream
      fs:SetText(text)
      fs:SetTextColor(col[1], col[2], col[3], 1)
    end
    cell("name", e.rec.name)
    r.cells.name:SetTextColor(T.ClassColour(e.rec.classFile))
    cell("spec", e.specText, T.c.muted)
    if e.g then
      local wait = e.audit.loading
      cell("itemLevel", e.audit.itemLevel or "Loading")
      cell("low", wait and "Loading" or e.low, not wait and countColour(e.low) or T.c.muted)
      cell("plain", e.plain, countColour(e.plain))
      cell("empty", e.empty, countColour(e.empty))
      cell("at", timeAgo(e.at) .. (e.inspected and " (inspected)" or ""), T.c.muted)
    else
      for _, key in ipairs({ "itemLevel", "low", "plain", "empty" }) do cell(key, "-", T.c.muted) end
      cell("at", "No gear yet", T.c.muted)
    end
    r:Show()
  end
  for i = #list + 1, #ui.checkRows do ui.checkRows[i]:Hide() end
  ui.checkArea.child:SetHeight(math.max(1, #list * CHECK_ROW))
  ui.checkArea.bar.Update()

  local text = #list .. (#list == 1 and " character" or " characters")
  if without > 0 then text = text .. "  ·  " .. without .. " with no gear yet" end
  local done, total = CWC.InspectProgress()
  if done then
    text = "Inspecting " .. math.min(done + 1, total) .. " of " .. total
  elseif message and GetTime() - messageAt < 8 then
    text = message
  end
  ui.checkStatus:SetText(text)
end

---------------------------------------------------------------------------------------------------
-- Layout and refresh
---------------------------------------------------------------------------------------------------

function CWC.LayoutArmory()
  if not ui.page then return end
  local w, h = ui.gear:GetWidth() or 0, ui.gear:GetHeight() or 0
  if w < 100 or h < 100 then return end
  local col = math.max(236, math.floor(w * 0.32))
  local step = h / 9
  local size = math.max(24, math.min(40, math.floor(step) - 10))
  for i, r in ipairs(ui.slots) do
    local right = i > 9
    local n = right and i - 9 or i
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", right and (w - col) or 0, -(n - 1) * step)
    r:SetSize(col, step - 4)
    r.edge:SetSize(size + 2, size + 2)
    r.icon:SetSize(size, size)
    r.textW = col - size - 26
    r.name:ClearAllPoints()
    r.name:SetPoint("TOPLEFT", r, "LEFT", size + 16, 14)
    r.name:SetWidth(r.textW)
    r.info:SetWidth(r.textW)
  end
  ui.stage:ClearAllPoints()
  ui.stage:SetPoint("TOPLEFT", ui.gear, "TOPLEFT", col + 12, 0)
  ui.stage:SetPoint("BOTTOMRIGHT", ui.gear, "BOTTOMRIGHT", -(col + 12), 4)
  local half = (w - 12) / 2
  for i, card in ipairs(ui.specCards) do
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", (i - 1) * (half + 12), 0)
    card:SetSize(half, h - 4)
  end
  CWC.RefreshArmory()
end

local queued = false
local function draw()
  if not ui.page or not ui.page:IsVisible() then return end
  local officer = isOfficer()
  if not officer then mode = "profile" end
  ui.profileBtn:SetShown(officer)
  ui.checkBtn:SetShown(officer)
  toggle(ui.profileBtn, mode == "profile")
  toggle(ui.checkBtn, mode == "check")
  ui.list:SetShown(mode == "profile")
  ui.profile:SetShown(mode == "profile")
  ui.check:SetShown(mode == "check")
  if mode == "check" then
    fillCheck()
    return
  end
  if not selected then selected = CWC.PlayerName() end
  fillList()
  fillProfile()
end

-- Refreshes are gathered up, because item details and shared gear arrive in lots of small pieces.
function CWC.RefreshArmory()
  if queued or not ui.page or not ui.page:IsVisible() then return end
  queued = true
  C_Timer.After(0.05, function()
    queued = false
    draw()
  end)
end

function CWC.SelectArmory(name)
  selected, mode = name, "profile"
  message = nil
  CWC.RequestGear(name)
  CWC.RefreshArmory()
end

function CWC.OpenArmory(name)
  CWC.OpenWindow("armory")
  CWC.SelectArmory(name)
end

function CWC.BuildArmoryPage(page)
  ui.page = page
  local s = settings()
  if s.raidCheck60 == nil then s.raidCheck60 = true end

  local h = T.Text(page, "heading", 20, T.c.gold)
  h:SetPoint("TOPLEFT", 0, 0)
  h:SetText("Armory")

  ui.checkBtn = toggleButton(page, "Raid Check", 104, function() mode = "check"; CWC.RefreshArmory() end)
  ui.checkBtn:SetPoint("TOPRIGHT", 0, 2)
  ui.profileBtn = toggleButton(page, "Characters", 104, function() mode = "profile"; CWC.RefreshArmory() end)
  ui.profileBtn:SetPoint("RIGHT", ui.checkBtn, "LEFT", -8, 0)
  -- Left: everyone, those with gear to show first.
  local list = T.Card(page)
  ui.list = list
  list:SetPoint("TOPLEFT", 0, -TOP)
  list:SetPoint("BOTTOMLEFT", 0, 0)
  list:SetWidth(LIST_W)
  local search = T.Input(list, LIST_W - 20, 40)
  search:SetPoint("TOPLEFT", 10, -10)
  local hint = T.Text(search, "body", 13, T.c.muted)
  hint:SetPoint("LEFT", 8, 0)
  hint:SetText("Search")
  search:SetScript("OnTextChanged", function(self)
    local text = self:GetText() or ""
    hint:SetShown(text == "")
    query = strtrim(string.lower(text))
    CWC.RefreshArmory()
  end)
  ui.listArea = T.ScrollArea(list, LIST_ROW * 2)
  ui.listArea:SetPoint("TOPLEFT", 6, -44)
  ui.listArea:SetPoint("BOTTOMRIGHT", -2, 8)
  ui.listEmpty = T.Text(list, "body", 13, T.c.muted)
  ui.listEmpty:SetPoint("TOP", 0, -64)
  ui.listEmpty:SetText("Nobody matches")
  ui.listEmpty:Hide()

  -- Right: the chosen character.
  local p = T.Card(page)
  ui.profile = p
  p:SetPoint("TOPLEFT", list, "TOPRIGHT", 12, 0)
  p:SetPoint("BOTTOMRIGHT", 0, 0)
  ui.name = T.Text(p, "heading", 19, T.c.gold)
  ui.name:SetPoint("TOPLEFT", 16, -12)
  ui.sub = T.Text(p, "body", 13, T.c.cream)
  ui.sub:SetPoint("TOPLEFT", 16, -38)
  ui.sub:SetPoint("TOPRIGHT", p, "TOPRIGHT", -424, -38)
  ui.sub:SetWordWrap(true)
  ui.stats = { stat(1, "ITEM LEVEL"), stat(2, "GREEN OR WORSE"), stat(3, "NO ENCHANT"), stat(4, "EMPTY SLOTS") }
  ui.gearTab = toggleButton(p, "Gear", 84, function() tab = "gear"; CWC.RefreshArmory() end)
  ui.gearTab:SetPoint("TOPLEFT", 16, -76)
  ui.talentTab = toggleButton(p, "Talents", 84, function() tab = "talents"; CWC.RefreshArmory() end)
  ui.talentTab:SetPoint("LEFT", ui.gearTab, "RIGHT", 8, 0)
  ui.status = T.Text(p, "body", 12, T.c.muted)
  ui.status:SetPoint("TOPLEFT", 210, -80)
  ui.status:SetPoint("TOPRIGHT", -16, -80)
  ui.status:SetJustifyH("RIGHT")
  ui.status:SetWordWrap(true)

  ui.gear = CreateFrame("Frame", nil, p)
  ui.gear:SetPoint("TOPLEFT", 16, -114)
  ui.gear:SetPoint("BOTTOMRIGHT", -16, 8)
  for _, slot in ipairs(LEFT_SLOTS) do table.insert(ui.slots, buildSlot(ui.gear, slot)) end
  for _, slot in ipairs(RIGHT_SLOTS) do table.insert(ui.slots, buildSlot(ui.gear, slot, true)) end
  buildStage(ui.gear)

  ui.talents = CreateFrame("Frame", nil, p)
  ui.talents:SetPoint("TOPLEFT", 16, -114)
  ui.talents:SetPoint("BOTTOMRIGHT", -16, 8)
  ui.talents:Hide()
  ui.specCards = {}
  for i = 1, 2 do
    local c = T.Panel(ui.talents, { 0, 0, 0, 0.25 }, T.c.line)
    c.title = T.Text(c, "bold", 11, T.c.gold)
    c.title:SetPoint("TOPLEFT", 16, -14)
    c.name = T.Text(c, "bold", 15, T.c.cream)
    c.name:SetPoint("TOPLEFT", 16, -32)
    c.why = T.Text(c, "body", 13, T.c.muted)
    c.why:SetPoint("TOPLEFT", 16, -58)
    c.why:SetPoint("TOPRIGHT", -16, -58)
    c.why:SetWordWrap(true)
    c.trees = {}
    for t = 1, 3 do c.trees[t] = T.Text(c, "body", 12, T.c.muted) end
    ui.specCards[i] = c
  end

  -- Raid Check fills the page.
  local ck = T.Card(page)
  ui.check = ck
  ck:SetPoint("TOPLEFT", 0, -TOP)
  ck:SetPoint("BOTTOMRIGHT", 0, 0)
  ck:Hide()
  ui.only60 = toggleButton(ck, "Level 60 only", 110, function()
    settings().raidCheck60 = not settings().raidCheck60
    CWC.RefreshArmory()
  end)
  ui.only60:SetPoint("TOPLEFT", 16, -14)
  ui.onlyGroup = toggleButton(ck, "My group only", 116, function()
    settings().raidCheckGroup = not settings().raidCheckGroup
    CWC.RefreshArmory()
  end)
  ui.onlyGroup:SetPoint("LEFT", ui.only60, "RIGHT", 8, 0)
  local inspect = T.Button(ck, "Inspect my group", 136, function()
    local queuedCount, far = CWC.InspectGroup()
    if queuedCount == 0 and far == 0 then
      setMessage("No guild mates in your group need inspecting")
    elseif far > 0 then
      setMessage(queuedCount .. " to inspect, " .. far .. " too far away")
    else
      CWC.RefreshArmory()
    end
  end)
  inspect:SetPoint("TOPRIGHT", -16, -14)
  local ask = T.Button(ck, "Ask for updates", 128, function()
    CWC.RequestAllGear()
    setMessage("Asked everyone online for their latest gear")
  end)
  ask:SetPoint("RIGHT", inspect, "LEFT", -8, 0)
  ui.checkStatus = T.Text(ck, "body", 13, T.c.muted)
  ui.checkStatus:SetPoint("LEFT", ui.onlyGroup, "RIGHT", 14, 0)
  ui.checkStatus:SetPoint("RIGHT", ask, "LEFT", -14, 0)
  for _, c in ipairs(CHECK_COLS) do
    local b = CreateFrame("Button", nil, ck)
    b.col = c
    b.text = T.Text(b, "bold", 11, T.c.gold)
    b.text:SetPoint("LEFT", 0, 0)
    b:SetScript("OnClick", function()
      if checkSort == c.key then
        checkDir = -checkDir
      else
        checkSort = c.key
        checkDir = (c.key == "name" or c.key == "spec" or c.key == "itemLevel") and 1 or -1
      end
      CWC.RefreshArmory()
    end)
    table.insert(ui.heads, b)
  end
  local rule = T.Rule(ck, 0.3)
  rule:SetPoint("TOPLEFT", 16, -84)
  rule:SetPoint("TOPRIGHT", -16, -84)
  ui.checkArea = T.ScrollArea(ck, CHECK_ROW * 2)
  ui.checkArea:SetPoint("TOPLEFT", 16, -88)
  ui.checkArea:SetPoint("BOTTOMRIGHT", -8, 10)

  -- The page's size is only known once it has been drawn.
  ui.gear:SetScript("OnSizeChanged", function() C_Timer.After(0, CWC.LayoutArmory) end)
  -- Models are drawn again whenever they come back into view.
  ui.gear:SetScript("OnShow", function()
    model.key = nil
    CWC.RefreshArmory()
  end)
  page:SetScript("OnShow", function()
    C_Timer.After(0, CWC.LayoutArmory)
  end)
end

for _, ev in ipairs({ "GET_ITEM_INFO_RECEIVED", "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE" }) do
  CWC.On(ev, function()
    if ev == "PLAYER_TARGET_CHANGED" and mode ~= "profile" then return end
    CWC.RefreshArmory()
  end)
end
