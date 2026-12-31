local _, ns = ...

local Theme = ns.util.Theme

-- Single preview hosted by the Display panel. It is drawn ONLY from the selected aura's
-- saved display settings plus a sample countdown; it never reads live aura,
-- cooldown or Cooldown Manager state, so restricted (secret) values cannot
-- reach it. Click cycles through Active and Inactive so authors can
-- see each state without waiting for it in combat.
local HeaderPreview = {}
ns.ui.HeaderPreview = HeaderPreview

local STAGE_WIDTH, STAGE_HEIGHT = 260, 64
local SAMPLE_DURATION = 12
local SAMPLE_STACKS = "3"
local QUESTION_MARK_ICON = 134400
local STATES = { "active", "inactive" }
local STATE_LABELS = { active = "ACTIVE", inactive = "INACTIVE" }

local function ReadColor(color, r, g, b, a)
  if type(color) ~= "table" then
    return r, g, b, a
  end
  local function Channel(value, fallback)
    value = tonumber(value)
    if not value then return fallback end
    return math.max(0, math.min(1, value))
  end
  return Channel(color.r, r), Channel(color.g, g), Channel(color.b, b), Channel(color.a, a)
end

local function ApplyFont(fontString, size, scale)
  Theme.ApplyFontSize(fontString, math.max(8, (tonumber(size) or 12) * scale), "OUTLINE")
end

function HeaderPreview:GetTexture(aura)
  local Spells = ns.util.Spells
  if not Spells or not Spells.GetSpellTextureByOverride then
    return QUESTION_MARK_ICON
  end
  local display = aura.display or {}
  local texture = Spells:GetSpellTextureByOverride(display.iconOverrideId, display.iconOverrideName)
  local trigger = type(aura.triggers) == "table" and aura.triggers[1] or nil
  local spellId = trigger and tonumber(trigger.spellId) or nil
  if not texture and spellId and spellId > 0 then
    texture = Spells:GetSpellTextureByOverride(spellId)
  end
  return texture or QUESTION_MARK_ICON
end

