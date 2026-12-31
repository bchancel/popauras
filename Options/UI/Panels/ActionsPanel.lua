local _, ns = ...
local Frames, Theme = ns.util.Frames, ns.util.Theme
local Copy = ns.util.Tables.DeepCopy
local Panel = {}
ns.panels.ActionsPanel = Panel

local function IsGlow(action)
  return action.type == "glow_unit_frame"
end

function Panel:Count(aura)
  local count = 0
  for _, action in ipairs(aura.actions or {}) do
    if IsGlow(action) then count = count + 1 end
  end
  return count
end

function Panel:Supports(aura)
  return aura and aura.kind ~= "group" and aura.kind ~= "dynamic_group"
    and aura.kind ~= "interrupt_tracker"
end

local function Label(parent, text, y, style)
  local label = Frames.CreateLabel(parent, text, "GameFontNormal")
  Theme.ApplyTypography(label, style or "control")
  Theme.SetText(label, style == "caption" and "textSecondary" or "text")
  label:SetPoint("TOPLEFT", 20, -y)
  label:SetJustifyH("LEFT")
  return label
end

local function Button(parent, text, x, y, width, fn)
  local button = Frames.CreateButton(parent, text, width, 28, fn)
  button:SetPoint("TOPLEFT", x, -y)
  return button
end

local function GlowIndices(actions)
  local indices = {}
  for i, action in ipairs(actions) do
    if IsGlow(action) then indices[#indices + 1] = i end
  end
  return indices
end

-- Only Save commits the draft. Keep unrelated action records and extra fields.
local function ReadFields(f)
  local action = f.draft[f.index]
  if not action then return true end
  local seconds = tonumber(f.duration:GetText())
  if not seconds or seconds < 0 or seconds ~= seconds or seconds == math.huge then
    f.error:SetText("Enter a duration of 0 or more seconds.")
    return false
  end
  local unit = (f.unit:GetText() or ""):match("^%s*(.-)%s*$")
  action.unit = unit ~= "" and unit or "%n"
  action.duration = seconds
  action.enabled = f.enabled:GetChecked() == true
  return true
end

local function ShowEvent(f, event)
  local ending = event == "on_deactivate"
  UIDropDownMenu_SetSelectedValue(f.event, event)
  UIDropDownMenu_SetText(f.event, ending and "On deactivation" or "On activation")
  f.hint:SetText(ending and "Deactivation currently clears the glow immediately."
    or "Set to 0 to glow until the aura deactivates.")
end

local function ShowRule(f, position)
  local indices = GlowIndices(f.draft)
  f.position = math.max(1, math.min(position, #indices))
  f.index = indices[f.position]
  local action = f.draft[f.index]
  f.error:SetText("")
  f.fields:SetShown(action ~= nil)
  f.empty:SetShown(not action)
  f.remove:SetShown(action ~= nil)
  f.previous:SetShown(f.position > 1)
  f.next:SetShown(f.position < #indices)
  f.number:SetText(action and ("Glow " .. f.position .. " of " .. #indices) or "No glows")
  if not action then return end
  f.enabled:SetChecked(action.enabled ~= false)
  f.unit:SetText(action.unit or "%n")
  f.duration:SetText(tostring(action.duration or 4))
  ShowEvent(f, action.event)
end

local function AddRule(f)
  if not ReadFields(f) then return end
  local action = Copy(ns.Defaults.baseAction)
  f.draft[#f.draft + 1] = action
  ShowRule(f, #f.draft)
end

local function Save(f)
  local aura = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
  if not aura or aura ~= f.aura or InCombatLockdown() or not ReadFields(f) then return end
  local edit = ns.ui.EditorTools:BeginEdit(aura)
  aura.actions = f.draft
  ns.ui.EditorTools:Record(edit)
  f:Hide()
  ns.Registry:MarkDirty()
  ns.TriggerBase:InvalidateProviderCaches("aura")
  ns.ActionEngine:CancelForAura(aura.id)
  ns.runtime:RefreshAura(aura.id)
  ns.ui.MainWindow:RefreshSelection()
end

function Panel:Create(parent)
  local f = CreateFrame("Frame", "PopAurasUnitGlowEditor", parent, "BackdropTemplate")
  self.frame = f
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(200)
  f:SetSize(530, 360)
  f:SetPoint("CENTER")
  f:EnableMouse(true)
  Theme.StyleSurface(f, "canvasAlt", "borderStrong")
  f.title = Label(f, "", 16, "panelTitle")
  f.title:SetWidth(490)
  f.title:SetWordWrap(false)
  f.number = Label(f, "", 62)
  f.previous = Button(f, "Previous", 140, 54, 84, function()
    if ReadFields(f) then ShowRule(f, f.position - 1) end
  end)
  f.next = Button(f, "Next", 230, 54, 72, function()
    if ReadFields(f) then ShowRule(f, f.position + 1) end
  end)
  f.remove = Button(f, "Remove", 316, 54, 88, function()
    table.remove(f.draft, f.index)
    ShowRule(f, f.position)
  end)
  Button(f, "+ Add glow", 410, 54, 100, function() AddRule(f) end)
  f.empty = Label(f, "Save to remove the glows, or add a new one.", 160)
  f.fields = CreateFrame("Frame", nil, f)
  f.fields:SetAllPoints()
  local fields = f.fields
  f.enabled = Frames.CreateCheckbox(fields, "Enabled")
  f.enabled:SetPoint("TOPLEFT", 16, -99)
  f.event = Frames.CreateDropdown(fields, 176, function(_, level)
    for _, event in ipairs({ "on_activate", "on_deactivate" }) do
      local info = UIDropDownMenu_CreateInfo()
      info.text = event == "on_activate" and "On activation" or "On deactivation"
      info.value = event
      info.func = function()
        if not f.aura or not f.index then return end
        f.draft[f.index].event = event
        ShowEvent(f, event)
      end
      UIDropDownMenu_AddButton(info, level)
    end
  end)
  f.event:SetPoint("TOPRIGHT", -6, -98)
  Label(fields, "Target name or token", 154)
  f.unit = Frames.CreateInput(fields, 206, 26)
  f.unit:SetPoint("TOPRIGHT", -20, -148)
  Label(fields, "%u = trigger unit     %n = name or sender     %s = status", 183, "caption")
  Label(fields, "Duration (seconds)", 222)
  f.duration = Frames.CreateInput(fields, 94, 26)
  f.duration:SetPoint("TOPRIGHT", -20, -215)
  f.hint = Label(fields, "", 253, "caption")
  f.error = Label(f, "", 282, "caption")
  Button(f, "Cancel", 304, 314, 96, function() f:Hide() end)
  f.save = Button(f, "Save", 410, 314, 100, function() Save(f) end)
  Frames.StylePrimaryButton(f.save)
  f:SetScript("OnHide", function()
    f.aura, f.draft, f.index = nil, nil, nil
    f.unit:ClearFocus()
    f.duration:ClearFocus()
  end)
end

function Panel:Open()
  local aura = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
  if not self:Supports(aura) or InCombatLockdown() then return end
  if not self.frame then self:Create(ns.ui.MainWindow.frame) end
  local f = self.frame
  f.aura, f.draft, f.index = aura, Copy(aura.actions or {}), nil
  f.title:SetText("Unit frame glow  /  " .. (aura.name or "Aura"))
  if self:Count(aura) == 0 then AddRule(f) else ShowRule(f, 1) end
  f:Show()
end
