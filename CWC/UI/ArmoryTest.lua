local ADDON, CWC = ...
local T = CWC.Theme

-- /cwc armorytest: a hidden test window for the planned Armory page. It tries each way of drawing a
-- character in 3D and lists what the game lets an addon read, so the Armory can be built on what works.
-- It only reads and draws. Nothing is shared with the guild.

local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18, 19 }
local RACES = { { 1, "Human" }, { 3, "Dwarf" }, { 4, "Night Elf" }, { 7, "Gnome" } }
local DRESSING_SCENE = 596 -- the game's own dressing room, for its camera and lighting

local frame
local report = {}
local results = {}   -- report lines by key, so a repeat run replaces its line
local order = {}
local raceIndex = 1
local run = 0
local inspecting     -- GUID of the player being inspected

local function note(key, text)
  if results[key] == nil then table.insert(order, key) end
  results[key] = text
  for i = #report, 1, -1 do report[i] = nil end
  for _, k in ipairs(order) do table.insert(report, k .. ": " .. results[k]) end
  local all = table.concat(report, "\n")
  CWC_Account.armoryTest = all
  if frame then frame.text:SetText(all) end
end

-- A value as text. Some values are hidden from addons by the game, and those can't even be compared.
local function show(v)
  if issecretvalue and issecretvalue(v) then return "hidden by the game" end
  return tostring(v)
end

local function try(fn, ...)
  if not fn then return false, "not in this game version" end
  return pcall(fn, ...)
end

-- Item links a unit is wearing.
local function gearOf(unit)
  local list = {}
  for _, slot in ipairs(SLOTS) do
    local ok, link = pcall(GetInventoryItemLink, unit, slot)
    if ok and type(link) == "string" and not (issecretvalue and issecretvalue(link)) then table.insert(list, link) end
  end
  return list
end

local function preload(links)
  for _, link in ipairs(links) do
    local id = tonumber(string.match(link, "item:(%d+)"))
    if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  end
end

-- Who's being tested: a friendly player you have targeted, otherwise you.
local function subject()
  local ok, player = pcall(function()
    return UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player")
  end)
  if ok and player then return "target" end
  return "player"
end

---------------------------------------------------------------------------------------------------
-- 3D models
---------------------------------------------------------------------------------------------------

-- A stage using the game's dressing room scene, or a plain one if that isn't available.
local function makeStage(parent)
  local stage = {}
  local ok, scene = pcall(CreateFrame, "ModelScene", nil, parent, "ModelSceneMixinTemplate")
  if ok and scene and scene.TransitionToModelSceneID then
    local okT = pcall(scene.TransitionToModelSceneID, scene, DRESSING_SCENE,
      CAMERA_TRANSITION_TYPE_IMMEDIATE or 1, CAMERA_MODIFICATION_TYPE_DISCARD or 1, true)
    local okA, actor = pcall(function() return scene:GetPlayerActor() end)
    if okT and okA and actor then
      stage.scene, stage.actor, stage.kind = scene, actor, "dressing room stage"
      return stage
    end
  end
  if ok and scene then scene:Hide() end
  local okP, plain = pcall(CreateFrame, "ModelScene", nil, parent)
  if not okP or not plain then return nil end
  local okA, actor = pcall(plain.CreateActor, plain)
  if not okA or not actor then return nil end
  pcall(plain.SetCameraPosition, plain, 4.5, 0, 1)
  pcall(plain.SetCameraOrientationByYawPitchRoll, plain, math.pi, 0, 0)
  pcall(plain.SetCameraNearClip, plain, 0.1)
  pcall(plain.SetCameraFarClip, plain, 100)
  stage.scene, stage.actor, stage.kind = plain, actor, "plain stage"
  return stage
end

