local ADDON, CWC = ...
local T = CWC.Theme

-- The guild page on the game's own character window: an extra icon under Statistics, and a page with the
-- guild's links, the Guild Master and Officers, and raid basics.
--
-- The game has no official way to add a tab there, and changing Blizzard's tab list could get things like
-- using a trinket from the character sheet blocked in combat. So nothing of Blizzard's is changed: CWC's
-- page sits over the window, and whatever Blizzard page is open stays open underneath, turned invisible
-- with SetAlpha until ours closes. If a patch moves things around, the icon simply doesn't appear.

local MEDIA = "Interface\\AddOns\\CWC\\media\\links\\"
local CIRCLE = "Interface\\AddOns\\CWC\\media\\art\\circle.tga"

local LINKS = {
  { name = "Discord", about = "Sign-ups, voice, loot info and a chat", url = "https://copingwithcaffeine.com/discord", icon = "discord" },
  { name = "Website", about = "All about the guild and how to join", url = "https://copingwithcaffeine.com/", icon = "website" },
  { name = "Raid Team & Recruitment", about = "Who's raiding and who we're looking for", url = "https://copingwithcaffeine.com/raids", icon = "raids" },
  { name = "Raid FAQ", about = "Gear, consumables, spots and loot", url = "https://copingwithcaffeine.com/raids#faq", icon = "faq" },
  { name = "Soft Reserves", about = "Reserve your item before the raid", url = "https://softres.it/", icon = "softres" },
  { name = "Warcraft Logs", about = "How our raids went, fight by fight", url = "https://forever.warcraftlogs.com/guild/id/837311", icon = "logs" },
}

local RAIDING = {
  { "When", "Wed and Sun, 8pm server time" },
  { "Sign up", "On Discord. First come, first served" },
  { "Loot", "Soft reserve, main spec, off spec" },
  { "Bring", "Basic consumables, no greens" },
  { "Voice", "Discord voice is a must" },
}

local ABOUT = "A laid-back guild for socials, raiders and brand new players alike. Never raided before? Perfect, we're happy to teach."

local tab, page, under, popup, area
local ui = { links = {}, staff = {}, facts = {} }
local faded = {} -- Blizzard pieces made invisible while our page is open, with their old alpha

-- Uses the game's fonts, so the page matches the rest of the character window.
local function text(parent, font, r, g, b)
  local fs = parent:CreateFontString(nil, "ARTWORK", font)
  fs:SetJustifyH("LEFT")
  if r then fs:SetTextColor(r, g, b) end
  return fs
end

local function hasAtlas(name)
  return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) or nil
end

-- The brown plaque Blizzard uses for "General" on the character sheet. Drawn in three pieces, so its ends
-- keep their shape at any width.
local function plaque(parent, label)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(30)
  local info = hasAtlas("UI-Character-Info-Title")
  local file = info and (info.file or info.filename)
  if file and info.width and info.width > 0 and info.leftTexCoord then
    local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local cap = 30
    local cut = (r - l) * cap / info.width
    local function piece(x0, x1)
      local tex = f:CreateTexture(nil, "BACKGROUND")
      tex:SetTexture(file)
      tex:SetTexCoord(x0, x1, t, b)
      return tex
    end
    local left, right, mid = piece(l, l + cut), piece(r - cut, r), piece(l + cut, r - cut)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(cap)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(cap)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
    mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
  else
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.2, 0.13, 0.08, 1)
  end
  f.label = text(f, "GameFontHighlight")
  f.label:SetPoint("CENTER", 0, 1)
  f.label:SetText(label)
  return f
end

local function rowFrame(kind, parent, border)
  local f = CreateFrame(kind, nil, parent, "BackdropTemplate")
  T.SetBackdrop(f)
  f:SetBackdropColor(0.137, 0.102, 0.075, 0.9)
  f:SetBackdropBorderColor(0.247, 0.184, 0.102, border and 1 or 0)
  return f
end

local function redButton(parent, label, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 26)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

