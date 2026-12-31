local _, ns = ...

local Frames = ns.util.Frames
local Theme = ns.util.Theme

local MainWindow = {}
ns.ui.MainWindow = MainWindow

local SIDEBAR_WIDTH = Theme.layout.sidebarWidth

local function GetAddonVersion()
  local getter = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
  if type(getter) ~= "function" then return nil end
  local ok, version = pcall(getter, ns.name, "Version")
  if not ok or type(version) ~= "string" or version == "" then return nil end
  return version
end

local panelMap = {
  trigger = "TriggerPanel",
  load = "LoadPanel",
  group = "GroupPanel",
  import_export = "ImportExportPanel",
}

local tabLabels = {
  display = "Display",
  trigger = "Trigger",
  load = "Load",
  group = "Group",
  import_export = "Import/Export",
}

local function GetAuraKindLabel(aura)
  local kind = aura and tostring(aura.kind or "") or ""
  kind = kind:gsub("_", " ")
  kind = kind:gsub("(%a)([%w']*)", function(first, rest)
    return first:upper() .. rest
  end)
  return kind ~= "" and kind or "Aura"
end

local function GetAuraLoadCounts()
  local loaded = 0
  local total = 0
  for _, aura in pairs(ns.Registry:GetAuras() or {}) do
    total = total + 1
    local isLoaded = true
    if ns.LoadEvaluator and ns.LoadEvaluator.MatchesWithAncestors then
      isLoaded = ns.LoadEvaluator:MatchesWithAncestors(aura) == true
    elseif ns.LoadEvaluator and ns.LoadEvaluator.Matches then
      isLoaded = ns.LoadEvaluator:Matches(aura) == true
    end
    if isLoaded then
      loaded = loaded + 1
    end
  end
  return loaded, total
end

local function IsAuraLoaded(aura)
  if not aura then
    return false
  end
  if ns.LoadEvaluator and ns.LoadEvaluator.MatchesWithAncestors then
    return ns.LoadEvaluator:MatchesWithAncestors(aura) == true
  end
  if ns.LoadEvaluator and ns.LoadEvaluator.Matches then
    return ns.LoadEvaluator:Matches(aura) == true
  end
  return true
end

local function GetSortedGroups()
  local groups = {}
  for _, aura in pairs(ns.Registry:GetAuras() or {}) do
    if aura.kind == "group" or aura.kind == "dynamic_group" then
      groups[#groups + 1] = {
        aura = aura,
        isLoaded = IsAuraLoaded(aura),
      }
    end
  end
  table.sort(groups, function(left, right)
    if left.isLoaded ~= right.isLoaded then
      return left.isLoaded
    end
    local leftName = tostring(left.aura.name or ""):lower()
    local rightName = tostring(right.aura.name or ""):lower()
    if leftName ~= rightName then
      return leftName < rightName
    end
    return tostring(left.aura.id or "") < tostring(right.aura.id or "")
  end)
  return groups
end

local function GetEditorMode()
  return (ns.db and ns.db.ui and ns.db.ui.editorMode) or "config"
end

local function GetDisplayPanelKey(aura)
  if aura and aura.kind == "interrupt_tracker" then
    return "InterruptTrackerDisplayPanel"
  end
  return "DisplayPanel"
end

local function IsNameplateBuffAura(aura)
  local trigger = aura and aura.triggers and aura.triggers[1] or nil
  return aura and aura.kind == "icon"
    and type(aura.triggers) == "table" and #aura.triggers == 1
    and trigger and trigger.type == "aura" and trigger.unit == "nameplate"
end

local function ShouldShowTab(aura, key)
  if not aura then
    return key == "import_export"
  end

  local isGroup = aura.kind == "group" or aura.kind == "dynamic_group"
  local isInterruptTracker = aura.kind == "interrupt_tracker"
  if isGroup or isInterruptTracker then
    if key == "trigger" or key == "group" then
      return false
    end
    return true
  end
  if key == "group" then
    return false
  end
  if key == "trigger" and IsNameplateBuffAura(aura) then
    return false
  end

  return true
end

