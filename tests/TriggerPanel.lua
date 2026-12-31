-- Lua 5.1. Exercise the real trigger panel with lightweight widget doubles.
local function noop() end
local methods = {}
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end
function methods:SetHeight(h) self.height = h end
function methods:Show() self.visible = true end
function methods:Hide() self.visible = false end
function methods:SetShown(v) self.visible = v end
function methods:IsShown() return self.visible end
function methods:SetPoint(...) self.points[#self.points + 1] = {...} end
function methods:GetPoint(i) return unpack(self.points[i]) end
function methods:GetNumPoints() return #self.points end
function methods:ClearAllPoints() self.points = {} end
function CreateFrame()
  return setmetatable({points={}, visible=true}, {__index=function(_, key)
    if methods[key] then return methods[key] end
    if key:match("^Set") or key=="HookScript" or key=="EnableMouse" then return noop end
  end})
end
methods.CreateTexture = CreateFrame
methods.CreateFontString = CreateFrame
local frames = setmetatable({}, {__index=function(_, key)
  if key:match("^Style") then return noop end
  return function(_, title)
    local w = CreateFrame()
    w.Text, w.title, w.text = CreateFrame(), CreateFrame(), title
    return w
  end
end})
function frames.CreateScrollPanel() return CreateFrame(), CreateFrame(), CreateFrame() end
UIDropDownMenu_Initialize, UIDropDownMenu_SetSelectedValue = noop, noop
UIDropDownMenu_SetText, UIDropDownMenu_GetSelectedValue = methods.SetText, noop
C_Spell = {GetSpellName=function(id) if id == 113656 then return "Fists of Fury" end end}
local ns = {panels={}, ui={}, db={ui={}}, util={Frames=frames,
  Theme=setmetatable({}, {__index=function() return noop end})},
  CooldownManager={FindCooldownIDForSpellID=noop}, SafeValues={String=function(_,s) return s end}}
assert(loadfile("Options/UI/Inline.lua"))("PopAuras", ns)
assert(loadfile("Options/UI/Panels/TriggerPanel.lua"))("PopAuras", ns)
local panel = ns.panels.TriggerPanel
panel:Create(CreateFrame())
local f = panel.frame
local trigger = {type="spell_cooldown", spellId=113656, cooldownMatch="cooldown", manualCooldown=0}
local bar = {id="fof", name="FoF", kind="bar", triggers={trigger}, display={}}
panel:Refresh(bar)
assert(f.inlineHeight and f.inlineHeight < 400)
assert(f.typeLabel.text=="Source" and not f.triggerSelectDropDown.visible)
assert(f.typeLabel.points[1][2]==f.addTriggerButton.points[1][2])
assert(f.argInput.text=="113656" and f.resolvedLabel.text:find("Fists of Fury"))
assert(f.manualCooldownInput.visible and f.manualCooldownInput.text=="0")
assert(f.ruleSummary.visible and f.ruleSummary.text=="Show FoF when Fists of Fury is on cooldown.")
assert(not f.viewDisplay and f.addTriggerButton.text=="add" and f.inlineRows[4].title.title.text=="MATCH RULES")
trigger.cooldownMatch="ready"
panel:Refresh(bar)
assert(f.ruleSummary.text=="Show FoF when Fists of Fury is ready.")
bar.triggers[2]={type="item_cooldown", itemId=123}
ns.db.ui.selectedTriggerIndex=2
panel:Refresh(bar)
assert(f.triggerSelectDropDown.visible and f.removeTriggerButton.visible and f.opDropDown.visible)
assert(not f.manualCooldownInput.visible and f.inlineRows[1].title.title.text=="TRIGGER 2")
ns.db.ui.selectedTriggerIndex=1
bar.triggers[2]=nil
panel:Refresh(bar)
assert(not f.opDropDown.visible and f.manualCooldownInput.visible)
print("FoF panel, ready mode, multi-trigger selection and return passed")

assert(f.typeLabel.points[1][2] == f.argInput.points[1][2])
assert(f.typeDropDown.points[1][3] == "CENTER" and f.argInput.points[1][3] == "RIGHT")
assert(f.cooldownMatchLabel.points[1][2] == f.manualCooldownInput.points[1][2])
bar.triggers[1] = {type="aura", unit="group", spellId=8936}
panel:Refresh(bar)
assert(f.auraUnitLabel.points[1][2] == f.auraTypeLabel.points[1][2])
assert(f.auraFilterLabel.points[1][2] == f.auraRangeLabel.points[1][2])
bar.triggers[1].unit="player"
panel:Refresh(bar)
assert(not f.auraRangeLabel.visible and f.auraAliveOnlyCheck.points[1][2]==f.auraFilterLabel.points[1][2])
print("Two-column spell, group and player trigger layouts passed")

-- Drive the actual Load layout with both a short and a tall specialization list.
assert(loadfile("Options/UI/Panels/LoadPanel.lua"))("PopAuras",ns)
local load = ns.panels.LoadPanel
local form = {classChecks={}, specChecks={}, talentCells={CreateFrame(),CreateFrame()},
  savedLoadoutCells={CreateFrame(),CreateFrame(),CreateFrame(),CreateFrame()}}
load.frame=form
for key in ([[
  classHeader diagnosis classToggle classSection specHeader specSection specToggle
  talentHeader talentEnabledCheck talentPickerButton talentDivider talentGear talentHint
  savedLoadoutHeader savedLoadoutDivider savedLoadoutEnabledCheck savedLoadoutToggleHint
  savedLoadoutModeLabel savedLoadoutModeDropDown savedLoadoutCaptureButton savedLoadoutPickerButton
  savedLoadoutHint featureDisabledNotice combatHeader visibilityHeader loadDetails combatInlineLabel
  combatDropDown visibilitySection levelLabel levelInput instanceTypeLabel instanceTypeDropDown
  instanceIdLabel instanceIdInput encounterIdLabel encounterIdInput equippedItemLabel equippedItemInput
  equippedItemResolved instanceInfoRoot content scroll
]]):gmatch("%S+") do form[key]=CreateFrame() end
form.classHeader.title=CreateFrame()
function UnitClass() return "Mage","MAGE" end
function methods:GetHeight() return self.height or 100 end
methods.GetTop,methods.GetBottom=noop,noop
function frames.LayoutChipFlow(container,chips,width)
  container.flowWidth=width
  container:SetHeight(container==form.classSection and 110 or #chips*20)
  return container.height
end
local orb={load={classes={DRUID=true},specs={}}}
load:RefreshSpecSection(orb)
assert(form.classSection.flowWidth==336 and form.specSection.flowWidth==336)
assert(form.classSection.height==110 and form.specSection.height==80)
assert(form.talentEnabledCheck.points[1][2]==form.talentCells[1])
assert(form.savedLoadoutEnabledCheck.points[1][2]==form.talentCells[2])
orb.load.classes.MONK=true
orb.load.savedLoadoutMode="only"
load:RefreshSpecSection(orb)
assert(form.classSection.height==140 and form.loadDetails.points[1][2]==form.savedLoadoutCells[3])
orb.load.classes={}
load:RefreshSpecSection(orb)
assert(not form.specSection.visible and form.classSection.flowWidth==700)
print("Load columns, wrapping, talent layouts and no-class state passed")