-- Link pop-up. Addons can't open a browser, so the address is shown highlighted, ready to copy.
local function buildPopup()
  popup = CreateFrame("Frame", nil, page)
  popup:SetPoint("TOPLEFT", 5, -24)
  popup:SetPoint("BOTTOMRIGHT", -8, 7)
  popup:SetFrameLevel(page:GetFrameLevel() + 40)
  popup:EnableMouse(true)
  popup:EnableMouseWheel(true)
  popup:SetScript("OnMouseWheel", function() end)
  popup:Hide()
  -- Darkens the page, leaving the round portrait clear.
  local d1 = popup:CreateTexture(nil, "BACKGROUND")
  d1:SetColorTexture(0, 0, 0, 0.72)
  d1:SetPoint("TOPLEFT", 54, 0)
  d1:SetPoint("BOTTOMRIGHT", popup, "TOPRIGHT", 0, -34)
  local d2 = popup:CreateTexture(nil, "BACKGROUND")
  d2:SetColorTexture(0, 0, 0, 0.72)
  d2:SetPoint("TOPLEFT", 0, -34)
  d2:SetPoint("BOTTOMRIGHT")

  local box = CreateFrame("Frame", nil, popup, "BackdropTemplate")
  T.SetBackdrop(box)
  box:SetBackdropColor(0.09, 0.066, 0.047, 1)
  box:SetBackdropBorderColor(0.54, 0.416, 0.227, 1)
  box:SetPoint("CENTER")
  box:SetSize(350, 146)
  popup.box = box

  popup.title = text(box, "GameFontNormalLarge")
  popup.title:SetPoint("TOP", 0, -14)
  popup.hint = text(box, "GameFontHighlightSmall")
  popup.hint:SetPoint("TOP", popup.title, "BOTTOM", 0, -8)
  popup.hint:SetText("Press Ctrl+C to copy, then paste it into your browser.")

  local eb = CreateFrame("EditBox", nil, box, "BackdropTemplate")
  T.SetBackdrop(eb)
  eb:SetBackdropColor(0.08, 0.17, 0.28, 1)
  eb:SetBackdropBorderColor(0.54, 0.416, 0.227, 1)
  eb:SetPoint("TOPLEFT", 14, -62)
  eb:SetPoint("TOPRIGHT", -14, -62)
  eb:SetHeight(28)
  eb:SetFontObject("GameFontHighlightSmall")
  eb:SetTextInsets(8, 8, 0, 0)
  eb:SetJustifyH("CENTER")
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(200)
  eb:SetScript("OnEscapePressed", function() popup:Hide() end)
  eb:SetScript("OnEnterPressed", function() popup:Hide() end)
  eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  eb:SetScript("OnMouseUp", function(self) self:HighlightText() end)
  -- Keeps the address intact if someone types into it; it's there to copy.
  eb:SetScript("OnTextChanged", function(self, user)
    if user and self.fixed then
      self:SetText(self.fixed)
      self:HighlightText()
    end
  end)
  popup.edit = eb

  local close = redButton(box, CLOSE or "Close", 100, function() popup:Hide() end)
  close:SetPoint("BOTTOM", 0, 14)
  popup:SetScript("OnHide", function() eb:ClearFocus() end)
end

local function showLink(link)
  if not popup then buildPopup() end
  popup.box:SetWidth(math.min(350, (page:GetWidth() or 398) - 40))
  popup.title:SetText(link.name)
  popup.edit.fixed = link.url
  popup.edit:SetText(link.url)
  popup:Show()
  popup.edit:SetFocus()
  popup.edit:HighlightText()
end