local function GetSelectedAuraTrigger(aura)
  if not aura or type(aura.triggers) ~= "table" or #aura.triggers == 0 then
    return nil
  end
  local index = tonumber(ns.db and ns.db.ui and ns.db.ui.selectedTriggerIndex or 1) or 1
  index = math.max(1, math.min(index, #aura.triggers))
  ns.db.ui.selectedTriggerIndex = index
  return aura.triggers[index]
end

local function HidePanel(panel)
  if panel then
    local target = panel.host or panel.frame
    if target then
      target:Hide()
    end
  end
end

local function LayoutTabs(frame, aura)
  if not frame or not frame.tabs then
    return
  end

  local visibleTabs = {}
  for _, key in ipairs(ns.Constants.TAB_KEYS) do
    local tab = frame.tabs[key]
    if tab and ShouldShowTab(aura, key) then
      visibleTabs[#visibleTabs + 1] = tab
    end
  end

  local previousVisible
  for _, tab in ipairs(visibleTabs) do
    tab:ClearAllPoints()
    local label = tab._popAurasTabLabel or ""
    local tabWidth = math.max(82, math.min(130, 26 + (#label * 8)))
    tab:SetSize(tabWidth, Theme.layout.primaryTabHeight)
    if previousVisible then
      tab:SetPoint("TOPLEFT", previousVisible, "TOPRIGHT", 4, 0)
    else
      tab:SetPoint("TOPLEFT", Theme.layout.panelPadding, frame.tabsY or -110)
    end
    previousVisible = tab
  end
end

-- Only Display owns the sample. The other tabs keep the same compact header.
local HEADER_FULL = { divider = -98, content = -102, glow = 97, tabs = -58 }
local HEADER_COMPACT = { divider = -66, content = -74, glow = 65 }

local function ApplyHeaderMode(frame, compact)
  local metrics = compact and HEADER_COMPACT or HEADER_FULL
  frame.parentLink:SetShown(frame.hasParent == true and not compact)
  frame.editorSubtitle:SetShown(not frame.parentLink:IsShown())
  if frame.headerMetrics == metrics then return end
  frame.headerMetrics = metrics
  frame.editorTitle:ClearAllPoints()
  local titleInset = frame.narrow and 104 or Theme.layout.panelPadding
  local titleTop = metrics == HEADER_FULL and -10 or -16
  frame.editorTitle:SetPoint("TOPLEFT", titleInset, titleTop)
  frame.editorTitle:SetPoint("TOPRIGHT", compact and -60 or -320, titleTop)
  frame.tabsY = metrics.tabs
  frame.settingsSearch:ClearAllPoints()
  frame.settingsSearch:SetPoint("TOPRIGHT", -18, (metrics.tabs or -110) - 6)
  frame.editorDivider:ClearAllPoints()
  frame.editorDivider:SetPoint("TOPLEFT", 0, metrics.divider)
  frame.editorDivider:SetPoint("TOPRIGHT", 0, metrics.divider)
  frame.content:ClearAllPoints()
  frame.content:SetPoint("TOPLEFT", 8, metrics.content)
  frame.content:SetPoint("BOTTOMRIGHT", -8, 14)
  frame.headerGlow:SetHeight(metrics.glow)
end

-- Keep the existing panel widths and move navigation over the editor on
-- narrow windows. Opening the drawer never changes selection or panel state.
local function LayoutSidebar(frame, width)
  local narrow = width < SIDEBAR_WIDTH + 764
  if frame.narrow == narrow then return end
  frame.narrow = narrow
  frame.sidebar:EnableMouse(narrow)
  frame.sidebar:SetShown(not narrow)
  frame.openList:SetShown(narrow)
  frame.closeList:SetShown(narrow)
  frame.editor:ClearAllPoints()
  frame.editor:SetPoint("TOPLEFT", frame, "TOPLEFT", narrow and 1 or SIDEBAR_WIDTH + 1, -1)
  frame.editor:SetPoint("BOTTOMRIGHT", -1, 1)
  if frame.headerMetrics then
    local compact = frame.headerMetrics == HEADER_COMPACT
    frame.headerMetrics = nil
    ApplyHeaderMode(frame, compact)
  end
end

local function ApplyWindowDragClamp(frame)
  if not frame then
    return
  end

  frame:SetClampedToScreen(false)
  if not frame.SetClampRectInsets then
    return
  end

  frame:SetClampRectInsets(0, 0, 0, 0)
end

local function ResetWindowPosition(frame)
  if not frame then
    return
  end

  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  ns.db.ui.window.point = "CENTER"
  ns.db.ui.window.relativePoint = "CENTER"
  ns.db.ui.window.x = 0
  ns.db.ui.window.y = 0
end

function MainWindow:Create()
  local frame = CreateFrame("Frame", "PopAurasMainWindow", UIParent, "BackdropTemplate")
  frame:SetPoint(
    ns.db.ui.window.point,
    UIParent,
    ns.db.ui.window.relativePoint,
    ns.db.ui.window.x,
    ns.db.ui.window.y
  )
  local windowWidth = math.max(820, math.min(1064, tonumber(ns.db.ui.window.width) or 1064))
  local windowHeight = math.max(500, math.min(590, tonumber(ns.db.ui.window.height) or 590))
  ns.db.ui.window.restoreWidth, ns.db.ui.window.restoreHeight = nil, nil
  ns.db.ui.window.width = windowWidth
  ns.db.ui.window.height = windowHeight
  frame:SetSize(windowWidth, windowHeight)
  frame:SetMovable(true)
  frame:SetResizable(true)
  if frame.SetResizeBounds then
    frame:SetResizeBounds(820, 500, 1064, 590)
  else
    frame:SetMinResize(820, 500)
    frame:SetMaxResize(1064, 590)
  end
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  ApplyWindowDragClamp(frame)
  frame:SetScript("OnSizeChanged", function(self, width, height)
    ApplyWindowDragClamp(self)
    if self.isResizing and ns.db and ns.db.ui and ns.db.ui.window then
      ns.db.ui.window.width = math.floor((width or self:GetWidth()) + 0.5)
      ns.db.ui.window.height = math.floor((height or self:GetHeight()) + 0.5)
    end
    if self.openList then
      LayoutSidebar(self, width)
    end
  end)
  Theme.StyleSurface(frame, "canvas", "borderStrong")
  frame:SetFrameStrata("DIALOG")
  frame:SetScript("OnDragStart", function(self)
    if InCombatLockdown() then
      return
    end
    self:StartMoving()
  end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint(1)
    ns.db.ui.window.point = point
    ns.db.ui.window.relativePoint = relativePoint
    ns.db.ui.window.x = x
    ns.db.ui.window.y = y
  end)
  frame:Hide()
  frame:SetScript("OnHide", function(self)
    if ns.ui.EditorTools.frame then ns.ui.EditorTools.frame:Hide() end
    HidePanel(ns.panels.ActionsPanel)
    if self.isResizing then
      self:StopMovingOrSizing()
      self.isResizing = false
      ns.db.ui.window.width = math.floor(self:GetWidth() + 0.5)
      ns.db.ui.window.height = math.floor(self:GetHeight() + 0.5)
    end
    if GetEditorMode() == "config" and ns.db.ui.activeTab == "trigger" then
      local triggerPanel = ns.panels and ns.panels.TriggerPanel
      if triggerPanel and triggerPanel.frame and triggerPanel.ApplyCurrent then
        triggerPanel:ApplyCurrent()
      end
    end
    if ns.runtime and ns.runtime.RefreshAll then
      ns.runtime:RefreshAll()
    end
  end)

  frame.sidebar = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  frame.sidebar:SetPoint("TOPLEFT", 1, -1)
  frame.sidebar:SetPoint("BOTTOMLEFT", 1, 1)
  frame.sidebar:SetWidth(SIDEBAR_WIDTH)
  frame.sidebar:SetFrameLevel(frame:GetFrameLevel() + 40)
  frame.closeList = Frames.CreateButton(frame.sidebar, "Close list", 86, 26, function()
    frame.sidebar:Hide()
  end)
  frame.closeList:SetPoint("TOPRIGHT", -12, -12)
  frame.closeList:SetFrameLevel(frame.sidebar:GetFrameLevel() + 5)
  Theme.StyleButton(frame.closeList, "ghost")
  Theme.StyleSurface(frame.sidebar, "canvasAlt", "border")

  frame.header = CreateFrame("Frame", nil, frame.sidebar, "BackdropTemplate")
  frame.header:SetPoint("TOPLEFT", 1, -1)
  frame.header:SetPoint("TOPRIGHT", -1, -1)
  frame.header:SetHeight(50)
  Theme.StyleSurface(frame.header, "transparent", "transparent")

  frame.brandMark = CreateFrame("Frame", nil, frame.header, "BackdropTemplate")
  frame.brandMark:SetSize(30, 30)
  frame.brandMark:SetPoint("LEFT", 12, 0)
  Theme.StyleSurface(frame.brandMark, "transparent", "transparent")
  frame.brandRing = frame.brandMark:CreateTexture(nil, "ARTWORK")
  frame.brandRing:SetAllPoints()
  frame.brandRing:SetTexture(Frames.UI_ICON_PATH .. "UiRing")
  Theme.SetTexture(frame.brandRing, "accent")

  frame.brandText = frame.brandMark:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.brandText, "caption")
  frame.brandText:SetPoint("CENTER", 0, 1)
  frame.brandText:SetText("/PA")
  Theme.SetText(frame.brandText, "accentBright")

  frame.headerText = frame.header:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.headerText, "windowTitle")
  frame.headerText:SetPoint("LEFT", frame.brandMark, "RIGHT", 10, 1)
  local version = GetAddonVersion()
  frame.headerText:SetText("PopAuras")
  Theme.SetText(frame.headerText, "text")

  frame.accent = Theme.CreateAccentLine(frame, 1, "border")
  frame.accent:SetPoint("TOPLEFT", frame.sidebar, "TOPLEFT", 16, -50)
  frame.accent:SetPoint("TOPRIGHT", frame.sidebar, "TOPRIGHT", -16, -50)

  -- Global actions live in one compact row at the bottom of the sidebar so the
  -- aura list gets the vertical space.
  frame.toolbar = ns.ui.Toolbar:Create(frame.sidebar)
  frame.toolbar:SetPoint("BOTTOMLEFT", 10, 34)
  frame.toolbar:SetPoint("BOTTOMRIGHT", -10, 34)

  frame.tree = ns.ui.AuraTree:Create(frame.sidebar)
  frame.tree:SetPoint("TOPLEFT", 12, -51)
  frame.tree:SetPoint("BOTTOMRIGHT", -12, 65)
  frame.tree:SetFrameStrata("FULLSCREEN_DIALOG")
  frame.tree:SetFrameLevel(frame:GetFrameLevel() + 60)

  frame.editor = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  Theme.StyleSurface(frame.editor, "canvas", "border")
  frame.editor:SetPoint("TOPLEFT", frame.sidebar, "TOPRIGHT", 0, 0)
  frame.editor:SetPoint("BOTTOMRIGHT", -1, 1)
  frame.editor:SetFrameStrata("DIALOG")
  frame.editor:SetFrameLevel(frame:GetFrameLevel() + 5)

  frame.editorTitle = frame.editor:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.editorTitle, "panelTitle")
  frame.editorTitle:SetPoint("TOPLEFT", Theme.layout.panelPadding, -20)
  frame.editorTitle:SetText("Aura Configuration")
  Theme.SetText(frame.editorTitle, "text")

  frame.editorSubtitle = frame.editor:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.editorSubtitle, "bodySmall")
  frame.editorSubtitle:SetPoint("TOPLEFT", frame.editorTitle, "BOTTOMLEFT", 0, -7)
  frame.editorSubtitle:SetText("Configure the selected aura.")
  Theme.SetText(frame.editorSubtitle, "textMuted")

  -- Header glow: a soft accent wash behind the title, EllesmereUI-style.
  frame.headerGlow = frame.editor:CreateTexture(nil, "BACKGROUND", nil, 1)
  frame.headerGlow:SetTexture("Interface\\Buttons\\WHITE8x8")
  frame.headerGlow:SetPoint("TOPLEFT", 1, -1)
  frame.headerGlow:SetSize(520, 149)
  local glowColor = Theme.GetColor("accent")
  if frame.headerGlow.SetGradient and CreateColor then
    frame.headerGlow:SetGradient("HORIZONTAL",
      CreateColor(glowColor[1], glowColor[2], glowColor[3], 0.18),
      CreateColor(glowColor[1], glowColor[2], glowColor[3], 0))
  else
    frame.headerGlow:SetVertexColor(glowColor[1], glowColor[2], glowColor[3], 0.04)
  end

  frame.closeButton = Frames.CreateEditorIcon(frame.editor, "close", "Close editor")
  frame.closeButton:SetScript("OnClick", function() frame:Hide() end)
  frame.closeButton:SetPoint("TOPRIGHT", -12, -12)
  frame.previewAnimateCheck = Frames.CreateEditorIcon(frame.editor, "play", "Preview animation",
    "Play this aura in the game world to check its placement. Click again to stop.", true)
  frame.previewAnimateCheck:SetPoint("RIGHT", frame.closeButton, "LEFT", -10, 0)
  frame.previewAnimateCheck:SetScript("OnClick", function(selfCheck)
    local aura = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
    if not aura then
      selfCheck:SetChecked(false)
      return
    end
    aura.display = aura.display or {}
    aura.display.previewAnimate = selfCheck:GetChecked() and true or false
    if ns.runtime and ns.runtime.RefreshAuras then
      -- RefreshAuras also updates ancestor groups, so a child transitioning
      -- into or out of preview is laid out and made visible immediately.
      ns.runtime:RefreshAuras({ aura.id })
    end
    if ns.ui and ns.ui.AuraTree and ns.ui.AuraTree.Refresh then
      ns.ui.AuraTree:Refresh()
    end
  end)

  frame.triggerDebugCheck = Frames.CreateEditorIcon(frame.editor, "pulse", "Debug trigger",
    "Turns on trigger diagnostics for the selected trigger of this aura.", true)
  frame.triggerDebugCheck:SetPoint("RIGHT", frame.previewAnimateCheck, "LEFT", -6, 0)
  frame.triggerDebugCheck:SetScript("OnClick", function(selfCheck)
    local aura = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
    local trigger = GetSelectedAuraTrigger(aura)
    if not aura or not trigger then
      selfCheck:SetChecked(false)
      return
    end

    trigger.debug = selfCheck:GetChecked() and true or false

    local triggerPanel = ns.panels and ns.panels.TriggerPanel or nil
    if triggerPanel and triggerPanel.frame and triggerPanel.frame.debugCheck then
      triggerPanel.frame.debugCheck:SetChecked(trigger.debug == true)
    end

    if ns.runtime and ns.runtime.RefreshAura then
      ns.runtime:RefreshAura(aura.id)
    end
    if ns.ui and ns.ui.AuraTree and ns.ui.AuraTree.Refresh then
      ns.ui.AuraTree:Refresh()
    end
  end)

  frame.removeFromGroupButton = Frames.CreateButton(frame.editor, "Remove From Group", 122, 26, function()
    local aura = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
    if not aura or not aura.parentId then
      return
    end
    if ns.Registry:RemoveFromGroup(aura.id) then
      ns.runtime:RefreshAll()
      ns.ui.MainWindow:Refresh()
    end
  end)
  frame.removeFromGroupButton:SetPoint("RIGHT", frame.triggerDebugCheck, "LEFT", -12, 0)
  Theme.StyleButton(frame.removeFromGroupButton, "ghost")
  Theme.ApplyTypography(frame.removeFromGroupButton:GetFontString(), "caption")

  frame.addToGroupDropdown = Frames.CreateDropdown(frame.editor, 122, function(_, level)
    if level ~= 1 then
      return
    end

    local selectedAura = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
    local groups = GetSortedGroups()
    if not selectedAura or selectedAura.parentId or #groups == 0 then
      local info = UIDropDownMenu_CreateInfo()
      info.text = "No groups available"
      info.isTitle = true
      info.notCheckable = true
      info.disabled = true
      UIDropDownMenu_AddButton(info, level)
      return
    end

    local previousLoaded
    for _, entry in ipairs(groups) do
      if previousLoaded == nil or previousLoaded ~= entry.isLoaded then
        local heading = UIDropDownMenu_CreateInfo()
        heading.text = entry.isLoaded and "Loaded Groups" or "Not Loaded Groups"
        heading.isTitle = true
        heading.notCheckable = true
        heading.disabled = true
        UIDropDownMenu_AddButton(heading, level)
        previousLoaded = entry.isLoaded
      end

      local info = UIDropDownMenu_CreateInfo()
      info.text = entry.aura.name or "Unnamed Group"
      info.value = entry.aura.id
      info.notCheckable = true
      info.arg1 = entry.aura.id
      info.func = function(_, groupId)
        local aura = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
        if not aura or aura.parentId then
          return
        end
        if ns.Registry:AssignToGroup(aura.id, groupId) then
          ns.db.ui.collapsedGroups[groupId] = nil
          ns.runtime:RefreshAll()
          ns.ui.MainWindow:Refresh()
        end
      end
      UIDropDownMenu_AddButton(info, level)
    end
  end)
  frame.addToGroupDropdown:SetPoint("RIGHT", frame.triggerDebugCheck, "LEFT", 4, 0)
  UIDropDownMenu_SetText(frame.addToGroupDropdown, "Add to Group")
  Theme.StyleDropdown(frame.addToGroupDropdown, "secondary")
  Theme.ApplyTypography(frame.addToGroupDropdown.Text, "caption")

  frame.editorDivider = Theme.CreateAccentLine(frame.editor, 1, "border")
  frame.editorDivider:SetPoint("TOPLEFT", 0, -150)
  frame.editorDivider:SetPoint("TOPRIGHT", 0, -150)

  frame.toolsButton = Frames.CreateEditorIcon(frame.editor, "sliders", "Editor tools",
    "Test samples, find duplicates, lock the size ratio, reset fields, undo the last edit or configure unit frame glow.")
  frame.toolsButton:SetScript("OnClick", function() ns.ui.EditorTools:Open() end)
  frame.toolsButton:SetPoint("RIGHT", frame.removeFromGroupButton, "LEFT", -16, 0)
  frame.parentLink = Frames.CreateButton(frame.editor, "", 300, 24, function()
    MainWindow:OpenParent()
  end)
  Theme.StyleButton(frame.parentLink, "ghost")
  frame.parentLink:SetPoint("TOPLEFT", frame.editorTitle, "BOTTOMLEFT", 0, -2)
  frame.parentLink:SetPoint("TOPRIGHT", frame.editorTitle, "BOTTOMRIGHT", 0, -2)
  frame.parentLink.Text:ClearAllPoints()
  frame.parentLink.Text:SetPoint("LEFT")
  frame.parentLink.Text:SetPoint("RIGHT")
  frame.parentLink.Text:SetJustifyH("LEFT")
  frame.parentLink.Text:SetWordWrap(false)
  frame.openList = Frames.CreateButton(frame.editor, "Auras", 80, 26, function()
    frame.sidebar:Show()
  end)
  frame.openList:SetPoint("TOPLEFT", 14, -14)
  Theme.StyleButton(frame.openList, "ghost")
  LayoutSidebar(frame, windowWidth)
  frame.editorTitle:SetJustifyH("LEFT")
  frame.editorTitle:SetWordWrap(false)
  frame.editorSubtitle:SetPoint("TOPRIGHT", frame.editorTitle, "BOTTOMRIGHT", 0, -7)
  frame.editorSubtitle:SetJustifyH("LEFT")
  frame.editorSubtitle:SetWordWrap(false)

  -- Search across settings, on the right end of the tab row.
  frame.settingsSearch = ns.ui.SettingsSearch:Create(frame.editor)
  frame.settingsSearch:SetPoint("TOPRIGHT", -18, -116)

  frame.tabs = {}
  for _, key in ipairs(ns.Constants.TAB_KEYS) do
    local tab = Frames.CreateButton(frame.editor, tabLabels[key], 112, 38, function()
      ns.db.ui.activeTab = key
      self:RefreshSelection(true)
    end)
    Theme.ApplyTypography(tab:GetFontString(), "control")
    Theme.StyleTab(tab, false)
    tab._popAurasTabLabel = tabLabels[key]
    frame.tabs[key] = tab
  end

  frame.content = CreateFrame("Frame", nil, frame.editor)
  frame.content:SetPoint("TOPLEFT", Theme.layout.panelPadding, -166)
  frame.content:SetPoint("BOTTOMRIGHT", -8, 14)

  frame.sidebarFooterLine = Theme.CreateAccentLine(frame.sidebar, 1, "border")
  frame.sidebarFooterLine:SetPoint("BOTTOMLEFT", 12, 30)
  frame.sidebarFooterLine:SetPoint("BOTTOMRIGHT", -12, 30)

  frame.sidebarStatus = frame.sidebar:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.sidebarStatus, "caption")
  frame.sidebarStatus:SetPoint("BOTTOMLEFT", 12, 9)
  frame.sidebarStatus:SetText("0 of 0 auras loaded")
  Theme.SetText(frame.sidebarStatus, "textMuted")

  frame.sidebarBuild = frame.sidebar:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.sidebarBuild, "caption")
  frame.sidebarBuild:SetPoint("BOTTOMRIGHT", -12, 9)
  frame.sidebarBuild:SetText(version and ("v" .. version) or "")
  Theme.SetText(frame.sidebarBuild, "textSecondary")

  frame.resizeHandle = CreateFrame("Button", nil, frame)
  frame.resizeHandle:SetSize(24, 24)
  frame.resizeHandle:SetPoint("BOTTOMRIGHT", -2, 2)
  frame.resizeHandle:SetFrameLevel(frame:GetFrameLevel() + 80)
  frame.resizeHandle.text = frame.resizeHandle:CreateFontString(nil, "OVERLAY")
  Theme.ApplyTypography(frame.resizeHandle.text, "glyph")
  frame.resizeHandle.text:SetPoint("CENTER", 1, -1)
  frame.resizeHandle.text:SetText("//")
  Theme.SetText(frame.resizeHandle.text, "textMuted")
  frame.resizeHandle:SetScript("OnEnter", function(selfHandle)
    Theme.SetText(selfHandle.text, "accentBright")
  end)
  frame.resizeHandle:SetScript("OnLeave", function(selfHandle)
    Theme.SetText(selfHandle.text, "textMuted")
  end)
  frame.resizeHandle:SetScript("OnMouseDown", function(_, mouseButton)
    if mouseButton ~= "LeftButton" or InCombatLockdown() then
      return
    end
    frame.isResizing = true
    frame:StartSizing("BOTTOMRIGHT")
  end)
  frame.resizeHandle:SetScript("OnMouseUp", function()
    if not frame.isResizing then
      return
    end
    frame:StopMovingOrSizing()
    frame.isResizing = false
    ns.db.ui.window.width = math.floor(frame:GetWidth() + 0.5)
    ns.db.ui.window.height = math.floor(frame:GetHeight() + 0.5)
  end)

  self.frame = frame
  return frame
