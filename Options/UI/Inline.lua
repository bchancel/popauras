local _, ns = ...
local Frames, Theme = ns.util.Frames, ns.util.Theme
local Inline = {}
ns.ui.Inline = Inline

local function Label(parent, text, style)
  local label = Frames.CreateLabel(parent, text, "GameFontNormal")
  Theme.ApplyTypography(label, style or "control")
  Theme.SetText(label, "text")
  label:SetJustifyH("LEFT")
  return label
end

local function Heading(parent, title, top)
  local header = Frames.CreateSectionHeader(parent, title, 600)
  header:SetPoint("TOPLEFT", 0, -top)
  header:SetPoint("TOPRIGHT", 0, -top)
  Theme.SetText(header.title, "navigation")
  return header
end

-- A texture anchor lets existing controls keep their parent, scripts and tab order.
local function Band(parent, top, height, even)
  local band = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
  band:SetTexture("Interface\\Buttons\\WHITE8x8")
  Theme.SetTexture(band, even and "rowEven" or "rowOdd")
  band:SetPoint("TOPLEFT", 0, -top)
  band:SetPoint("TOPRIGHT", 0, -top)
  band:SetHeight(height)
  return band
end

local function Stage(parent, top, height)
  local stage = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  stage:SetPoint("TOPLEFT", 0, -top)
  stage:SetPoint("TOPRIGHT", 0, -top)
  stage:SetHeight(height)
  Theme.StyleSurface(stage, "canvasAlt", "border")
  return stage
end

function Inline:CreateDisplay(parent)
  local root = CreateFrame("Frame", nil, parent)
  root:SetPoint("TOPLEFT", 22, -2)
  root:SetPoint("TOPRIGHT", -22, -2)
  root:SetHeight(94)
  root.heading = Heading(root, "Preview", 0)
  root.heading:ClearAllPoints()
  root.heading:SetPoint("TOPLEFT")
  root.heading:SetPoint("TOPRIGHT", -124, 0)
  root.toggle = Frames.CreateEditorIcon(root, "collapse", "Collapse preview")
  root.toggle:SetPoint("TOPRIGHT")
  root.toggle:SetScript("OnClick", function()
    local window = ns.db.ui.window
    window.displayPreviewCollapsed = not window.displayPreviewCollapsed
    ns.panels.DisplayPanel:LayoutSections()
  end)
  root.arrange = Frames.CreateButton(root, "Arrange", 80, 26, function()
    ns.ui.ArrangeMode:Start()
  end)
  root.arrange:SetPoint("RIGHT", root.toggle, "LEFT", -6, 0)
  root.destination = Frames.CreateButton(root, "Raid frame", 98, 26, function()
    local preview = ns.ui.HeaderPreview
    preview.raid = not preview.raid
    root.destination:SetText(preview.raid and "Screen" or "Raid frame")
    preview:Layout()
  end)
  root.destination:SetPoint("RIGHT", root.arrange, "LEFT", -6, 0)
  Theme.StyleButton(root.destination, "ghost")
  Theme.StyleButton(root.arrange, "ghost")
  root.stage = ns.ui.HeaderPreview:Create(root)
  root.stage:SetPoint("TOPLEFT", 0, -30)
  root.stage:SetPoint("TOPRIGHT", 0, -30)
  root:Hide()
  return root
end

function Inline:UpdateDisplay(frame, aura)
  local root = frame.inlineDisplay
  local window = ns.db.ui.window
  if window.displayPreviewCollapsed == nil then
    window.displayPreviewCollapsed = window.previewMinimized == true
  end
  local collapsed = window.displayPreviewCollapsed == true
  root:Show()
  root:SetHeight(collapsed and 30 or 94)
  root.stage:SetShown(not collapsed)
  Frames.SetEditorGlyph(root.toggle, collapsed and "expand" or "collapse",
    collapsed and "Expand preview" or "Collapse preview")
  local both = not collapsed and aura.kind == "icon" and aura.display.icon ~= false
    and aura.display.showOnRaidFrames == true
  root.destination:SetShown(both)
  root.heading:SetPoint("TOPRIGHT", both and -228 or -124, 0)
  local preview = ns.ui.HeaderPreview
  if not both or preview.auraId ~= aura.id then preview.raid = false end
  root.destination:SetText(preview.raid and "Screen" or "Raid frame")
  if not collapsed then preview:SetAura(aura) end
