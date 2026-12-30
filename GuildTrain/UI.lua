-- The train widget: click to send, hover for the list, switch for availability.
local ADDON, ns = ...

local ICON = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Train"
local MAX_NAMES = 15
local DEFAULT_POSITION = { "CENTER", "CENTER", 0, -160 }

local widget, icon, count, cooldown, seconds, switch, switchText
local shownCooldownEnd, dragging

local function ValidPosition(p)
  return type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string"
    and type(p[3]) == "number" and type(p[4]) == "number"
end

local function SavePosition()
  local point, _, relativePoint, x, y = widget:GetPoint(1)
  ns.db.position = { point, relativePoint, x, y }
end

-- Applies size, position and visibility from the settings.
function ns.ApplyLayout()
  local p = ValidPosition(ns.db.position) and ns.db.position or DEFAULT_POSITION
  widget:SetSize(ns.db.size, ns.db.size)
  widget:ClearAllPoints()
  widget:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  widget:SetShown(not ns.db.hidden)
end

local function ShowTooltip()
  local kind, left = ns.State()
  local ready, resting = ns.TrainablePeers()
  GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
  GameTooltip:AddLine("Guild Train")
  GameTooltip:AddLine(ns.StateText(kind, left), 1, 1, 1, true)

  if #ready + #resting > 0 then
    GameTooltip:AddLine(" ")
    table.sort(ready)
    table.sort(resting)
    local shown = 0
    for _, name in ipairs(ready) do
      if shown < MAX_NAMES then GameTooltip:AddLine(name, 0.25, 1, 0.25) end
      shown = shown + 1
    end
    for _, name in ipairs(resting) do
      if shown < MAX_NAMES then GameTooltip:AddLine(name .. " (trained recently)", 0.6, 0.6, 0.6) end
      shown = shown + 1
    end
    if shown > MAX_NAMES then GameTooltip:AddLine("and " .. (shown - MAX_NAMES) .. " more", 0.6, 0.6, 0.6) end
  end

  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Click: train a random guildmate", 1, 0.82, 0)
  GameTooltip:AddLine("Right-click: switch your availability", 1, 0.82, 0)
  if not ns.db.locked then GameTooltip:AddLine("Drag: move", 1, 0.82, 0) end
  GameTooltip:Show()
end

function ns.Refresh()
  if not widget or ns.db.hidden then return end
  local kind, left = ns.State()
  local ready = ns.TrainablePeers()

  local gray = kind ~= "ready" and kind ~= "cooldown" and kind ~= "waiting"
  local shade = gray and 0.72 or 1
  icon:SetDesaturated(gray)
  icon:SetVertexColor(shade, shade, shade)
  count:SetText(#ready > 0 and #ready or "")

  if kind == "cooldown" then
    seconds:SetText(left)
    local ends = ns.char.lastSent + ns.SEND_COOLDOWN
    if shownCooldownEnd ~= ends then
      shownCooldownEnd = ends
      cooldown:SetCooldown(GetTime() + left - ns.SEND_COOLDOWN, ns.SEND_COOLDOWN)
    end
  elseif shownCooldownEnd then
    shownCooldownEnd = nil
    seconds:SetText("")
    cooldown:Clear()
  end

  if ns.char.available then
    switchText:SetText("Available")
    switchText:SetTextColor(0.25, 1, 0.25)
  else
    switchText:SetText("Not available")
    switchText:SetTextColor(1, 0.5, 0.25)
  end

  if GameTooltip:IsOwned(widget) then ShowTooltip() end
end

local function StopDragging()
  if not dragging then return end
  dragging = false
  widget:StopMovingOrSizing()
  SavePosition()
end

-- State changes refresh the widget at once. The ticker covers what changes with
-- time: twice a second for the countdown, otherwise every two seconds.
local ticks = 0
local function OnTick()
  ticks = ticks + 1
  if shownCooldownEnd or ticks % 4 == 0 then ns.Refresh() end
end

local function ToggleAvailable()
  ns.SetAvailable(not ns.char.available)
end

function ns.CreateWidget()
  widget = CreateFrame("Button", nil, UIParent)
  widget:SetMovable(true)
  widget:SetClampedToScreen(true)
  widget:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  widget:RegisterForDrag("LeftButton")

  icon = widget:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  icon:SetTexture(ICON)

  cooldown = CreateFrame("Cooldown", nil, widget, "CooldownFrameTemplate")
  cooldown:SetAllPoints()
  cooldown:SetSwipeTexture(ICON, 0, 0, 0, 0.7) -- shade the train, not a square
  cooldown:SetDrawEdge(false)
  cooldown:SetDrawBling(false)
  cooldown:SetHideCountdownNumbers(true) -- the widget draws its own

  local text = CreateFrame("Frame", nil, widget) -- keeps text above the shading
  text:SetAllPoints()
  text:SetFrameLevel(cooldown:GetFrameLevel() + 1)
  count = text:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
  count:SetPoint("BOTTOMRIGHT", 2, 0)
  seconds = text:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
  seconds:SetPoint("CENTER")

  switch = CreateFrame("Button", nil, widget)
  switch:SetPoint("TOP", widget, "BOTTOM", 0, -2)
  switch:SetSize(90, 16)
  switchText = switch:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  switchText:SetPoint("CENTER")
  switch:SetScript("OnClick", ToggleAvailable)

  widget:SetScript("OnClick", function(_, button)
    if button == "RightButton" then ToggleAvailable() else ns.Train() end
  end)
  widget:SetScript("OnDragStart", function()
    if ns.db.locked then return end
    GameTooltip:Hide()
    dragging = true
    widget:StartMoving()
  end)
  widget:SetScript("OnDragStop", StopDragging)
  widget:SetScript("OnHide", StopDragging)
  widget:SetScript("OnEnter", ShowTooltip)
  widget:SetScript("OnLeave", function() GameTooltip:Hide() end)

  ns.ApplyLayout()
  ns.Refresh()
  C_Timer.NewTicker(0.5, OnTick)
end
