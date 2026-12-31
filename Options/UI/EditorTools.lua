local _, ns = ...
local Frames, Theme = ns.util.Frames, ns.util.Theme
local Copy = ns.util.Tables.DeepCopy
local Tools = {}
ns.ui.EditorTools = Tools

local function Equal(a, b)
  if a == b then return true end
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  for k, value in pairs(a) do
    if not Equal(value, b[k]) then return false end
  end
  for k in pairs(b) do
    if a[k] == nil then return false end
  end
  return true
end

-- Store only changed configuration fields. Never retain a live runtime state.
local fields = { "name", "load", "enabled", "display", "position", "text", "interrupt",
  "triggers", "triggerOp", "actions", "conditions" }

function Tools:BeginEdit(aura)
  local edit = { target = aura, before = {}, changes = {} }
  for _, key in ipairs(fields) do edit.before[key] = Copy(aura[key]) end
  return edit
end

function Tools:Record(edit)
  local aura = edit.target
  for _, key in ipairs(fields) do
    if not Equal(edit.before[key], aura[key]) then
      table.insert(edit.changes, { owner = aura, key = key, old = edit.before[key], new = Copy(aura[key]) })
    end
  end
  edit.before = nil
  if #edit.changes == 0 then return end
  self.undo = edit
  local recent = ns.db.ui.recentEdits or {}
  ns.db.ui.recentEdits = recent
  ns.util.Tables.RemoveValue(recent, aura.id)
  table.insert(recent, 1, aura.id)
  while #recent > 12 do table.remove(recent) end
end

local function RefreshEdited()
  ns.Registry:MarkDirty()
  ns.LoadEvaluator:InvalidateCache()
  ns.runtime:RefreshAll()
  ns.ui.MainWindow:Refresh()
end

function Tools:Undo()
  local edit = self.undo
  if not edit or InCombatLockdown() then return end
  for _, change in ipairs(edit.changes) do
    if ns.Registry:GetAura(change.owner.id) ~= change.owner or not Equal(change.owner[change.key], change.new) then
      print("PopAuras: Settings changed since the last edit. Undo cancelled.")
      return
    end
  end
  self.undo = nil
  self.ratio = nil
  for _, change in ipairs(edit.changes) do change.owner[change.key] = change.old end
  RefreshEdited()
end

function Tools:CopySettings(aura, key)
  self.clipboard = { name = aura.name, kind = aura.kind, key = key, data = Copy(aura[key]) }
end

function Tools:Paste(aura)
  local clip = self.clipboard
  if not clip or (clip.key == "display" and clip.kind ~= aura.kind) then return end
  Frames.ShowConfirmation({
    title = "Paste " .. clip.key .. " settings",
    message = "Replace " .. aura.name .. "'s " .. clip.key .. " settings with a copy from " .. clip.name .. "?",
    acceptText = "Paste", cancelText = "Cancel",
    onAccept = function()
      if InCombatLockdown() or ns.Registry:GetAura(aura.id) ~= aura then return end
      local edit = Tools:BeginEdit(aura)
      aura[clip.key] = Copy(clip.data)
      if clip.key == "display" then
        aura.display.previewAnimate = edit.before.display.previewAnimate
        aura.position.width = aura.display.width or aura.position.width
        aura.position.height = aura.display.height or aura.position.height
      end
      Tools:Record(edit)
      Tools.ratio = nil
      RefreshEdited()
    end,
  })
end

function Tools:Menu(aura)
  local favorites = ns.db.ui.favorites or {}
  local clip = self.clipboard
  return {
    { text = favorites[aura.id] and "Remove favorite" or "Add favorite", enabled = true, func = function()
      ns.db.ui.favorites = favorites
      favorites[aura.id] = not favorites[aura.id] or nil
      ns.ui.AuraTree:Refresh()
    end },
    { text = "Copy display", enabled = true, func = function() Tools:CopySettings(aura, "display") end },
    { text = "Copy load rules", enabled = true, func = function() Tools:CopySettings(aura, "load") end },
    { text = clip and ("Paste " .. clip.key .. "...") or "Paste settings",
      enabled = clip and (clip.key == "load" or clip.kind == aura.kind) or false,
      func = function() Tools:Paste(aura) end },
  }
end

local function SelectedTrigger(aura)
  local triggers = aura.triggers or {}
  return triggers[ns.db.ui.selectedTriggerIndex or 1] or triggers[1] or {}
end