end

function Inline:CreateLoad(parent)
  local root = CreateFrame("Frame", nil, parent)
  root:SetSize(700, 96)
  root.heading = Heading(root, "Load status", 0)
  local row = Band(root, 30, 66)
  local divider = root:CreateTexture(nil, "BORDER")
  divider:SetTexture("Interface\\Buttons\\WHITE8x8")
  divider:SetSize(1, 50)
  divider:SetPoint("CENTER", row, "CENTER")
  Theme.SetTexture(divider, "border")
  root.reason = Label(root, "")
  root.reason:SetPoint("LEFT", row, "LEFT", 14, 0)
  root.reason:SetWidth(320)
  root.reason:SetWordWrap(true)
  root.context = Label(root, "", "caption")
  root.context:SetPoint("LEFT", row, "CENTER", 14, 13)
  root.context:SetWidth(213)
  root.context:SetWordWrap(false)
  Theme.SetText(root.context, "textSecondary")
  root.jump = Frames.CreateButton(root, "Character", 100, 26, function()
    local frame = ns.panels.LoadPanel.frame
    local offset = frame.content:GetTop() - frame.classHeader:GetTop()
    frame.scroll:SetVerticalScroll(math.max(0, math.min(offset, frame.scroll:GetVerticalScrollRange())))
  end)
  root.jump:SetPoint("RIGHT", row, "RIGHT", -12, 15)
  root.group = Label(root, "", "caption")
  root.group:SetPoint("LEFT", row, "CENTER", 14, -15)
  root.group:SetWidth(213)
  root.group:SetWordWrap(false)
  root.open = Frames.CreateButton(root, "Open group", 100, 26, function()
    ns.ui.MainWindow:OpenParent()
  end)
  root.open:SetPoint("RIGHT", row, "RIGHT", -12, -15)
  return root
end

function Inline:UpdateLoad(frame, aura)
  local root = frame.diagnosis
  local parent = aura.parentId and ns.Registry:GetAura(aura.parentId)
  local reason = ns.ui.EditorTools:LoadReason(aura)
  root.heading.title:SetText(reason == "Loaded" and "LOAD STATUS" or "WHY THIS AURA IS UNLOADED")
  root.reason:SetText(reason)
  local class = UnitClass("player")
  if ns.SafeValues:IsSecret(class) then class = nil end
  local index = GetSpecialization and GetSpecialization()
  local spec
  if not ns.SafeValues:IsSecret(index) and index and index > 0 and GetSpecializationInfo then
    spec = select(2, GetSpecializationInfo(index))
    if ns.SafeValues:IsSecret(spec) then spec = nil end
  end
  root.context:SetText((class or "") .. "  /  " .. (spec or "No specialization"))
  root.group:SetText(parent and ("Group  /  " .. (parent.name or "Unnamed")) or "Group  /  Standalone")
  root.open:SetShown(parent ~= nil)
  root.jump:SetShown(aura.enabled ~= false)
end

-- Keep the original widgets and their callbacks. Restore their anchors before
-- switching to a trigger with its own dedicated form.
function Inline:RestoreTrigger(frame)
  if not frame.inlineRows then return end
  if frame.chatTest then frame.chatTest:Hide() end
  frame.inlineHeight = nil
  frame.resolvedLabel:SetWidth(0)
  frame.resolvedLabel:SetWordWrap(true)
  for _, item in ipairs(frame.inlineRows) do
    item:Hide()
    item.band:Hide()
    item.divider:Hide()
  end
  for widget, points in pairs(frame.inlinePoints) do
    widget:ClearAllPoints()
    for _, point in ipairs(points) do widget:SetPoint(unpack(point)) end
  end
  frame.inlinePoints = {}
  frame:SetHeight(1040)