end

function MainWindow:GetOrCreatePanel(key, aura)
  local panelKey = key == "display" and GetDisplayPanelKey(aura) or panelMap[key]
  if not panelKey then
    return nil
  end
  local panelModule = ns.panels[panelKey]
  if not panelModule then
    return nil
  end
  if not panelModule.frame then
    panelModule:Create(self.frame.content)
  end
  return panelModule
end

function MainWindow:GetOrCreateNewAuraPanel()
  if not ns.ui.NewAuraPanel then
    return nil
  end
  if not ns.ui.NewAuraPanel.frame then
    ns.ui.NewAuraPanel:Create(self.frame.content)
  end
  return ns.ui.NewAuraPanel
end

function MainWindow:HideAllPanels()
  HidePanel(ns.panels.DisplayPanel)
  HidePanel(ns.panels.InterruptTrackerDisplayPanel)
  HidePanel(ns.panels.TriggerPanel)
  HidePanel(ns.panels.ActionsPanel)
  HidePanel(ns.panels.LoadPanel)
  HidePanel(ns.panels.GroupPanel)
  HidePanel(ns.panels.ImportExportPanel)
  if ns.ui.NewAuraPanel and ns.ui.NewAuraPanel.frame then
    ns.ui.NewAuraPanel.frame:Hide()
  end
