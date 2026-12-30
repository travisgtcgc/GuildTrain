-- Settings, names, guild roster, events and slash commands.
local ADDON, ns = ...

-- Seconds between trains you send. The same for everyone, so not a setting.
ns.SEND_COOLDOWN = 120

-- Personal settings. Each player changes their own with /gtrain set.
ns.DEFAULTS = {
  trainedCooldown = 60, -- seconds between times you can be trained
  sound = true,
  debug = false,
  size = 64,            -- widget size
  locked = false,
  hidden = false,
}
local DEFAULTS = ns.DEFAULTS
local MIN_COOLDOWN, MAX_COOLDOWN = 10, 3600
local MIN_SIZE, MAX_SIZE = 32, 128
local ROSTER_INTERVAL, ROSTER_MIN_GAP = 30, 15

local CHAR_DEFAULTS = {
  available = false, -- opt-in
  lastSent = 0,
  lastTrained = 0,
}

function ns.Say(text)
  print("|cffffd100Guild Train:|r " .. text)
end

function ns.Debug(text)
  if not (ns.db and ns.db.debug) then return end
  -- Doubling "|" stops text from other players acting as links or textures.
  print("|cff888888Guild Train debug: " .. text:gsub("|", "||") .. "|r")
end

local function ValidCooldown(value)
  return type(value) == "number" and value >= MIN_COOLDOWN and value <= MAX_COOLDOWN
end

local function ValidSize(value)
  return type(value) == "number" and value >= MIN_SIZE and value <= MAX_SIZE
end

local function FillDefaults(saved, defaults)
  if type(saved) ~= "table" then saved = {} end
  for key, value in pairs(defaults) do
    if type(saved[key]) ~= type(value) then saved[key] = value end
  end
  return saved
end

local function LoadSettings()
  GuildTrainDB = FillDefaults(GuildTrainDB, DEFAULTS)
  GuildTrainCharDB = FillDefaults(GuildTrainCharDB, CHAR_DEFAULTS)
  ns.db, ns.char = GuildTrainDB, GuildTrainCharDB
  ns.db.sendCooldown = nil -- was a setting before 0.4.0
  if not ValidCooldown(ns.db.trainedCooldown) then ns.db.trainedCooldown = DEFAULTS.trainedCooldown end
  if not ValidSize(ns.db.size) then ns.db.size = DEFAULTS.size end
end

-- Seconds left on a cooldown that started at the saved server time `last`.
function ns.CooldownLeft(last, length)
  local now = GetServerTime()
  if last > now + 60 then return 0 end -- a damaged save must not block forever
  local left = last + length - now
  if left <= 0 then return 0 end
  return math.min(left, length)
end

-- Forever characters have a first name and a surname. Message senders and the
-- guild roster both use "First Surname".
function ns.MyName()
  local first, surname = UnitName("player")
  if surname and surname ~= "" then return first .. " " .. surname end
  return first
end

-- Guild roster: name -> true when online in the game, false when not.
ns.roster = {}
local guids = {} -- name -> GUID, for the ignore list
local lastRosterRequest = -ROSTER_MIN_GAP

-- The game does not send a new roster by itself. Without asking, players who
-- log in after you would look offline.
local function RequestRoster()
  if not IsInGuild() or GetTime() - lastRosterRequest < ROSTER_MIN_GAP then return end
  lastRosterRequest = GetTime()
  C_GuildInfo.GuildRoster()
end

local function ReadRoster()
  wipe(ns.roster)
  wipe(guids)
  for i = 1, GetNumGuildMembers() do
    local name, _, _, _, _, _, _, _, isOnline, _, _, _, _, isMobile, _, _, guid = GetGuildRosterInfo(i)
    if name then
      ns.roster[name] = (isOnline and not isMobile) and true or false
      guids[name] = guid
    end
  end
  ns.PrunePeers()
  ns.Refresh()
end

function ns.IsIgnored(name)
  local guid = guids[name]
  return (guid and C_FriendList.IsIgnoredByGuid(guid)) or C_FriendList.IsIgnored(name) or false
end

function ns.SetHidden(hidden)
  ns.db.hidden = hidden
  ns.ApplyLayout()
  ns.Refresh()
  if hidden then ns.Say("hidden. Type /gtrain show, or use the AddOns button on the minimap, to bring the train back.") end
end

function ns.SetSize(size)
  ns.db.size = math.floor(size + 0.5)
  ns.ApplyLayout()
end

function ns.SetAvailable(available)
  ns.char.available = available
  ns.Say(available and "you are now |cff40ff40available|r to be trained."
    or "you are |cffff8040not available|r to be trained.")
  ns.Announce()
  ns.Refresh()
end

local function ShowHelp()
  ns.Say("commands:")
  print("  /gtrain go  - train a random available guildmate")
  print("  /gtrain on, /gtrain off  - let guildmates train you, or stop")
  print("  /gtrain who  - list who is available")
  print("  /gtrain settings  - open the settings page")
  print("  /gtrain status  - your settings and cooldowns")
  print("  /gtrain set trained 60  - seconds between times you can be trained")
  print("  /gtrain set sound on, /gtrain set sound off")
  print("  /gtrain show, /gtrain hide  - the train on your screen")
  print("  /gtrain lock, /gtrain unlock  - stop or allow dragging the train")
  print("  /gtrain set size 64  - size of the train, 32 to 128")
  print("  /gtrain reset  - restore the default settings and position")