function Tools:LoadReason(aura)
  local loaded, reason, source = ns.LoadEvaluator:MatchesWithAncestors(aura)
  if loaded then return "Loaded" end
  if source and source ~= aura then return source.name .. " / " .. reason end
  if reason == "Class mismatch" and aura.load then
    local names = {}
    for token, active in pairs(aura.load.classes or {}) do
      if active then names[#names + 1] = LOCALIZED_CLASS_NAMES_MALE[token] or token end
    end
    table.sort(names)
    if #names > 0 then return "Requires " .. table.concat(names, " or ") end
  end
  return reason or "No loadable children or missing parent"
end

function Tools:Summary(aura)
  local t = SelectedTrigger(aura)
  if t.type == "chat" then return "Chat needs readable text. Restricted messages cannot match." end
  if t.type == "aura" then
    local unit = t.unit or "player"
    local filter = t.auraFilter == "missing" and "missing" or "present"
    local kind = t.auraType == "debuff" and "debuff" or "buff"
    local spell = t.spellName
    if not spell or spell == "" then spell = t.spellId or "Aura" end
    local result = tostring(spell) .. " / " .. kind .. " " .. filter .. " on " .. (unit == "group" and "party / raid" or unit)
    if filter == "missing" or unit == "group" then
      return result .. ". Restricted results are unknown."
    end
    if (unit == "player" and kind == "debuff") or (unit == "target" and kind == "buff") then
      return result .. ". This renderer has no exact native slot for that pair."
    end
    if unit == "target" then return result .. ". Exact tracking requires a non-assistable target." end
    return result .. ". Restricted timing stays with Blizzard."
  end
  if aura.kind == "group" or aura.kind == "dynamic_group" then
    return #(aura.children or {}) .. " children / " .. (aura.display.growth or "DOWN") .. " / " .. (aura.display.spacing or 6) .. " spacing"
  end
  return (t.type or aura.kind):gsub("_", " ") .. " / Sample data only"
end

local function SpellIDs(aura)
  local ids = {}
  local function Add(value)
    local id = tonumber(value)
    if id and id > 0 then ids[id] = true end
  end
  for _, t in ipairs(aura.triggers or {}) do
    Add(t.spellId)
    for _, id in ipairs(t.spellIDs or {}) do Add(id) end
  end
  return ids
end

function Tools:FindDuplicates(aura)
  local ids, names = SpellIDs(aura), {}
  for _, other in pairs(ns.Registry:GetAuras()) do
    if other ~= aura then
      for id in pairs(SpellIDs(other)) do
        if ids[id] then
          names[#names + 1] = other.name .. " (" .. id .. ")"
          break
        end
      end
    end
  end
  table.sort(names)
  return #names > 0 and table.concat(names, ", ") or "No other aura shares a configured spell ID."
end

function Tools:Reset(aura, key)
  if InCombatLockdown() or ns.Registry:GetAura(aura.id) ~= aura then return end
  local edit = self:BeginEdit(aura)
  local defaults = ns.Defaults:NewAura(aura.kind, SelectedTrigger(aura).type)
  if key == "width" or key == "height" then
    aura.position[key] = defaults.display[key] or defaults.position[key]
    aura.display[key] = aura.position[key]
    self.ratio = nil
  else
    aura.display[key] = Copy(defaults.display[key])
  end
  self:Record(edit)
  RefreshEdited()
end

local function Label(parent, x, y, width, style)
  local label = Frames.CreateLabel(parent, "", "GameFontNormal")
  label:SetPoint("TOPLEFT", x, -y)
  label:SetWidth(width)
  label:SetJustifyH("LEFT")
  Theme.ApplyTypography(label, style or "control")
  Theme.SetText(label, "textSecondary")
  return label
end

local function Button(parent, text, x, y, width, click)
  local button = Frames.CreateButton(parent, text, width, 28, click)
  button:SetPoint("TOPLEFT", x, -y)
  return button
end

local function Input(parent, x, width, caption)
  Label(parent, x, 238, width, "caption"):SetText(caption)
  local input = Frames.CreateInput(parent, width, 28)
  input:SetPoint("TOPLEFT", x, -256)
  return input
end

local function DrawSample(frame, aura)
  local t = SelectedTrigger(aura)
  local sample = frame.sample
  for _, slot in ipairs(frame.slots) do slot:Hide() end
  sample:SetText("")
  if t.type == "chat" then
    local channel = frame.channel:GetText():upper()
    local matched = ns.providers.chat:TestMessage(t, channel, frame.phrase:GetText(), frame.sender:GetText())
    sample:SetText(matched and ("Match  /  " .. frame.phrase:GetText() .. "  /  " .. (t.chatDuration or 4) .. " s") or "No match")
    return
  end
  local display = aura.display
  local group = aura.kind == "group" or aura.kind == "dynamic_group"
  local party = display.showOnRaidFrames == true
  if group or party then
    local count = group and math.min(#(aura.children or {}), #frame.slots) or 5
    if count == 0 then sample:SetText("Empty group") end
    local growth = group and display.growth or "RIGHT"
    local horizontal = growth == "RIGHT" or growth == "LEFT"
    local sign = (growth == "LEFT" or growth == "UP") and -1 or 1
    local maxGap = horizontal and 25 or 5
    local gap = group and math.min(maxGap, math.max(-4, display.spacing or 6)) or 6
    local extent = horizontal and 510 or 86
    local step = math.min((horizontal and 94 or 22) + gap, extent / math.max(1, count))
    for i = 1, count do
      local slot = frame.slots[i]
      local child = group and ns.Registry:GetAura(aura.children[i])
      local offset = (i - (count + 1) / 2) * step * sign
      slot:ClearAllPoints()
      slot:SetPoint("CENTER", frame.stage, "CENTER", horizontal and offset or 0, horizontal and 0 or -offset)
      slot:SetSize(horizontal and math.max(20, step - gap) or 175, horizontal and 38 or math.max(9, step - gap))
      slot.text:SetText(child and child.name or ("Unit " .. i))
      slot.icon:SetShown(not group and i <= 3)
      if not group then
        slot.icon:SetTexture(ns.util.Spells:ResolveDisplayIcon(aura, { icon = ns.util.Spells:GetSpellTextureByOverride(t.spellId) }))
      end
      slot:Show()
    end
  elseif aura.kind == "interrupt_tracker" then
    sample:SetText(({ "Rin   /   Interrupted   /   12 s", "Rin   /   4 s left", "Rin   /   Ready" })[frame.phase])
  elseif t.type == "death_alert" then
    sample:SetText("Party member   /   Rin died   /   " .. (t.alertDuration or 2) .. " s")
  elseif t.type == "spell_cooldown" then
    sample:SetText(({ "Ready", "On cooldown  /  8 s", "1 of 2 charges" })[frame.phase])
  else
    sample:SetText(frame.phase == 1 and "Active  /  8 s" or "Inactive")
  end
end

function Tools:Create(parent)
  local f = CreateFrame("Frame", "PopAurasEditorTools", parent, "BackdropTemplate")
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(200)
  f:SetPoint("CENTER")
  f:SetSize(590, 476)
  f:EnableMouse(true)
  Theme.StyleSurface(f, "canvasAlt", "borderStrong")
  f.title = Label(f, 20, 17, 470, "panelTitle")
  Button(f, "Close", 500, 14, 70, function() f:Hide() end)
  f.reason = Label(f, 20, 53, 550)
  f.summary = Label(f, 20, 78, 550)
  f.summary:SetHeight(42)
  f.summary:SetJustifyV("TOP")
  f.stage = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.stage:SetPoint("TOPLEFT", 20, -125)
  f.stage:SetSize(550, 102)
  Theme.StyleSurface(f.stage, "surface", "border")
  f.sample = Label(f.stage, 10, 35, 530)
  f.sample:SetJustifyH("CENTER")
  f.slots = {}
  for i = 1, 5 do
    local slot = CreateFrame("Frame", nil, f.stage, "BackdropTemplate")
    Theme.StyleSurface(slot, "accentSoft", "borderStrong")
    slot.text = slot:CreateFontString(nil, "OVERLAY")
    slot.text:SetPoint("LEFT", 4, 0)
    slot.text:SetPoint("RIGHT", -4, 0)
    slot.text:SetWordWrap(false)
    Theme.ApplyTypography(slot.text, "caption")
    slot.icon = slot:CreateTexture(nil, "OVERLAY")
    slot.icon:SetSize(18, 18)
    slot.icon:SetPoint("BOTTOM", 0, -9)
    f.slots[i] = slot
  end
  f.chat = CreateFrame("Frame", nil, f)
  f.chat:SetAllPoints()
  f.channel = Input(f.chat, 20, 105, "Channel")
  f.sender = Input(f.chat, 135, 120, "Sender")
  f.phrase = Input(f.chat, 265, 185, "Message")
  f.test = Button(f, "Next sample", 460, 256, 110, function()
    local specialized = f.aura.kind == "interrupt_tracker" or SelectedTrigger(f.aura).type == "spell_cooldown"
    f.phase = f.phase % (specialized and 3 or 2) + 1
    DrawSample(f, f.aura)
  end)
  f.details = Label(f, 20, 245, 425)
  f.details:SetHeight(44)
  f.duplicates = Label(f, 20, 305, 550)
  f.duplicates:SetHeight(48)
  f.duplicates:SetJustifyV("TOP")
  f.duplicates:SetWordWrap(true)
  Button(f, "Arrange", 20, 362, 95, function() f:Hide() ns.ui.ArrangeMode:Start() end)
  f.lock = Button(f, "", 125, 362, 145, function()
    Tools.ratio = not Tools.ratio and math.max(1, f.aura.display.width or 56) / math.max(1, f.aura.display.height or 56) or nil
    f.lock:SetText(Tools.ratio and "Unlock ratio" or "Lock ratio")
  end)
  f.reset = Frames.CreateDropdown(f, 104, function(_, level)
    if not f.aura then return end
    local choices = {
      { "Width", "width" }, { "Height", "height" },
      { "Name size", "nameFontSize" }, { "Timer size", "timerFontSize" },
      { "Stack size", "stacksFontSize" }, { "Raid icon size", "raidFrameIconSize" },
      { "Raid X", "raidFrameOffsetX" }, { "Raid Y", "raidFrameOffsetY" },
    }
    for _, entry in ipairs(choices) do
      local key = entry[2]
      if ns.Defaults.display[key] ~= nil then
        local info = UIDropDownMenu_CreateInfo()
        info.text, info.notCheckable = entry[1], true
        info.func = function()
          local aura = f.aura
          f:Hide()
          if aura then Tools:Reset(aura, key) end
        end
        UIDropDownMenu_AddButton(info, level)
      end
    end
  end)
  f.reset:SetPoint("TOPLEFT", 261, -360)
  UIDropDownMenu_SetText(f.reset, "Reset...")
  f.undo = Button(f, "Undo last edit", 400, 362, 170, function()
    f:Hide()
    Tools:Undo()
  end)
  f.unitGlow = Button(f, "Unit frame glow", 400, 399, 170, function()
    f:Hide()
    ns.panels.ActionsPanel:Open()
  end)
  f.undoLabel = Label(f, 20, 405, 370, "caption")
  Label(f, 20, 435, 550, "caption"):SetText("Samples use local data. Right-click an aura for favorites and copy / paste.")
  f:SetScript("OnHide", function()
    f.aura = nil
    f.phrase:ClearFocus()
    f.channel:ClearFocus()
    f.sender:ClearFocus()
  end)
  self.frame = f
end

function Tools:Open()
  local aura = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
  if not aura or InCombatLockdown() then return end
  if not self.frame then self:Create(ns.ui.MainWindow.frame) end
  local f = self.frame
  f.aura, f.phase = aura, 1
  f.unitGlow:SetShown(ns.panels.ActionsPanel:Supports(aura))
  local t = SelectedTrigger(aura)
  local chat = t.type == "chat"
  f.chat:SetShown(chat)
  f.title:SetText("Test / " .. aura.name)
  f.reason:SetText(self:LoadReason(aura))
  f.summary:SetText(self:Summary(aura))
  f.details:SetShown(not chat)
  local group = aura.kind == "group" or aura.kind == "dynamic_group"
  local party = aura.display.showOnRaidFrames
  local details = "Switch sample states without activating the aura."
  if group then details = "Layout sample / first five children"
  elseif party then details = "Party sample / three affected members"
  elseif t.type == "death_alert" then details = "Sample death / no sound or action"
  elseif aura.kind == "interrupt_tracker" then details = "Sample interruption and recovery" end
  f.details:SetText(details)
  f.test:SetShown(chat or (not group and not party and t.type ~= "death_alert"))
  f.test:SetText(chat and "Test match" or "Next sample")
  if chat then
    local channel = (t.chatChannels or {})[1] or t.chatChannel or "WHISPER"
    f.channel:SetText(channel == "ANY" and "WHISPER" or channel)
    f.sender:SetText("Rin")
    f.phrase:SetText((t.chatMessage or ""):match("^[^,]+") or "")
  end
  f.duplicates:SetText("Shared spell IDs / " .. self:FindDuplicates(aura))
  f.lock:SetShown(aura.kind == "icon")
  f.lock:SetText(self.ratio and "Unlock ratio" or "Lock ratio")
  f.reset:SetShown(not group and aura.kind ~= "interrupt_tracker")
  f.undo:SetEnabled(self.undo ~= nil)
  f.undoLabel:SetText(self.undo and ("Undo target / " .. self.undo.target.name) or "No settings edit to undo")
  DrawSample(f, aura)
  f:Show()
end