end

function MainWindow:Refresh()
  if not self.frame then
    return
  end
  self:RefreshSelection()
end

function MainWindow:OpenParent()
  local current = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
  if current and current.parentId and ns.Registry:GetAura(current.parentId) then
    ns.db.ui.selectedAuraId = current.parentId
    ns.db.ui.activeTab = "display"
    MainWindow:RefreshSelection(true)
  end
end

function MainWindow:RefreshList()
  ns.ui.AuraTree:Refresh()
  local loadedCount, totalCount = GetAuraLoadCounts()
  self.frame.sidebarStatus:SetText(string.format("%d of %d auras loaded", loadedCount, totalCount))
  self.frame.listReady = true
end

function MainWindow:RefreshSelection(selectionOnly)
  if not self.frame then
    return
  end

  local editorMode = GetEditorMode()
  local isGlobalImport = editorMode == "global_import"
  local aura = not isGlobalImport and ns.Registry:GetAura(ns.db.ui.selectedAuraId) or nil
  if not aura and not isGlobalImport and ns.Registry:GetOrder()[1] then
    ns.db.ui.selectedAuraId = ns.Registry:GetOrder()[1]
    aura = ns.Registry:GetAura(ns.db.ui.selectedAuraId)
  end
  if not aura and not isGlobalImport and (ns.db.ui.activeTab or "display") ~= "import_export" and editorMode ~= "new_aura" then
    ns.db.ui.editorMode = "new_aura"
    editorMode = "new_aura"
  end

  if selectionOnly == true and self.frame.listReady then
    ns.ui.AuraTree:RefreshHighlight()
  else
    self:RefreshList()
  end

  local hasTrigger = editorMode ~= "new_aura"
    and aura ~= nil
    and aura.kind ~= "group"
    and aura.kind ~= "dynamic_group"
    and aura.kind ~= "interrupt_tracker"
    and aura.triggers
    and GetSelectedAuraTrigger(aura) ~= nil
    and not IsNameplateBuffAura(aura)
  local showPreviewToggle = editorMode ~= "new_aura" and aura ~= nil and aura.kind ~= "interrupt_tracker"
  local selectedTrigger = GetSelectedAuraTrigger(aura)

  self.frame.previewAnimateCheck:SetShown(showPreviewToggle)
  self.frame.previewAnimateCheck:SetChecked(showPreviewToggle and aura and aura.display and aura.display.previewAnimate == true or false)
  self.frame.triggerDebugCheck:SetShown(hasTrigger)
  self.frame.triggerDebugCheck:SetChecked(hasTrigger and selectedTrigger and selectedTrigger.debug == true or false)
  self.frame.removeFromGroupButton:SetShown(editorMode ~= "new_aura" and aura ~= nil and aura.parentId ~= nil)
  local isGroup = aura and (aura.kind == "group" or aura.kind == "dynamic_group")
  local showAddToGroup = editorMode ~= "new_aura" and aura ~= nil and aura.parentId == nil and not isGroup
  self.frame.addToGroupDropdown:SetShown(showAddToGroup)
  if showAddToGroup then
    UIDropDownMenu_SetSelectedValue(self.frame.addToGroupDropdown, nil)
    UIDropDownMenu_SetText(self.frame.addToGroupDropdown, "Add to Group")
    Theme.StyleDropdown(self.frame.addToGroupDropdown, "secondary")
  end

  local showHeaderTools = editorMode ~= "new_aura" and not isGlobalImport and aura ~= nil
  local tools = ns.ui.EditorTools
  if tools.frame then tools.frame:Hide() end
  if tools.selectedId ~= ns.db.ui.selectedAuraId then
    tools.selectedId = ns.db.ui.selectedAuraId
    tools.ratio = nil
  end
  local parent = aura and aura.parentId and ns.Registry:GetAura(aura.parentId)
  self.frame.hasParent = showHeaderTools and parent ~= nil
  if parent then self.frame.parentLink:SetText("< " .. (parent.name or "Group")) end
  self.frame.toolsButton:SetShown(showHeaderTools)
  ApplyHeaderMode(self.frame, editorMode == "new_aura")
  if self.frame.narrow and editorMode ~= "config" then
    self.frame.sidebar:Hide()
  end
  self.frame.settingsSearch:SetShown(showHeaderTools)

  self:HideAllPanels()

  if editorMode == "new_aura" then
    self.frame.editorTitle:SetText("Create a New Aura")
    self.frame.editorSubtitle:SetText("Choose a starting point, then tailor every detail.")
    self.frame.editorDivider:Show()
    for _, tab in pairs(self.frame.tabs) do
      tab:Hide()
    end

    local newAuraPanel = self:GetOrCreateNewAuraPanel()
    if newAuraPanel and newAuraPanel.frame then
      newAuraPanel.frame:Show()
      if newAuraPanel.Refresh then
        newAuraPanel:Refresh()
      end
    end
    return
  end

  if isGlobalImport then
    self.frame.editorTitle:SetText("Import Auras")
    self.frame.editorSubtitle:SetText("Paste and review a PopAuras package without tying it to a selected aura.")
  elseif aura then
    self.frame.editorTitle:SetText(aura.name or "Aura Configuration")
    self.frame.editorSubtitle:SetText(GetAuraKindLabel(aura) .. "  /  " .. tools:LoadReason(aura))
  else
    self.frame.editorTitle:SetText("Import & Export")
    self.frame.editorSubtitle:SetText("Move PopAuras configurations between characters and players.")
  end
  self.frame.editorDivider:Show()

  if ns.db.ui.activeTab == "actions" then ns.db.ui.activeTab = "display" end
  for key, tab in pairs(self.frame.tabs) do
    if ShouldShowTab(aura, key) then
      tab:Show()
      local active = (ns.db.ui.activeTab or "display") == key
      Theme.StyleTab(tab, active)
    else
      tab:Hide()
      if ns.db.ui.activeTab == key then
        ns.db.ui.activeTab = aura and "display" or "import_export"
      end
    end
  end

  LayoutTabs(self.frame, aura)

  local activeKey = ns.db.ui.activeTab or "display"
  if not aura and activeKey ~= "import_export" then
    activeKey = "import_export"
    ns.db.ui.activeTab = activeKey
  end

  local activePanel = self:GetOrCreatePanel(activeKey, aura)
  if activePanel and activePanel.frame then
    local activeFrame = activePanel.host or activePanel.frame
    activeFrame:Show()
    if aura or activeKey == "import_export" then
      activePanel:Refresh(aura)
    end
  end