end

local function Place(frame, widget, ...)
  local points = {}
  for i = 1, widget:GetNumPoints() do points[i] = { widget:GetPoint(i) } end
  frame.inlinePoints[widget] = points
  widget:ClearAllPoints()
  widget:SetPoint(...)
end

local function CreateTest(frame)
  local test = CreateFrame("Frame", nil, frame)
  test:SetHeight(206)
  Heading(test, "Try a sample", 0)
  local row = Band(test, 30, 54)
  local title = Label(test, "Sample text")
  title:SetPoint("LEFT", row, "LEFT", 14, 0)
  test.input = Frames.CreateInput(test, 260, 26)
  local stage = Stage(test, 84, 76)
  test.result = Label(stage, "", "panelTitle")
  test.result:SetPoint("CENTER", 0, -9)
  test.result:SetWidth(560)
  test.result:SetJustifyH("CENTER")
  test.result:SetWordWrap(false)
  test.status = Label(stage, "", "caption")
  test.status:SetPoint("TOP", 0, -8)
  Theme.SetText(test.status, "accentBright")
  local function Run()
    local trigger = test.trigger
    if not trigger then return end
    local channel = (trigger.chatChannels or {})[1] or trigger.chatChannel or "WHISPER"
    if channel == "ANY" then channel = "WHISPER" end
    local sender = (trigger.chatSource or ""):match("^[^,]+") or "Rin"
    local message = test.input:GetText()
    local match = ns.providers.chat:TestMessage(trigger, channel, message, sender)
    test.status:SetText(channel .. "  /  " .. sender .. "  /  " .. (match and "Sample match" or "No match"))
    test.result:SetText(match and message or "No alert")
  end
  local button = Frames.CreateButton(test, "Test match", 112, 28, Run)
  button:SetPoint("RIGHT", row, "RIGHT", -14, 0)
  test.input:SetPoint("RIGHT", button, "LEFT", -12, 0)
  test.input:SetScript("OnEnterPressed", Run)
  local note = Label(test, "Local sample only. Restricted chat cannot trigger a match in combat.", "caption")
  note:SetPoint("TOPLEFT", 12, -172)
  Theme.SetText(note, "textMuted")
  test.run = Run
  return test
end

-- Describe the configured rule only. A preview never reads live cooldown state.
function Inline:Result(aura, trigger, resolvedSpell)
  local kind = trigger.type
  local display = aura.display or {}
  local subject = aura.name or "this aura"
  local action = #(aura.triggers or {}) > 1 and "Match" or "Show " .. subject
  if kind == "spell_cooldown" or kind == "item_cooldown" or kind == "trinket_cooldown" then
    local tracked
    if kind == "spell_cooldown" then
      tracked = resolvedSpell or trigger.spellName or trigger.spellId or "the selected spell"
    elseif kind == "item_cooldown" then
      tracked = trigger.itemName or trigger.itemId or "the selected item"
    else
      tracked = "a selected trinket"
    end
    return action .. " when " .. tracked .. (trigger.cooldownMatch == "ready" and " is ready." or " is on cooldown.")
  elseif kind == "aura" then
    local unit = trigger.unit or "player"
    local onFrames = unit == "group" and display.showOnRaidFrames and aura.kind == "icon"
    local where = onFrames and " on matching group frames" or ""
    local match = trigger.auraFilter == "missing" and "absent" or "present"
    local target = ({player="you", target="your target", group="a group member"})[unit] or unit
    return action .. where .. " when the " .. (trigger.auraType == "debuff" and "debuff" or "buff")
      .. " is " .. match .. " on " .. target .. ".\nRestricted results are unknown."
  elseif kind == "cast" then
    return action .. " during a matching cast or channel."
  elseif kind == "spell_cast_event" then
    return action .. " when you cast " .. (resolvedSpell or "a tracked spell") .. "."
  elseif kind == "death_alert" then
    return action .. " when a party or raid member dies."
  elseif kind == "timer" then
    return action .. " based on the internal timer."
  end
  return action .. (({always=" always.", never=" never.", in_combat=" in combat.",
    target_exists=" when you have a target."})[trigger.mode or "always"] or " when the state matches.")