function HeaderPreview:Create(parent)
  local frame = CreateFrame("Button", "PopAurasOptionsPreview", parent, "BackdropTemplate")
  frame:SetSize(STAGE_WIDTH, STAGE_HEIGHT)
  Theme.StyleSurface(frame, "canvasAlt", "border")
  frame:RegisterForClicks("LeftButtonUp")

  frame.label = frame:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.label, "micro")
  frame.label:SetPoint("TOPLEFT", 8, -5)
  frame.label:SetText("")
  Theme.SetText(frame.label, "textMuted")

  frame.stateText = frame:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.stateText, "micro")
  frame.stateText:SetPoint("TOPRIGHT", -8, -5)
  Theme.SetText(frame.stateText, "accentBright")

  frame.sample = CreateFrame("Frame", nil, frame)
  frame.sample:SetPoint("CENTER", 0, -5)
  frame.sample:SetSize(200, 20)
  frame.unit = frame.sample:CreateTexture(nil, "BACKGROUND")
  frame.unit:SetColorTexture(0.20, 0.29, 0.32, 1)
  frame.unit:SetAllPoints()
  frame.unit:Hide()

  frame.icon = frame.sample:CreateTexture(nil, "ARTWORK")
  frame.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  frame.bar = CreateFrame("StatusBar", nil, frame.sample)
  frame.bar:SetMinMaxValues(0, 1)
  frame.bar:SetValue(1)
  frame.barBackground = frame.bar:CreateTexture(nil, "BACKGROUND")
  frame.barBackground:SetAllPoints()
  frame.barBackground:SetTexture("Interface\\Buttons\\WHITE8x8")

  -- Text sits on its own frame above the bar so it always draws on top.
  frame.textLayer = CreateFrame("Frame", nil, frame.sample)
  frame.textLayer:SetAllPoints()
  frame.textLayer:SetFrameLevel(frame.bar:GetFrameLevel() + 3)
  frame.nameText = frame.textLayer:CreateFontString(nil, "OVERLAY")
  frame.timerText = frame.textLayer:CreateFontString(nil, "OVERLAY")
  frame.stacksText = frame.textLayer:CreateFontString(nil, "OVERLAY")
  frame.nameText:SetWordWrap(false)

  frame.message = frame:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.message, "bodySmall")
  frame.message:SetPoint("CENTER", 0, -5)
  frame.message:SetWidth(STAGE_WIDTH - 18)
  frame.message:SetWordWrap(false)
  Theme.SetText(frame.message, "textMuted")
  frame.message:Hide()

  frame:SetScript("OnClick", function()
    HeaderPreview:CycleState()
  end)
  frame:SetScript("OnEnter", function(selfFrame)
    Theme.SetBackdrop(selfFrame, "canvasAlt", "borderStrong")
    GameTooltip:SetOwner(selfFrame, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Preview")
    GameTooltip:AddLine("A sample built from this aura's display settings. It updates as you edit.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine("Click to switch between Active and Inactive.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function(selfFrame)
    Theme.SetBackdrop(selfFrame, "canvasAlt", "border")
    GameTooltip:Hide()
  end)

  self.state = "active"
  self.sampleClock = 0
  self.countdownClock = 0
  frame:SetScript("OnUpdate", function(_, elapsed)
    HeaderPreview:OnUpdate(tonumber(elapsed) or 0)
  end)

  self.frame = frame
  return frame
end

function HeaderPreview:SetAura(aura)
  local id = aura and aura.id
  if id ~= self.auraId then
    self.auraId, self.state = id, "active"
    self.sampleClock, self.countdownClock, self.lastTick = 0, 0, nil
  end
  self:Layout()
end

function HeaderPreview:CycleState()
  local nextIndex = 1
  for index, state in ipairs(STATES) do
    if state == self.state then
      nextIndex = (index % #STATES) + 1
      break
    end
  end
  self.state = STATES[nextIndex]
  self.sampleClock = 0
  self:Layout()
end

function HeaderPreview:OnUpdate(elapsed)
  -- The editor only opens out of combat, but it can stay open into a fight;
  -- the preview simply freezes until combat ends.
  if InCombatLockdown and InCombatLockdown() then
    return
  end
  if self.state ~= "active" or not self.frame.sample:IsShown() then return end
  self.countdownClock = self.countdownClock + elapsed
  if self.countdownClock < 0.05 then return end
  elapsed = self.countdownClock
  self.countdownClock = 0
  self.sampleClock = (self.sampleClock + elapsed) % SAMPLE_DURATION
  self:UpdateCountdown()
end

function HeaderPreview:UpdateCountdown()
  local frame = self.frame
  if not frame or not frame.sample:IsShown() then
    return
  end
  if self.state == "active" then
    local remaining = SAMPLE_DURATION - self.sampleClock
    if frame.bar:IsShown() then frame.bar:SetValue(remaining / SAMPLE_DURATION) end
    if not frame.timerText:IsShown() then return end
    local tick = remaining < 3 and math.floor(remaining * 10 + 0.5) or math.ceil(remaining) * 10
    if self.lastTick ~= tick or self.decimal ~= (remaining < 3) then
      self.lastTick, self.decimal = tick, remaining < 3
      frame.timerText:SetText(self.decimal and string.format("%.1f", remaining) or tostring(math.ceil(remaining)))
    end
  else
    self.lastTick = nil
    frame.bar:SetValue(0)
    frame.timerText:SetText("")
  end
end

function HeaderPreview:Layout(dragWidth, dragHeight)
  local frame = self.frame
  if not frame or not frame:IsShown() then
    return
  end
  local aura = self.auraId and ns.Registry:GetAura(self.auraId) or nil
  local kind = aura and aura.kind or nil
  local supported = kind == "bar" or kind == "icon"
  frame.label:SetText("")
  frame.stateText:SetText(supported and STATE_LABELS[self.state] or "")
  frame.sample:SetShown(supported)
  if not supported then
    local message = "Open Tools for a sample"
    if kind == "text" then
      message = (aura.text and aura.text.label or "%n"):gsub("%%n", function() return aura.name or "Sample" end)
      message = message:gsub("%%p", "8"):gsub("%%s", "3")
    elseif kind == "group" or kind == "dynamic_group" then
      message = ns.ui.EditorTools:Summary(aura)
    elseif kind == "interrupt_tracker" then
      message = "Rin  /  Interrupted  /  12 s"
    end
    frame.message:SetText(aura and message or "")
    Theme.SetText(frame.message, "textMuted")
    frame.message:Show()
    return
  end

  local display = aura.display or {}
  local width = math.max(1, dragWidth or tonumber(display.width) or 220)
  local height = math.max(1, dragHeight or tonumber(display.height) or 32)
  -- Small icons are shown up to 1.4x so the sample reads; large ones shrink to fit.
  local sizing = dragWidth ~= nil and dragHeight ~= nil
  if sizing then frame.label:SetText(string.format("%.0f x %.0f", width, height)) end
  local scale = math.min(1.4, (STAGE_WIDTH - 24) / width, (STAGE_HEIGHT - 22) / height)
  local sampleWidth = math.max(8, math.floor(width * scale + 0.5))
  local sampleHeight = math.max(8, math.floor(height * scale + 0.5))
  frame.sample:SetSize(sampleWidth, sampleHeight)

  frame.icon:SetTexture(self:GetTexture(aura))
  frame.icon:ClearAllPoints()
  frame.bar:ClearAllPoints()
  frame.nameText:ClearAllPoints()
  frame.timerText:ClearAllPoints()
  frame.stacksText:ClearAllPoints()

  local raidOnly = kind == "icon" and (display.icon == false or self.raid) and display.showOnRaidFrames == true
  frame.unit:SetShown(raidOnly)
  if raidOnly then
    if not sizing then frame.label:SetText("RAID FRAME") end
    frame.sample:SetSize(112, 30)
    local size = math.max(8, math.min(26, tonumber(display.raidFrameIconSize) or 18))
    local anchor = display.raidFrameAnchor or "BOTTOM"
    local x = math.max(-44, math.min(44, tonumber(display.raidFrameOffsetX) or 0))
    local y = math.max(-4, math.min(30 - size, tonumber(display.raidFrameOffsetY) or 11))
    if anchor == "RIGHT" or anchor == "TOPRIGHT" or anchor == "BOTTOMRIGHT" or anchor == "LEFT_OUTSIDE" then
      x = -x
    end
    if anchor:find("TOP", 1, true) then
      y = -y
    elseif not anchor:find("BOTTOM", 1, true) then
      y = math.min(y, (30 - size) / 2)
    end
    local point = anchor
    if anchor == "LEFT_OUTSIDE" then
      point, anchor = "RIGHT", "LEFT"
    elseif anchor == "RIGHT_OUTSIDE" then
      point, anchor = "LEFT", "RIGHT"
    end
    frame.icon:SetSize(size, size)
    frame.icon:SetPoint(point, frame.sample, anchor, x, y)
    frame.icon:Show()
    frame.bar:Hide()
    frame.timerText:SetPoint("CENTER", frame.icon)
    frame.stacksText:SetPoint("BOTTOMRIGHT", frame.icon)
  elseif kind == "icon" then
    frame.icon:SetAllPoints(frame.sample)
    frame.icon:SetShown(display.icon ~= false)
    frame.bar:Hide()
    frame.timerText:SetPoint("CENTER", frame.sample, "CENTER", 0, 0)
    frame.nameText:SetPoint("TOP", frame.sample, "BOTTOM", 0, -1)
    frame.nameText:SetWidth(math.max(40, sampleWidth + 40))
    frame.stacksText:SetPoint("BOTTOMRIGHT", frame.sample, "BOTTOMRIGHT", -1, 1)
  else
    local showIcon = display.icon == true
    frame.icon:SetShown(showIcon)
    if showIcon then
      frame.icon:SetPoint("TOPLEFT", frame.sample, "TOPLEFT", 0, 0)
      frame.icon:SetSize(sampleHeight, sampleHeight)
      frame.bar:SetPoint("TOPLEFT", frame.sample, "TOPLEFT", sampleHeight, 0)
    else
      frame.bar:SetPoint("TOPLEFT", frame.sample, "TOPLEFT", 0, 0)
    end
    frame.bar:SetPoint("BOTTOMRIGHT", frame.sample, "BOTTOMRIGHT", 0, 0)
    frame.bar:Show()
    frame.bar:SetOrientation(display.orientation == "VERTICAL" and "VERTICAL" or "HORIZONTAL")
    frame.bar:SetReverseFill(display.reverse == true)
    local Media = ns.util.Media
    frame.bar:SetStatusBarTexture(Media and Media.ResolveStatusBarTexture
      and Media:ResolveStatusBarTexture(display.barTexture) or "Interface\\Buttons\\WHITE8x8")
    frame.bar:SetStatusBarColor(ReadColor(display.color, 0.1, 0.6, 1, 1))
    local showBackground = display.showBackground == true
    frame.barBackground:SetShown(showBackground)
    if showBackground then
      frame.barBackground:SetVertexColor(ReadColor(display.backgroundColor, 0, 0, 0, 0.5))
    end
    frame.nameText:SetPoint("LEFT", frame.bar, "LEFT", 4, 0)
    frame.nameText:SetPoint("RIGHT", frame.timerText, "LEFT", -4, 0)
    frame.nameText:SetJustifyH("LEFT")
    frame.timerText:SetPoint("RIGHT", frame.bar, "RIGHT", -4, 0)
    frame.stacksText:SetPoint("BOTTOMRIGHT", frame.icon:IsShown() and frame.icon or frame.bar, "BOTTOMRIGHT", -1, 1)
  end

  local nameText = aura.text and aura.text.nameOverride
  if type(nameText) ~= "string" or nameText == "" then
    nameText = aura.name or ""
  end
  ApplyFont(frame.nameText, display.nameFontSize, scale)
  ApplyFont(frame.timerText, display.timerFontSize, scale)
  ApplyFont(frame.stacksText, display.stacksFontSize, scale)
  frame.nameText:SetTextColor(ReadColor(display.nameColor, 1, 1, 1, 1))
  frame.timerText:SetTextColor(ReadColor(display.timerColor, 1, 1, 1, 1))
  frame.stacksText:SetTextColor(ReadColor(display.stacksColor, 1, 1, 1, 1))
  frame.nameText:SetText(nameText)
  frame.stacksText:SetText(SAMPLE_STACKS)
  local showTimer = display.showTimer ~= false
  local showStacks = display.showStacks == true
  if raidOnly then
    showTimer = display.raidFrameShowDuration == true
    showStacks = display.raidFrameShowStacks == true
    ApplyFont(frame.timerText, 11, 1)
    ApplyFont(frame.stacksText, 9, 1)
  end
  frame.nameText:SetShown(not raidOnly and display.showName ~= false)
  frame.timerText:SetShown(showTimer and self.state == "active")
  frame.stacksText:SetShown(showStacks and self.state == "active")

  local inactive = self.state == "inactive"
  frame.sample:SetAlpha(inactive and 0.38 or 1)
  frame.icon:SetDesaturated(inactive)
  local empty = kind == "icon" and not raidOnly and display.icon == false
    and display.showName == false and not showTimer and not showStacks
  frame.message:SetShown(empty)
  if empty then
    frame.message:SetText("Screen display off")
    Theme.SetText(frame.message, "textMuted")
  end
  self:UpdateCountdown()
end
