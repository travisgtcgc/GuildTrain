-- The settings page, and the entry in the minimap's AddOns menu.
local _, ns = ...

local category

-- Settings on the page read and write the saved settings directly.
local function Proxy(key, name, default, get, set)
  return Settings.RegisterProxySetting(category, "GUILDTRAIN_" .. key, type(default), name, default, get, set)
end

local function Checkbox(key, name, tooltip, default, get, set)
  Settings.CreateCheckbox(category, Proxy(key, name, default, get, set), tooltip)
end

local function Slider(key, name, tooltip, default, low, high, step, unit, get, set)
  local options = Settings.CreateSliderOptions(low, high, step)
  options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
    return math.floor(value + 0.5) .. unit
  end)
  Settings.CreateSlider(category, Proxy(key, name, default, get, set), options, tooltip)
end

function ns.CreateOptions()
  category = Settings.RegisterVerticalLayoutCategory("Guild Train")

  Checkbox("available", "Available to be trained",
    "Let guildmates make this character do /train. Each character has its own choice.", false,
    function() return ns.char.available end, ns.SetAvailable)
  Checkbox("shown", "Show the train", "Show the train on your screen.", true,
    function() return not ns.db.hidden end, function(value) ns.SetHidden(not value) end)
  Checkbox("locked", "Lock the train in place", "Stop the train from being dragged.", ns.DEFAULTS.locked,
    function() return ns.db.locked end, function(value) ns.db.locked = value end)
  Checkbox("sound", "Play the train sound", "Hear the voice of the character you trained.", ns.DEFAULTS.sound,
    function() return ns.db.sound end, function(value) ns.db.sound = value end)
  Slider("size", "Train size", "How big the train is on your screen.", ns.DEFAULTS.size, 32, 128, 8, "",
    function() return ns.db.size end, ns.SetSize)
  Slider("trainedCooldown", "Time between times you are trained",
    "Seconds before someone can train you again. For up to 3600 seconds, use /gtrain set trained.",
    ns.DEFAULTS.trainedCooldown, 10, 600, 10, " s",
    function() return ns.db.trainedCooldown end,
    function(value) ns.db.trainedCooldown = math.floor(value + 0.5) end)

  Settings.RegisterAddOnCategory(category)
end

function ns.OpenSettings()
  if InCombatLockdown() then return ns.Say("the settings page cannot open during combat.") end
  Settings.OpenToCategory(category:GetID())
end

-- The game looks these up by name (see the .toc file), so they must be global.
function GuildTrain_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then ns.OpenSettings() else ns.SetHidden(not ns.db.hidden) end
end

function GuildTrain_OnAddonCompartmentEnter(_, menuButton)
  GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
  GameTooltip:AddLine("Guild Train")
  GameTooltip:AddLine("Click: show or hide the train", 1, 1, 1)
  GameTooltip:AddLine("Right-click: settings", 1, 1, 1)
  GameTooltip:Show()
end

function GuildTrain_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end