local function linkRow(parent, link)
  local b = rowFrame("Button", parent, true)
  b:SetHeight(49)
  local box = CreateFrame("Frame", nil, b, "BackdropTemplate")
  T.SetBackdrop(box)
  box:SetBackdropColor(0.047, 0.035, 0.027, 1)
  box:SetBackdropBorderColor(0.54, 0.416, 0.227, 1)
  box:SetSize(30, 30)
  box:SetPoint("LEFT", 9, 0)
  local icon = box:CreateTexture(nil, "ARTWORK")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER")
  icon:SetTexture(MEDIA .. link.icon .. ".tga")
  b.copy = text(b, "GameFontHighlightSmall", 0.85, 0.725, 0.54)
  b.copy:SetPoint("RIGHT", -10, 0)
  b.copy:SetText("Copy link")
  b.name = text(b, "GameFontNormal")
  b.name:SetPoint("BOTTOMLEFT", box, "RIGHT", 9, 1)
  b.name:SetText(link.name)
  b.about = text(b, "GameFontHighlightSmall")
  b.about:SetPoint("TOPLEFT", box, "RIGHT", 9, -3)
  b.about:SetText(link.about)
  b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(1, 0.82, 0, 1) end)
  b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0.247, 0.184, 0.102, 1) end)
  b:SetScript("OnClick", function() showLink(link) end)
  return b
end

local function staffRow(i)
  local f = ui.staff[i]
  if f then return f end
  f = rowFrame("Frame", area.child)
  f:SetHeight(33)
  f.dot = f:CreateTexture(nil, "ARTWORK")
  f.dot:SetSize(7, 7)
  f.dot:SetPoint("LEFT", 9, 0)
  f.dot:SetTexture(CIRCLE)
  f.status = text(f, "GameFontHighlightSmall")
  f.status:SetPoint("RIGHT", -9, 0)
  f.name = text(f, "GameFontHighlight")
  f.name:SetPoint("BOTTOMLEFT", f, "LEFT", 24, 0)
  f.name:SetPoint("RIGHT", f.status, "LEFT", -6, 0)
  f.name:SetWordWrap(false)
  f.rank = text(f, "GameFontHighlightSmall")
  f.rank:SetPoint("TOPLEFT", f, "LEFT", 24, -2)
  ui.staff[i] = f
  return f
end

-- The Guild Master and Officers, straight from the guild roster: Guild Master first, then whoever's online.
-- The guild bank is left out, and so are characters tagged as alts in CWC. When someone is online on an
-- alt, their main shows as online and says which character to whisper.
local function staffList()
  local mainOf, isAlt = {}, {}
  for _, rec in ipairs(CWC.AllRecords()) do
    local name = rec.name and string.lower(CWC.NormalizeName(rec.name) or "")
    if name and rec.isMain == false then
      isAlt[name] = true
      mainOf[name] = rec.mainOf and string.lower(CWC.NormalizeName(rec.mainOf) or "") or nil
    end
  end

  local found, listed, altOnline = {}, {}, {}
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
    local full, _, rankIndex, _, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
    local name = CWC.NormalizeName(full)
    if name then
      local key = string.lower(name)
      if online and mainOf[key] then altOnline[mainOf[key]] = name end
      if rankIndex and rankIndex <= 1 and not key:gsub("%s", ""):find("guildbank", 1, true) then
        table.insert(found, { name = name, key = key, rank = rankIndex, online = online and true or false, classFile = classFile })
        listed[key] = true
      end
    end
  end

  local list = {}
  for _, m in ipairs(found) do
    local main = mainOf[m.key]
    -- An alt stays only if its main isn't an Officer, as that Officer would otherwise be missing.
    if m.rank == 0 or not isAlt[m.key] or (main and not listed[main]) then
      if not m.online and altOnline[m.key] then
        m.online, m.alt = true, altOnline[m.key]
      end
      table.insert(list, m)
    end
  end
  table.sort(list, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.online ~= b.online then return a.online end
    return a.name < b.name
  end)
  return list
end

local function place(f, x, y, w)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", area.child, "TOPLEFT", x, -y)
  f:SetWidth(w)
  f:Show()
end