end

function MainWindow:OpenNewAuraPicker()
  if ns.ui.ArrangeMode and ns.ui.ArrangeMode:IsActive() then ns.ui.ArrangeMode:Finish(false, false) end
  if not self.frame then
    self:Create()
  end
  ResetWindowPosition(self.frame)
  ns.db.ui.editorMode = "new_aura"
  if not self.frame:IsShown() then
    self.frame:Show()
  end
  self:Refresh()
end

function MainWindow:OpenGlobalImport()
  if ns.ui.ArrangeMode and ns.ui.ArrangeMode:IsActive() then ns.ui.ArrangeMode:Finish(false, false) end
  if not self.frame then
    self:Create()
  end
  ResetWindowPosition(self.frame)
  ns.db.ui.editorMode = "global_import"
  ns.db.ui.activeTab = "import_export"
  ns.db.ui.selectedAuraId = nil
  if not self.frame:IsShown() then
    self.frame:Show()
  end
  self:Refresh()
end

function MainWindow:Toggle()
  if ns.ui.ArrangeMode and ns.ui.ArrangeMode:IsActive() then
    ns.ui.ArrangeMode:Finish(false, true)
    return
  end
  if not self.frame then
    self:Create()
  end
  if self.frame:IsShown() then
    self.frame:Hide()
  else
    ResetWindowPosition(self.frame)
    self.frame:Show()
    self:Refresh()
  end
end

function MainWindow:IsOpen()
  return self.frame and self.frame:IsShown()
end