end

function Inline:LayoutTrigger(frame, aura, trigger, triggerIndex)
  local chat = trigger.type == "chat"
  local kind = trigger.type or "simple"
  if kind == "aura_list" then return end
  local trinket = kind == "trinket_cooldown"
  local spell = kind == "spell_cooldown"
  local cooldown = spell or trinket or kind == "item_cooldown"
  local multiple = #(aura.triggers or {}) > 1
  frame.inlineRows = frame.inlineRows or {}
  frame.inlinePoints = frame.inlinePoints or {}
  local rows = frame.inlineRows
  local index, y = 0, 4
  local function Row(height, heading)
    index = index + 1
    local row = rows[index]
    if not row then
      row = CreateFrame("Frame", nil, frame)
      row.band = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
      row.band:SetTexture("Interface\\Buttons\\WHITE8x8")
      row.band:SetAllPoints(row)
      Theme.SetTexture(row.band, index % 2 == 0 and "rowEven" or "rowOdd")
      row.divider = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
      row.divider:SetTexture("Interface\\Buttons\\WHITE8x8")
      row.divider:SetPoint("CENTER", row, "CENTER")
      Theme.SetTexture(row.divider, "border")
      row.title = Heading(row, "", 0)
      rows[index] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 16, -y)
    row:SetPoint("TOPRIGHT", -16, -y)
    row:SetHeight(height)
    row.divider:Hide()
    row.title:SetShown(heading ~= nil)
    row.band:SetShown(heading == nil)
    if heading then row.title.title:SetText(heading) end
    row:Show()
    y = y + height
    return row
  end
  -- Anchor both columns to the live midpoint so resizing needs no widget rebuild.
  local function Pair()
    local row = Row(38)
    row.divider:SetSize(1, 22)
    row.divider:Show()
    return row
  end
  local function Field(row, right, label, control, inset)
    Place(frame, label, "LEFT", row, right and "CENTER" or "LEFT", 14, 0)
    Place(frame, control, "RIGHT", row, right and "RIGHT" or "CENTER", inset or -2, 0)
  end
  local function Note(label, height)
    local row = Row(height)
    Place(frame, label, "LEFT", row, "LEFT", 14, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -14, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(true)
    local measured = label.GetStringHeight and label:GetStringHeight() or 0
    if measured + 10 > height then
      row:SetHeight(measured + 10)
      y = y + measured + 10 - height
    end
  end
  Row(30, "TRIGGER " .. (triggerIndex or 1))
  frame.triggerSelectLabel:SetShown(multiple)
  frame.triggerSelectDropDown:SetShown(multiple)
  if multiple then
    local selector = Pair()
    Field(selector, false, frame.triggerSelectLabel, frame.triggerSelectDropDown)
    Field(selector, true, frame.opLabel, frame.opDropDown, -99)
    Place(frame, frame.removeTriggerButton, "RIGHT", selector, "RIGHT", -10, 0)
  end
  local source = Pair()
  Field(source, false, frame.typeLabel, frame.typeDropDown, -44)
  Place(frame, frame.addTriggerButton, "RIGHT", source, "CENTER", -8, 0)
  if trinket then
    frame.trinketSlotsLabel:Hide()
    Place(frame, frame.trinketTopCheck, "LEFT", source, "CENTER", 10, 0)
    Place(frame, frame.trinketBottomCheck, "LEFT", source, "CENTER", 162, 0)
    local ignore = Pair()
    Field(ignore, false, frame.trinketIgnoreLabel, frame.trinketIgnoreInput, -14)
    if frame.trinketGrowthLabel:IsShown() then
      Field(ignore, true, frame.trinketGrowthLabel, frame.trinketGrowthDropDown)
      Note(frame.trinketIgnoreHint, 30)
    else
      Place(frame, frame.trinketIgnoreHint, "LEFT", ignore, "CENTER", 14, 0)
    end
    Note(frame.resolvedLabel, 38)
  elseif kind == "simple" or kind == "timer" or kind == "death_alert" then
    frame.argLabel:Hide()
    frame.argInput:Hide()
    frame.resolvedLabel:Hide()
    if kind == "simple" then
      Field(source, true, frame.modeLabel, frame.modeDropDown)
    else
      source.divider:Hide()
    end
  else
    Field(source, true, frame.argLabel, frame.argInput, -14)
    frame.argInput:SetWidth(kind == "cast" and 154 or 190)
    Note(frame.resolvedLabel, 38)
  end
  if chat then
    local match = Pair()
    Field(match, false, frame.chatSourceLabel, frame.chatSourceInput, -14)
    Place(frame, frame.chatExactCheck, "LEFT", match, "CENTER", 12, 0)
    Place(frame, frame.chatDurationLabel, "RIGHT", match, "RIGHT", -100, 0)
    Place(frame, frame.chatDurationInput, "RIGHT", match, "RIGHT", -14, 0)
    local test = frame.chatTest or CreateTest(frame)
    frame.chatTest = test
    test:ClearAllPoints()
    test:SetPoint("TOPLEFT", 16, -y - 6)
    test:SetPoint("TOPRIGHT", -16, -y - 6)
    if test.trigger ~= trigger then test.input:SetText((trigger.chatMessage or ""):match("^[^,]+") or "") end
    test.trigger = trigger
    test:Show()
    test.run()
    y = y + 212
    local channels = Row(148)
    Place(frame, frame.chatChannelLabel, "TOPLEFT", channels, "TOPLEFT", 14, -8)
    for i, check in ipairs(frame.chatChannelCheckList) do
      Place(frame, check, "TOPLEFT", channels, "TOPLEFT", 14 + ((i - 1) % 4) * 158, -30 - math.floor((i - 1) / 4) * 30)
    end
    Place(frame, frame.chatChannelHint, "BOTTOMLEFT", channels, "BOTTOMLEFT", 14, 7)
    Note(frame.chatHint, 38)
  elseif cooldown then
    y = y + 8
    Row(30, "MATCH RULES")
    local match = Pair()
    Field(match, false, frame.cooldownMatchLabel, frame.cooldownMatchDropDown)
    if spell then
      Field(match, true, frame.manualCooldownLabel, frame.manualCooldownInput, -14)
      Note(frame.manualCooldownHint, 30)
    else
      match.divider:Hide()
    end
  elseif kind == "aura" then
    y = y + 8
    Row(30, "MATCH RULES")
    local target = Pair()
    Field(target, false, frame.auraTypeLabel, frame.auraTypeDropDown)
    Field(target, true, frame.auraUnitLabel, frame.auraUnitDropDown)
    local match = Pair()
    Field(match, false, frame.auraFilterLabel, frame.auraFilterDropDown)
    if frame.auraRangeLabel:IsShown() then
      Field(match, true, frame.auraRangeLabel, frame.auraRangeDropDown)
    else
      Place(frame, frame.auraAliveOnlyCheck, "LEFT", match, "CENTER", 14, 0)
      if frame.auraCastByMeCheck:IsShown() then
        Place(frame, frame.auraCastByMeCheck, "LEFT", match, "CENTER", 160, 0)
      end
    end
    if frame.auraRangeLabel:IsShown() then
      local flags = Pair()
      Place(frame, frame.auraAliveOnlyCheck, "LEFT", flags, "LEFT", 14, 0)
      Place(frame, frame.auraCastByMeCheck, "LEFT", flags, "LEFT", 162, 0)
      Place(frame, frame.auraIgnoreNPCsCheck, "LEFT", flags, "CENTER", 14, 0)
    end
  end
  if not chat then
    y = y + 8
    Row(30, multiple and "RULE RESULT" or "RESULT")
    local result = Row(44)
    Place(frame, frame.ruleSummary, "LEFT", result, "LEFT", 14, 0)
    frame.ruleSummary:SetPoint("RIGHT", result, "RIGHT", -14, 0)
  end
  frame.inlineHeight = y + 12
  frame:SetHeight(frame.inlineHeight)
end