-- Two columns, as on the full-size window. When the player has folded the window's right side away, it
-- becomes one column that scrolls.
local function layout()
  if not page or not area then return end
  local full = page:GetWidth() or 0
  if full < 100 then return end
  local wide = full >= 560

  ui.open:SetShown(wide)
  ui.about:SetWidth(wide and (full - 140 - 150) or (full - 140 - 18))
  area:ClearAllPoints()
  area:SetPoint("TOPLEFT", page, "TOPLEFT", 24, wide and -114 or -122)
  area:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -8, 10)
  ui.rule:ClearAllPoints()
  ui.rule:SetPoint("BOTTOMLEFT", area, "TOPLEFT", 0, 6)
  ui.rule:SetPoint("BOTTOMRIGHT", area, "TOPRIGHT", -16, 6)

  local w = full - 24 - 8 - (T.SCROLLBAR_W + 6)
  local lw = wide and math.floor((w - 16) * 0.585) or w
  local rx = wide and (lw + 16) or 0
  local rw = w - rx

  local y = 0
  place(ui.linksHead, 0, y, lw)
  y = y + 36
  for _, r in ipairs(ui.links) do
    place(r, 0, y, lw)
    y = y + r:GetHeight() + 5
  end
  local leftH = y

  y = wide and 0 or (leftH + 8)
  place(ui.staffHead, rx, y, rw)
  y = y + 36
  for _, r in ipairs(ui.staff) do
    if r.used then
      place(r, rx, y, rw)
      y = y + r:GetHeight() + 3
    else
      r:Hide()
    end
  end
  if ui.noStaff.used then
    place(ui.noStaff, rx + 8, y + 4, rw - 16)
    y = y + 26
  else
    ui.noStaff:Hide()
  end

  y = y + 4
  place(ui.raidHead, rx, y, rw)
  y = y + 34
  for _, r in ipairs(ui.facts) do
    place(r, rx, y, rw)
    r.value:SetWidth(math.max(60, rw - 62 - 8))
    r:SetHeight(math.max(22, math.ceil(r.value:GetStringHeight() or 0) + 11))
    y = y + r:GetHeight() + 3
  end

  area.child:SetHeight(math.max(leftH, y))
  area.bar.Update()
end

local function refreshStaff()
  if not page then return end
  local list = staffList()
  for i, m in ipairs(list) do
    local r = staffRow(i)
    r.used = true
    r.name:SetText(m.name)
    r.name:SetTextColor(T.ClassColour(m.classFile))
    r.rank:SetText(m.alt and ("On " .. m.alt) or m.rank == 0 and "Guild Master, Raid Leader" or "Officer")
    local c = m.online and { 0.31, 0.82, 0.35 } or { 0.7, 0.675, 0.635 }
    r.status:SetText(m.online and "Online" or "Offline")
    r.status:SetTextColor(c[1], c[2], c[3])
    r.dot:SetVertexColor(c[1], c[2], c[3])
  end
  for i = #list + 1, #ui.staff do ui.staff[i].used = false end
  ui.noStaff.used = #list == 0
  layout()
end