-- Draws your own character as a race, then dresses it in the given items. This is how the Armory would
-- have to show someone who isn't near you.
local function drawRebuilt(key, stage, raceID, links, thisRun)
  if not stage then return note(key, "couldn't make a stage") end
  local actor = stage.actor
  pcall(actor.Show, actor)
  local ok, result = pcall(actor.SetModelByUnit, actor, "player", true, true, false, true, false, raceID)
  local first = ok and ("drawn: " .. show(result)) or ("error: " .. show(result))
  note(key, stage.kind .. ", " .. first .. ", dressing...")
  if not ok then return end
  local function dress(last)
    if thisRun ~= run then return end
    pcall(actor.Undress, actor)
    local tried, fine, codes = 0, 0, {}
    for _, link in ipairs(links) do
      local okT, r = pcall(actor.TryOn, actor, link)
      tried = tried + 1
      if okT and (r == nil or r == 0 or r == true) then fine = fine + 1 else codes[show(r)] = true end
    end
    if not last then return end
    local bad = {}
    for c in pairs(codes) do table.insert(bad, c) end
    local okL, loaded = pcall(actor.IsLoaded, actor)
    note(key, stage.kind .. ", " .. first .. ", loaded: " .. (okL and show(loaded) or "?")
      .. ", items on: " .. fine .. " of " .. tried .. (#bad > 0 and (" (replies: " .. table.concat(bad, ", ") .. ")") or ""))
  end
  -- Twice: the body and the items both take a moment to load.
  C_Timer.After(1.5, function() dress(false) end)
  C_Timer.After(4, function() dress(true) end)
end

---------------------------------------------------------------------------------------------------
-- What can be read
---------------------------------------------------------------------------------------------------

local function points(id)
  local ok, p, n = pcall(CWC.ReadTraitPoints, id)
  if ok and p then return table.concat(p, "/") .. " (" .. n .. " talents)" end
  return "couldn't be read"
end

local function testTalents()
  note("Talents in use", points())
  local S = C_SpecializationInfo or {}
  local okN, groups = try(S.GetNumSpecGroups or GetNumSpecGroups)
  local okA, active = try(S.GetActiveSpecGroup or GetActiveSpecGroup)
  note("Spec slots", "count " .. (okN and show(groups) or "?") .. ", using " .. (okA and show(active) or "?"))
  for i = 1, 2 do
    local ok, id = try(S.GetCombatConfigIDForSpecGroup, i)
    if ok and id then
      note("Spec " .. i, "set " .. show(id) .. ", " .. points(id))
    else
      note("Spec " .. i, ok and "no talent set" or show(id))
    end
  end
  local okC, ids = try(C_ClassTalents and C_ClassTalents.GetConfigIDsBySpecID)
  if okC and type(ids) == "table" then
    local parts = {}
    for _, id in ipairs(ids) do table.insert(parts, show(id) .. " = " .. points(id)) end
    note("Saved talent sets", #ids .. (#parts > 0 and (": " .. table.concat(parts, "; ")) or ""))
  else
    note("Saved talent sets", "none given")
  end
end

local function testEnchants(links)
  local enchanted, green = 0, 0
  for _, link in ipairs(links) do
    local enchant = string.match(link, "item:%d+:(%d+)")
    if enchant and tonumber(enchant) > 0 then enchanted = enchanted + 1 end
    local ok, q = pcall(C_Item.GetItemQualityByID, link)
    if ok and q == 2 then green = green + 1 end
  end
  return #links .. " items, " .. enchanted .. " enchanted, " .. green .. " green"
end

---------------------------------------------------------------------------------------------------
-- Running it
---------------------------------------------------------------------------------------------------

local function drawAll(links)
  run = run + 1
  local unit = subject()
  local thisRun = run
  preload(links)

  -- 1: straight from the game, which only works for you and people close by.
  local ok, err = pcall(function()
    frame.real:ClearModel()
    frame.real:SetUnit(unit)
  end)
  note("Model 1", ok and "asked for" or ("error: " .. show(err)))

  -- 2 and 3: rebuilt from a list of items, as the Armory would for anyone who isn't near you.
  local _, _, ownRace = UnitRace("player")
  frame.stage2 = frame.stage2 or makeStage(frame.box2)
  frame.stage3 = frame.stage3 or makeStage(frame.box3)
  for _, s in ipairs({ frame.stage2, frame.stage3 }) do
    s.scene:ClearAllPoints()
    s.scene:SetPoint("TOPLEFT", 4, -4)
    s.scene:SetPoint("BOTTOMRIGHT", -4, 4)
    s.scene:Show()
  end
  local race = RACES[raceIndex]
  drawRebuilt("Model 2", frame.stage2, ownRace, links, thisRun)
  drawRebuilt("Model 3 (" .. race[2] .. ")", frame.stage3, race[1], links, thisRun)
  frame.label3:SetText("3. Same gear on: " .. race[2])
end

local function runTest()
  results, order = {}, {}
  local unit = subject()
  local version, build, _, toc = GetBuildInfo()
  note("Game", show(version) .. " build " .. show(build) .. ", interface " .. show(toc) .. ", CWC " .. CWC.version)
  local race, _, raceID = UnitRace(unit)
  note("Testing", (unit == "player" and "you" or "your target") .. ", " .. show(race) .. " (race ID " .. show(raceID)
    .. "), sex " .. show(UnitSex(unit)) .. ". You: sex " .. show(UnitSex("player")))
  testTalents()

  local mine = gearOf("player")
  note("Your gear", testEnchants(mine))
  if unit == "player" then
    note("Inspecting", "target a nearby guild mate and click Run again")
    drawAll(mine)
    return
  end

  -- The target's gear arrives a moment after asking for it.
  note("Inspecting", "asked, waiting for the game")
  inspecting = nil
  local okI, can = try(CanInspect, "target")
  if okI and can then
    inspecting = UnitGUID("target")
    pcall(NotifyInspect, "target")
  else
    note("Inspecting", "the game won't let you inspect them (too far away?)")
  end
  drawAll(mine)
end

CWC.On("INSPECT_READY", function(guid)
  if not frame or not frame:IsShown() or not inspecting then return end
  local ok, same = pcall(function() return guid == inspecting and UnitGUID("target") == inspecting end)
  if not ok or not same then return end
  inspecting = nil
  C_Timer.After(0.5, function()
    if not frame:IsShown() then return end
    local links = gearOf("target")
    note("Inspecting", "their gear: " .. testEnchants(links))
    local id = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1
    note("Their talents", points(id))
    if #links > 0 then drawAll(links) end
  end)
end)

local function build()
  local f = T.Panel(UIParent, T.c.bg, T.c.line)
  frame = f
  f:SetSize(860, 720)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)

  local title = T.Text(f, "heading", 18, T.c.gold)
  title:SetPoint("TOPLEFT", 18, -16)
  title:SetText("Armory test")
  local hint = T.Text(f, "body", 13, T.c.muted)
  hint:SetPoint("TOPLEFT", 18, -42)
  hint:SetWidth(800)
  hint:SetWordWrap(true)
  hint:SetText("Wait about five seconds for the models to finish dressing, then take a screenshot of this whole window.")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function() f:Hide() end)

  local function box(i, text)
    local b = T.Panel(f, T.c.panel, T.c.line)
    b:SetSize(266, 270)
    b:SetPoint("TOPLEFT", 18 + (i - 1) * 279, -90)
    local l = T.Text(f, "bold", 12, T.c.cream)
    l:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 5)
    l:SetText(text)
    return b, l
  end
  f.box1 = box(1, "1. Real look (you or your target)")
  f.box2 = box(2, "2. Rebuilt from their gear, your race")
  f.box3, f.label3 = box(3, "3. Same gear on another race")
  f.real = CreateFrame("DressUpModel", nil, f.box1)
  f.real:SetPoint("TOPLEFT", 4, -4)
  f.real:SetPoint("BOTTOMRIGHT", -4, 4)

  local out = T.Panel(f, T.c.input, T.c.line)
  out:SetPoint("TOPLEFT", 18, -370)
  out:SetPoint("BOTTOMRIGHT", -18, 56)
  f.text = T.Text(out, "body", 12, T.c.cream)
  f.text:SetPoint("TOPLEFT", 12, -10)
  f.text:SetWidth(800)
  f.text:SetJustifyH("LEFT")
  f.text:SetWordWrap(true)

  local again = T.Button(f, "Run again", 120, runTest)
  again:SetPoint("BOTTOMLEFT", 18, 16)
  local nextRace = T.Button(f, "Next race", 120, function()
    raceIndex = raceIndex % #RACES + 1
    runTest()
  end)
  nextRace:SetPoint("LEFT", again, "RIGHT", 10, 0)
end

function CWC.ShowArmoryTest()
  if CWC.GuildState and CWC.GuildState() ~= "member" then return end
  if not frame then build() end
  frame:Show()
  frame:Raise()
  runTest()
end
