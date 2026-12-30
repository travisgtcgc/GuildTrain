-- Sending a train, and being trained.
local _, ns = ...

local REPLY_TIMEOUT = 3
local MAX_ATTEMPTS = 2
local FAILED_WAIT = 5 -- a failed attempt does not use up the send cooldown

-- Voice files already in the game. IDs from RoarForever (MIT).
-- [race] = { [2] = male, [3] = female }, matching UnitSex.
local VOICES = {
  Dwarf = { [2] = 539881, [3] = 539802 },
  Gnome = { [2] = 540275, [3] = 540271 },
  Human = { [2] = 540734, [3] = 540535 },
  NightElf = { [2] = 540947, [3] = 540870 },
  Orc = { [2] = 541239, [3] = 541157 },
  Tauren = { [2] = 542896, [3] = 542818 },
  Troll = { [2] = 543093, [3] = 543085 },
  Scourge = { [2] = 542600, [3] = 542526 },
  Skyborne = { [2] = 7744513, [3] = 7744921 },
}

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local request        -- { targets = { id -> name }, tried = { name -> true }, attempts, current }
local lastTarget     -- avoid the same person twice in a row
local retryAt = 0    -- earliest time to try again after a failure
local busyUntil = {} -- name -> when their own cooldown ends, as far as we know

local function SetBusy(name, seconds)
  if seconds and seconds > 0 then busyUntil[name] = GetTime() + math.min(seconds, 3600) end
end

-- Everyone available, split into those who can be trained now and those who
-- were trained recently.
function ns.TrainablePeers()
  local ready, resting = {}, {}
  for _, name in ipairs(ns.AvailablePeers()) do
    local list = (busyUntil[name] or 0) <= GetTime() and ready or resting
    list[#list + 1] = name
  end
  return ready, resting
end

local function PickTarget(tried)
  local pool = {}
  for _, name in ipairs((ns.TrainablePeers())) do
    if not tried[name] then pool[#pool + 1] = name end
  end
  if #pool > 1 then
    for i, name in ipairs(pool) do
      if name == lastTarget then table.remove(pool, i) break end
    end
  end
  if #pool > 0 then return pool[math.random(#pool)] end
end

local function Fail(text)
  request = nil
  retryAt = GetTime() + FAILED_WAIT
  ns.Say(text)
  ns.Refresh()
end

local function TryNext()
  local target = request.attempts < MAX_ATTEMPTS and PickTarget(request.tried)
  if not target then return Fail("nobody could be trained. Try again in a few seconds.") end

  local id = tostring(math.random(100000, 999999))
  request.attempts = request.attempts + 1
  request.tried[target] = true
  request.targets[id] = target
  request.current = id
  if not ns.Send("T:" .. id .. ":" .. target, "GUILD") then
    return Fail("the game would not send the message right now. Try again in a few seconds.")
  end
  C_Timer.After(REPLY_TIMEOUT, function()
    if request and request.current == id then
      ns.Debug(target .. " did not answer")
      TryNext()
    end
  end)
end

local STATE_TEXT = {
  ready = "Ready to send a train.",
  waiting = "Sending a train...",
  noguild = "You are not in a guild.",
  cooldown = "You can send another train in %d s.",
  retry = "Wait a few seconds before trying again.",
  lockdown = "The game does not allow addon messages here right now.",
  empty = "Nobody else is available right now.",
  resting = "Everyone available was trained recently.",
}

-- What pressing the train would do now, and seconds left for "cooldown".
function ns.State()
  if not IsInGuild() then return "noguild" end
  if request then return "waiting" end
  local left = ns.CooldownLeft(ns.char.lastSent, ns.SEND_COOLDOWN)
  if left > 0 then return "cooldown", left end
  if retryAt > GetTime() then return "retry" end
  if C_ChatInfo.InChatMessagingLockdown() then return "lockdown" end
  local ready, resting = ns.TrainablePeers()
  if #ready > 0 then return "ready" end
  return #resting > 0 and "resting" or "empty"
end

function ns.StateText(kind, left)
  return (STATE_TEXT[kind]:format(left or 0))
end

function ns.Train()
  local kind, left = ns.State()
  if kind == "waiting" then return end
  if kind ~= "ready" then return ns.Say(ns.StateText(kind, left)) end
  request = { targets = {}, tried = {}, attempts = 0 }
  TryNext()
  ns.Refresh()
end

function ns.OnTrained(sender, id, race, sex, cooldown)
  if not request or request.targets[id] ~= sender then return end
  request = nil
  lastTarget = sender
  ns.char.lastSent = GetServerTime()
  SetBusy(sender, cooldown)
  ns.Say("Choo choo! " .. sender .. " has been trained.")
  ns.Refresh()

  local voice = VOICES[race] and VOICES[race][tonumber(sex)]
  if ns.db.sound and voice then PlaySoundFile(voice, "Dialog") end
end

function ns.OnDeclined(sender, id, reason, seconds)
  if not request or request.targets[id] ~= sender then return end
  ns.Debug(sender .. " declined: " .. tostring(reason))
  if reason == "off" then ns.ForgetPeer(sender) end
  if reason == "cooldown" then SetBusy(sender, seconds) end
  if request.current == id then TryNext() end
end

---------------------------------------------------------------------------
-- Being trained
---------------------------------------------------------------------------
local DECLINE_GAP = 3   -- answer each player's refused requests at most this often
local nextDecline = {}  -- name -> earliest time for the next refusal

local function IsRestricted(kind)
  local id = Enum.AddOnRestrictionType and Enum.AddOnRestrictionType[kind]
  return id ~= nil and C_RestrictedActions.IsAddOnRestrictionActive(id)
end

-- Returns a reason when I cannot be trained right now, otherwise nil.
local function DeclineReason()
  if not ns.char.available then return "off" end
  local left = ns.CooldownLeft(ns.char.lastTrained, ns.db.trainedCooldown)
  if left > 0 then return "cooldown", left end
  local _, instanceType = IsInInstance()
  if instanceType == "pvp" or instanceType == "arena" then return "pvp" end
  if C_ChatInfo.InChatMessagingLockdown() then return "lockdown" end
  if IsRestricted("Chat") or IsRestricted("PvPMatch") then return "lockdown" end
  if InCombatLockdown() then return "combat" end
end

function ns.OnTrainRequest(sender, id, name)
  if name ~= ns.MyName() then return end

  local reason, seconds = DeclineReason()
  if not reason then
    ns.actionRefused = false
    -- The return value is false even when the emote plays, so it is ignored.
    C_ChatInfo.PerformEmote("TRAIN", "none", true)
    if ns.actionRefused then reason = "blocked" end
  end
  if reason then
    ns.Debug("declined a train from " .. sender .. ": " .. reason)
    if (nextDecline[sender] or 0) > GetTime() then return end
    nextDecline[sender] = GetTime() + DECLINE_GAP
    ns.Send(("N:%s:%s:%d"):format(id, reason, seconds or 0), "WHISPER", sender)
    return
  end

  ns.char.lastTrained = GetServerTime()
  ns.Say(sender .. " trained you!")
  local _, race = UnitRace("player")
  ns.Send(("A:%s:%s:%d:%d"):format(id, race, UnitSex("player"), ns.db.trainedCooldown), "WHISPER", sender)
end
