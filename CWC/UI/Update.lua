local ADDON, CWC = ...

-- Update notices. WoW addons cannot reach the internet, so the newest version comes from guild mates
-- (see Core\Sync.lua). Once any guild mate runs a newer CWC, this copy says so in chat and in the CWC
-- window. There is no popup: the dialog below only opens when the player asks for it.

local URL = "https://copingwithcaffeine.com/CWC-Addon"
local CURSEFORGE = "https://www.curseforge.com/wow/addons/cwc-coping-with-caffeine"
local GOLD = "|cffffd27a"
local warned = {}

CWC.downloadURL = URL
CWC.curseforgeURL = CURSEFORGE

-- Returns the newer version seen in the guild, or nil when this copy is up to date.
function CWC.UpdateAvailable()
  local latest = CWC_Account and CWC_Account.latestVersion
  if not latest or not latest.version then return nil end
  if CWC.CompareVersions(latest.version, CWC.version) <= 0 then
    CWC_Account.latestVersion = nil -- this copy has caught up
    return nil
  end
  return latest.version
end

-- Opens only when asked for (the window's banner, Settings or /cwc update). Uses CWC's own dialog
-- (UI\Dialog.lua), not the game's StaticPopup, which addons can taint.
function CWC.ShowUpdatePopup()
  local v = CWC.UpdateAvailable()
  if v then
    CWC.ShowDialog({
      title = "Update CWC",
      text = "Version " .. v .. " is available. You have " .. CWC.version .. ".\n\n"
        .. "If you installed CWC with CurseForge, update it in the CurseForge app, then restart the game.\n\n"
        .. "If you installed it manually, copy the link below (Ctrl+C), download the update and replace your Interface\\AddOns\\CWC folder.",
      editText = URL,
    })
  else
    CWC.ShowDialog({
      title = "CWC download page",
      text = "You're on the newest version CWC has seen in the guild (" .. CWC.version .. ").\n\n"
        .. "Copy the link below (Ctrl+C) to share it with a guild mate. The page has the CurseForge link and the manual download.",
      editText = URL,
    })
  end
end

local function chatNotice(v)
  CWC.Print(GOLD .. "CWC " .. v .. " is available (you have " .. CWC.version .. "). Update it in the CurseForge app, or type /cwc update for other ways.|r")
end

-- While this copy is out of date, the chat notice comes back every so often (never in combat).
local REMIND_EVERY = 30 * 60
local function remind()
  if CWC.GuildState and CWC.GuildState() ~= "member" then return end
  if InCombatLockdown and InCombatLockdown() then return end
  local v = CWC.UpdateAvailable()
  if v then chatNotice(v) end
end

-- Says once per session in chat that a newer version is out, and keeps the window and sidebar current.
function CWC.CheckForUpdate()
  if CWC.GuildState and CWC.GuildState() == "outsider" then return end
  local v = CWC.UpdateAvailable()
  if CWC.RefreshUpdateBanner then pcall(CWC.RefreshUpdateBanner) end
  if CWC.RefreshSidebar then pcall(CWC.RefreshSidebar) end
  if not v or warned[v] then return end
  warned[v] = true
  chatNotice(v)
end

-- At login, mention any newer version seen in an earlier session, even if nobody else is online.
CWC.On("PLAYER_LOGIN", function()
  C_Timer.After(12, function() CWC.CheckForUpdate() end)
  C_Timer.NewTicker(REMIND_EVERY, remind)
end)