end

local function ShowStatus()
  ns.Say("you are " .. (ns.char.available and "available" or "not available") .. ".")
  print(("  Sending: every %d s (%d s left)"):format(
    ns.SEND_COOLDOWN, ns.CooldownLeft(ns.char.lastSent, ns.SEND_COOLDOWN)))
  print(("  Being trained: every %d s (%d s left)"):format(
    ns.db.trainedCooldown, ns.CooldownLeft(ns.char.lastTrained, ns.db.trainedCooldown)))
  print("  Sound: " .. (ns.db.sound and "on" or "off"))
end

local function ShowWho()
  if not IsInGuild() then return ns.Say("you are not in a guild.") end
  local names = ns.AvailablePeers()
  if #names == 0 then return ns.Say("nobody else is available right now.") end
  table.sort(names)
  ns.Say(#names .. " available: " .. table.concat(names, ", "))
end

local function ChangeSetting(name, value)
  if name == "send" then
    return ns.Say(("the time between trains you send is %d seconds for everyone."):format(ns.SEND_COOLDOWN))
  end
  if name == "trained" then
    local seconds = tonumber(value)
    if not ValidCooldown(seconds) then
      return ns.Say(("give a number of seconds from %d to %d."):format(MIN_COOLDOWN, MAX_COOLDOWN))
    end
    ns.db.trainedCooldown = math.floor(seconds)
    return ns.Say(("you can now be trained every %d seconds."):format(ns.db.trainedCooldown))
  end
  if name == "size" then
    local size = tonumber(value)
    if not ValidSize(size) then
      return ns.Say(("give a size from %d to %d."):format(MIN_SIZE, MAX_SIZE))
    end
    ns.SetSize(size)
    return ns.Say("size is now " .. ns.db.size .. ".")
  end
  if name == "sound" and (value == "on" or value == "off") then
    ns.db.sound = value == "on"
    return ns.Say("sound is " .. value .. ".")
  end
  ns.Say("try /gtrain set trained 60, /gtrain set sound off or /gtrain set size 64.")
end

SLASH_GUILDTRAIN1 = "/gtrain"
SlashCmdList["GUILDTRAIN"] = function(input)
  if not ns.db then return end
  local command, name, value = strsplit(" ", strtrim(input):lower():gsub("%s+", " "), 3)
  if command == "go" then ns.Train()
  elseif command == "on" then ns.SetAvailable(true)
  elseif command == "off" then ns.SetAvailable(false)
  elseif command == "who" then ShowWho()
  elseif command == "status" then ShowStatus()
  elseif command == "set" then ChangeSetting(name, value)
  elseif command == "show" or command == "hide" then
    ns.SetHidden(command == "hide")
  elseif command == "lock" or command == "unlock" then
    ns.db.locked = command == "lock"
    ns.Say("the train is " .. command .. "ed.")
  elseif command == "reset" then
    for key, default in pairs(DEFAULTS) do ns.db[key] = default end
    ns.db.position = nil
    ns.ApplyLayout()
    ns.Refresh()
    ns.Say("settings restored to the defaults.")
  elseif command == "settings" then ns.OpenSettings()
  elseif command == "debug" then
    ns.db.debug = not ns.db.debug
    ns.Say("debug messages are " .. (ns.db.debug and "on" or "off") .. ".")
  else ShowHelp()
  end
end

local started = false -- true once the login announcement has gone out
local wasInGuild = false
local handlers = {}

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then return end
  LoadSettings()
  ns.RegisterPrefix()
  ns.CreateWidget()
  ns.CreateOptions()
  C_Timer.NewTicker(ROSTER_INTERVAL, RequestRoster)
end

-- Guild data is not ready the moment the loading screen ends.
function handlers.PLAYER_ENTERING_WORLD(isLogin, isReload)
  if not (isLogin or isReload) then return end
  C_Timer.After(4, function()
    started = true
    wasInGuild = IsInGuild()
    if not wasInGuild then return end
    RequestRoster()
    ns.Announce()
    ns.AskWhoIsAvailable()
  end)
end

function handlers.GUILD_ROSTER_UPDATE(canRequestRosterUpdate)
  if IsInGuild() then ReadRoster() end
  if canRequestRosterUpdate then RequestRoster() end
end

function handlers.PLAYER_GUILD_UPDATE()
  if not started then return end
  local inGuild = IsInGuild()
  if inGuild == wasInGuild then return end
  wasInGuild = inGuild
  wipe(ns.roster)
  ns.ForgetPeers()
  ns.Refresh()
  if inGuild then
    RequestRoster()
    ns.Announce()
    ns.AskWhoIsAvailable()
  end
end

function handlers.CHAT_MSG_ADDON(...)
  ns.OnAddonMessage(...)
end

local function OnRefused(addon, func)
  if addon ~= ADDON then return end
  ns.actionRefused = true
  ns.Debug("the game refused " .. tostring(func))
end
handlers.ADDON_ACTION_BLOCKED = OnRefused
handlers.ADDON_ACTION_FORBIDDEN = OnRefused

local frame = CreateFrame("Frame")
for event in pairs(handlers) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
