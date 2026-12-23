local ADDON, CWC = ...

local function sameName(a, b)
  return type(a) == "string" and type(b) == "string" and string.lower(strtrim(a)) == string.lower(strtrim(b))
end
CWC.SameName = sameName

-- The main character on this computer (this account), when exactly one is marked as main.
-- exclude leaves out a character, so an alt can never be its own main.
function CWC.AccountMain(exclude)
  local found
  for name, rec in pairs(CWC_Characters or {}) do
    if rec.isMain == true and not sameName(name, exclude) then
      if found then return nil end -- more than one main: let the player choose
      found = name
    end
  end
  return found
end

-- Alts on this account point at the account's main. Fixes alts saved as "Alt of" themselves, and alts
-- saved without a main, whenever the main is known.
function CWC.RepairAltLinks()
  local changed = false
  for name, rec in pairs(CWC_Characters or {}) do
    if rec.mainOf and sameName(rec.mainOf, name) then
      rec.mainOf = nil
      changed = true
    end
    if rec.isMain == false and not rec.mainOf then
      local main = CWC.AccountMain(name)
      if main then
        rec.mainOf = main
        changed = true
      end
    end
  end
  return changed
end

-- Every character must be tagged as a main or an alt. Until it is, the status step of setup opens at
-- login and whenever the CWC window is opened.
function CWC.NeedsTag()
  local rec = CWC_Characters and CWC_Characters[CWC.PlayerName() or ""]
  return rec ~= nil and rec.isMain == nil
end

function CWC.RequireTag()
  if CWC.GuildState and CWC.GuildState() ~= "member" then return false end
  if not CWC.NeedsTag() then return false end
  if CWCSetupFrame and CWCSetupFrame:IsShown() then return true end
  CWC.Print("|cffff5050Please tell CWC whether this character is your main or an alt. Guild mates rely on it to know who is who.|r")
  CWC.ShowSetup(CWC_Account.setupComplete and "tag" or "full")
  return true
end

CWC.On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  CWC.InitStore()
end)

CWC.On("PLAYER_LOGIN", function()
  CWC.CreateMinimapButton()
  local ok, err = pcall(CWC.ScanCharacter)
  if not ok then CWC.Print("Scan error: " .. tostring(err)) end
  pcall(CWC.RepairAltLinks)
  CWC.RefreshRoster()

  -- Open the wizard once the guild check has passed. Anyone outside the guild sees a message instead.
  local tries = 0
  local function maybeWizard()
    tries = tries + 1
    local st = CWC.GuildState and CWC.GuildState() or "member"
    if st == "checking" then
      if tries < 10 then C_Timer.After(2, maybeWizard) end
      return
    end
    CWC.MaybeShowSetup()
  end
  C_Timer.After(2, maybeWizard)
end)

-- Opens whichever part of setup this character still needs, if any. Members only.
function CWC.MaybeShowSetup()
  if CWC.GuildState and CWC.GuildState() ~= "member" then return end
  local rec = CWC_Characters[CWC.PlayerName()]
  if not CWC_Account.setupComplete then
    CWC.ShowSetup("full")
  elseif rec and rec.isMain == nil then
    CWC.RequireTag()
  elseif not CWC_Account.experience and not CWC_Account.experienceSkipped then
    -- Players who finished setup before 0.8.0 are asked for their experience once.
    CWC.ShowSetup("experience")
  end
end

-- Called by Core\Guild.lua when the player joins Coping with Caffeine mid-session (for example a recruit
-- who installed CWC before their invite). Does what a member's login would have done: scans the
-- character, tells online guild mates about it, asks them for a full catch-up and opens setup.
function CWC.OnJoinedGuild()
  pcall(CWC.ScanCharacter)
  if CWC.RefreshRoster then pcall(CWC.RefreshRoster) end
  if CWC.SendRecords then CWC.SendRecords() end
  if CWC.SendHello then CWC.SendHello(true) end
  CWC.Print("Welcome to Coping with Caffeine! CWC is now on.")
  C_Timer.After(3, CWC.MaybeShowSetup)
end

-- Re-scan when something changes, with a short debounce.
local pending = false
local function queueScan()
  if pending then return end
  pending = true
  C_Timer.After(1, function()
    pending = false
    CWC.ScanCharacter()
    CWC.RefreshRoster()
  end)
end
for _, ev in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_SPECIALIZATION_CHANGED", "SKILL_LINES_CHANGED", "PLAYER_GUILD_UPDATE",
  "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "TRAIT_TREE_CURRENCY_INFO_UPDATED" }) do
  CWC.On(ev, queueScan)
end

SLASH_CWC1 = "/cwc"
SlashCmdList["CWC"] = function(msg)
  msg = strtrim(string.lower(msg or ""))
  if msg == "" or msg == "roster" then
    CWC.ToggleRoster()
  elseif msg == "setup" then
    CWC.ShowSetup("full")
  elseif msg == "clearremote" then
    CWC.ClearRemote()
  elseif msg == "profs" then
    CWC.DumpSkills()
  elseif msg == "talents" then
    local points, count = CWC.ReadTraitPoints()
    local rec = CWC_Characters[CWC.PlayerName() or ""]
    CWC.Print("Talents: " .. (points and (table.concat(points, "/") .. " from " .. count .. " talents") or "couldn't be read")
      .. ". Spec: " .. tostring(rec and rec.spec or "none") .. ".")
  elseif msg == "minimap" then
    CWC.MinimapStatus()
  elseif msg == "minimap reset" then
    CWC.MinimapReset()
  elseif msg == "whatsnew" or msg == "news" then
    CWC.ShowWhatsNew()
  elseif msg == "sync" then
    CWC.PrintSyncStatus()
  elseif msg == "keytest" then
    CWC.keyPreview = not CWC.keyPreview
    CWC.RefreshRoster()
    if CWC.RefreshRaid then CWC.RefreshRaid() end
    CWC.Print(CWC.keyPreview
      and "UBRS key preview on. This character shows the key and your other characters show the faded one. Only you can see this. Type /cwc keytest again to turn it off."
      or "UBRS key preview off.")
  elseif msg == "armorytest" then
    CWC.ShowArmoryTest()
  elseif msg == "versions" then
    CWC.PrintGuildVersions()
  elseif msg == "update" then
    CWC.ShowUpdatePopup()
  elseif msg == "raceicon" then
    local atlas = CWC.Theme.GameRaceAtlas and CWC.Theme.GameRaceAtlas("High Order Skyborne")
    CWC.Print("Skyborne icon: " .. (atlas and ("the game's own (" .. atlas .. ")") or "CWC's bundled icon (the game's wasn't found)"))
  elseif msg == "scan" then
    CWC.ScanCharacter()
    CWC.RefreshRoster()
    CWC.Print("Character scanned.")
  else
    CWC.Print("Commands: /cwc (roster), /cwc setup, /cwc scan, /cwc versions, /cwc update, /cwc whatsnew")
  end
end