local function buildPage()
  local cf = CharacterFrame

  -- Backdrop and portrait: above Blizzard's page, but below the window's metal border.
  under = CreateFrame("Frame", nil, cf)
  under:SetAllPoints(cf)
  under:Hide()
  local base = under:CreateTexture(nil, "BACKGROUND")
  base:SetPoint("TOPLEFT", 1, -20)
  base:SetPoint("BOTTOMRIGHT", -2, 2)
  base:SetColorTexture(0.035, 0.024, 0.018, 1)
  if hasAtlas("UI-Character-Info-General-BG") then
    local art = under:CreateTexture(nil, "BACKGROUND", nil, 1)
    art:SetAtlas("UI-Character-Info-General-BG")
    art:SetAllPoints(base)
  end
  local disc = under:CreateTexture(nil, "ARTWORK")
  disc:SetTexture(CIRCLE)
  disc:SetVertexColor(0.094, 0.067, 0.047, 1)
  disc:SetSize(57, 57)
  disc:SetPoint("CENTER", cf, "TOPLEFT", 25.5, -22)
  local face = under:CreateTexture(nil, "ARTWORK", nil, 1)
  face:SetTexture(CWC.logoPath)
  face:SetSize(44, 44)
  face:SetPoint("CENTER", disc, "CENTER", 0, 0)

  -- The page itself. It takes the mouse, so nothing hidden underneath can be clicked by accident.
  page = CreateFrame("Frame", nil, cf)
  page:SetAllPoints(cf)
  page:SetFrameStrata("HIGH")
  -- Some of Blizzard's lists sit in the same layer (up to level 520). Ours goes above them, so an
  -- invisible row can never take a click meant for our page.
  page:SetFrameLevel(600)
  page:Hide()
  local shield = CreateFrame("Frame", nil, page)
  shield:SetPoint("TOPLEFT", 0, -24)
  shield:SetPoint("BOTTOMRIGHT", 0, 0)
  shield:SetFrameLevel(page:GetFrameLevel())
  shield:EnableMouse(true)
  shield:EnableMouseWheel(true)
  shield:SetScript("OnMouseWheel", function() end)

  ui.title = text(page, "GameFontNormal")
  ui.title:SetPoint("TOP", page, "TOP", 16, -5)
  ui.title:SetText("Coping with Caffeine")

  local logo = page:CreateTexture(nil, "ARTWORK")
  logo:SetTexture(CWC.logoPath)
  logo:SetSize(66, 66)
  logo:SetPoint("TOPLEFT", 66, -32)
  ui.name = text(page, "GameFontNormalHuge")
  ui.name:SetPoint("TOPLEFT", 140, -36)
  ui.name:SetText("Coping with Caffeine")
  ui.about = text(page, "GameFontHighlightSmall")
  ui.about:SetPoint("TOPLEFT", ui.name, "BOTTOMLEFT", 0, -6)
  ui.about:SetWordWrap(true)
  ui.about:SetSpacing(2)
  ui.about:SetText(ABOUT)

  ui.open = redButton(page, "Open CWC", 100, function()
    CWC.CloseGuildPage()
    CWC.OpenWindow()
  end)
  ui.open:SetPoint("TOPRIGHT", -24, -54)

  ui.rule = T.Rule(page, 0.4)

  area = T.ScrollArea(page, 40)
  local child = area.child
  ui.linksHead = plaque(child, "Guild Links")
  for i, link in ipairs(LINKS) do ui.links[i] = linkRow(child, link) end
  ui.staffHead = plaque(child, "Who to Ask")
  ui.noStaff = text(child, "GameFontHighlightSmall")
  ui.noStaff:SetText("Loading the guild roster...")
  ui.raidHead = plaque(child, "Raiding")
  for i, fact in ipairs(RAIDING) do
    local f = rowFrame("Frame", child)
    f.key = text(f, "GameFontNormalSmall")
    f.key:SetPoint("TOPLEFT", 9, -5)
    f.key:SetText(fact[1])
    f.value = text(f, "GameFontHighlightSmall")
    f.value:SetPoint("TOPLEFT", 62, -5)
    f.value:SetWordWrap(true)
    f.value:SetText(fact[2])
    ui.facts[i] = f
  end

  page:SetScript("OnSizeChanged", layout)
  -- Also runs when the whole character window closes, so it always reopens on Blizzard's own page.
  page:SetScript("OnHide", function() CWC.CloseGuildPage() end)
end

local function fade(region)
  if type(region) ~= "table" or not region.SetAlpha or faded[region] then return end
  faded[region] = region:GetAlpha() or 1
  region:SetAlpha(0)
end

local function fadeBlizzard()
  local cf = CharacterFrame
  for _, name in ipairs(CHARACTERFRAME_SUBFRAMES or {}) do fade(_G[name]) end
  fade(cf.RightPaneHost)
  fade(cf.RightPaneToggleButton)
  for _, pane in ipairs(cf.SidePanes or {}) do fade(pane) end
  fade(cf.TitleContainer and cf.TitleContainer.TitleText or _G.CharacterFrameTitleText)
  -- The golden highlight belongs to our icon while our page is open.
  for _, t in ipairs(cf.ModeTabs.Tabs) do fade(t.SelectedTexture) end
