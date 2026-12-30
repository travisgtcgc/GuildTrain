-- Hidden messages, and who is available.
-- 1:Q                            guild    who is available?
-- 1:S:1 / 1:S:0                  either   I am / am not available
-- 1:T:<id>:<full name>           guild    train this person
-- 1:A:<id>:<race>:<sex>:<secs>   whisper  done, and my cooldown in seconds
-- 1:N:<id>:<reason>:<secs>       whisper  could not, and seconds left (or 0)
local _, ns = ...

local PREFIX = "GuildTrain"
local VERSION = "1"
local RETRY_DELAY, MAX_RETRIES = 3, 5
local ONLINE_GRACE = 60 -- trust a fresh message over an older guild roster

local peers = {} -- name -> { heard = time, viaGuild = bool }
local nextReply = {} -- name -> earliest time to answer their next question
local QUESTION_GAP = 5

function ns.RegisterPrefix()
  local result = C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  if result ~= 0 and result ~= 1 then
    ns.Say("the game refused the message prefix (code " .. tostring(result) .. "). Trains will not work.")
  end
end

-- Returns true when the game accepted the message.
function ns.Send(text, channel, target)
  if C_ChatInfo.InChatMessagingLockdown() then return false end
  local result = C_ChatInfo.SendAddonMessage(PREFIX, VERSION .. ":" .. text, channel, target)
  ns.Debug(("sent %s to %s (code %s)"):format(text, target or channel, tostring(result)))
  return result == 0
end

-- `build` runs again on each try, so a retry never sends an outdated state.
local function SendWithRetry(build, tries)
  if not IsInGuild() then return end
  if ns.Send(build(), "GUILD") or tries >= MAX_RETRIES then return end
  C_Timer.After(RETRY_DELAY, function() SendWithRetry(build, tries + 1) end)
end

local function MyState()
  return ns.char.available and "S:1" or "S:0"
end

function ns.Announce() SendWithRetry(MyState, 0) end
function ns.AskWhoIsAvailable() SendWithRetry(function() return "Q" end, 0) end

function ns.ForgetPeers() wipe(peers) end
function ns.ForgetPeer(name) peers[name] = nil end

local function IsOnlineGuildmate(name, peer)
  local online = ns.roster[name]
  if online then return true end
  -- A whisper proves nothing about guild membership. A guild message does.
  if online == nil and not peer.viaGuild then return false end
  return GetTime() - peer.heard < ONLINE_GRACE
end

function ns.PrunePeers()
  for name, peer in pairs(peers) do
    local fresh = GetTime() - peer.heard < ONLINE_GRACE
    if not fresh and not IsOnlineGuildmate(name, peer) then peers[name] = nil end
  end
end

function ns.AvailablePeers()
  local names = {}
  for name, peer in pairs(peers) do
    if IsOnlineGuildmate(name, peer) then names[#names + 1] = name end
  end
  return names
end

local function ReplyToQuestion(sender)
  if not ns.char.available or (nextReply[sender] or 0) > GetTime() then return end
  nextReply[sender] = GetTime() + QUESTION_GAP
  C_Timer.After(math.random() * 3, function() -- spread replies out
    if ns.char.available then ns.Send("S:1", "WHISPER", sender) end
  end)
end

local function OnState(sender, channel, state)
  if state == "1" then
    peers[sender] = { heard = GetTime(), viaGuild = channel == "GUILD" }
  elseif state == "0" then
    peers[sender] = nil
  end
  ns.Refresh()
end

function ns.OnAddonMessage(prefix, text, channel, sender)
  -- Message contents can be unreadable during lockdown.
  if not ns.db or C_ChatInfo.InChatMessagingLockdown() then return end
  if prefix ~= PREFIX or (channel ~= "GUILD" and channel ~= "WHISPER") then return end
  if sender == ns.MyName() then return end -- guild messages echo back

  local version, kind, a, b, c, d = strsplit(":", text)
  if version ~= VERSION then return end
  if ns.IsIgnored(sender) then return end
  ns.Debug(("got %s from %s"):format(text, sender))

  if kind == "S" then
    OnState(sender, channel, a)
  elseif kind == "Q" and channel == "GUILD" then
    ReplyToQuestion(sender)
  elseif a and #a <= 10 and a:find("^%d+$") then
    if kind == "T" and channel == "GUILD" then ns.OnTrainRequest(sender, a, b)
    elseif kind == "A" and channel == "WHISPER" then ns.OnTrained(sender, a, b, c, tonumber(d))
    elseif kind == "N" and channel == "WHISPER" then ns.OnDeclined(sender, a, b, tonumber(c))
    end
  end
end