end

local closing = false
function CWC.CloseGuildPage()
  if closing or not page then return end
  closing = true
  if popup then popup:Hide() end
  page:Hide()
  under:Hide()
  for region, alpha in pairs(faded) do region:SetAlpha(alpha) end
  wipe(faded)
  if tab then tab:SetChecked(false) end
  closing = false
end

local function openPage()
  if not page then buildPage() end
  if page:IsShown() then return end
  local cf = CharacterFrame
  if cf.NineSlice then
    under:SetFrameStrata(cf:GetFrameStrata())
    under:SetFrameLevel(math.max(1, cf.NineSlice:GetFrameLevel() - 1))
  end
  fadeBlizzard()
  under:Show()
  page:Show()
  tab:SetChecked(true)
  if CWC.RequestGuildRoster then CWC.RequestGuildRoster() end
  refreshStaff()
end

function CWC.OpenGuildPage()
  local ok, err = pcall(openPage)
  if not ok then
    CWC.CloseGuildPage()
    CWC.Print("|cffff5050The guild page couldn't open. Please send this to the Guild Master:|r " .. tostring(err))
  end
end

-- Sits under the last of Blizzard's icons that's showing.
local function placeTab()
  if not tab then return end
  local last
  for _, t in ipairs(CharacterFrame.ModeTabs.Tabs) do
    if t:IsShown() then last = t end
  end
  tab:ClearAllPoints()
  if last then
    tab:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -2)
  else
    tab:SetPoint("TOPLEFT", CharacterFrame.ModeTabs, "TOPLEFT")
  end
end

local function createTab()
  local cf = CharacterFrame
  if not (cf and cf.ModeTabs and cf.ModeTabs.Tabs and cf.ShowSubFrame and cf.OnModeTabClicked) then return end
  local t = CreateFrame("Frame", "CWCGuildTab", cf.ModeTabs, "LargeSideTabButtonTemplate")
  t.tooltipText = "Guild"
  t.Icon:SetTexture(CWC.logoPath)
  t:SetFillToInterior(true, 44)
  t:SetChecked(false)
  -- A dark backing, because the logo is see-through.
  local back = t:CreateTexture(nil, "BORDER")
  back:SetColorTexture(0.118, 0.086, 0.063, 1)
  back:SetSize(50, 50)
  back:SetPoint("CENTER", -3, 0)
  if t.Mask and back.AddMaskTexture then back:AddMaskTexture(t.Mask) end
  t:SetCustomOnMouseUpHandler(function(_, button, inside)
    if button == "LeftButton" and inside then CWC.OpenGuildPage() end
  end)
  tab = t

  -- These only listen for the player choosing one of Blizzard's own pages.
  hooksecurefunc(cf, "OnModeTabClicked", function() CWC.CloseGuildPage() end)
  hooksecurefunc(cf, "ShowSubFrame", function() CWC.CloseGuildPage() end)
  if cf.UpdateTabLayout then hooksecurefunc(cf, "UpdateTabLayout", placeTab) end
end

-- Shows or hides the icon: guild members only, and only if it's on in Settings.
function CWC.RefreshGuildTab()
  local want = CWC.IsGuildMember() and CWC_Account and CWC_Account.settings and CWC_Account.settings.showGuildTab ~= false
  if want and not tab then
    local ok = pcall(createTab)
    if not ok and tab then tab:Hide() end
  end
  if not tab then return end
  if want then
    placeTab()
    tab:Show()
  else
    CWC.CloseGuildPage()
    tab:Hide()
  end
end

CWC.On("GUILD_ROSTER_UPDATE", function()
  if page and page:IsShown() then refreshStaff() end
end)
