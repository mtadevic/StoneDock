local _, SD = ...
SD.moduleDefinitions={
 {key="enabled",label="Adept dashboard",description="Master visibility for the dock, item row and health/resource display."},
 {key="showInfo",label="Dashboard information",description="Status, readiness, Journey and Company information."},
 {key="showHUD",label="Curved health/resource HUD",description="The optional curved player display."},
 {key="showUtility",label="Trinkets & consumable row",description="Secure item buttons and their flyouts."},
 {key="stoneUnits",label="Unit-frame stone trim",description="Decorative edges on native group frames."},
 {key="arrangeGroups",label="Group-frame arrangement",description="Automatically seat party/raid cells in the grooves."},
 {key="splitRaid",label="Split raid banks",description="Distribute raid groups across the map."},
 {key="dockPet",label="Pet-frame docking",description="Keep the pet frame attached beside the player."},
 {key="attachPlayerAuras",label="Player aura arrangement",description="Place native buffs and debuffs in a window above At a Glance."},
 {key="arrangeUtility",label="Bag/menu docking",description="Automatically arrange bag windows and interface controls."},
 {key="fadeUI",label="Dashboard combat fading",description="Use your configured out-of-combat opacity."},
 {key="fadeHUD",label="HUD combat fading",description="Separate fading for the curved HUD."},
 {key="profiles",flag=true,label="Profiles & layout snapshots",description="Automatic spec settings and named recovery snapshots."},
 {key="positioning",flag=true,label="Positioning editor",description="Draggable handles and sizing controls."},
 {key="session",flag=true,label="Session tracker",description="Gold, XP and play-session statistics."},
 {key="readiness",flag=true,label="Readiness checklist",description="Gear, bags and consumable preparation."},
 {key="waypoints",flag=true,label="Waypoint desk",description="Coordinates, saved locations and native navigation."},
 {key="quests",flag=true,label="Quest notebook",description="Tracked quests, objectives and map shortcuts."},
 {key="gatheringEnabled",label="Gathering & fishing",description="Track catches and materials in the Expedition tab."},
}
function SD:IsModuleEnabled(key)
    return self.db and (not self.db.moduleFlags or self.db.moduleFlags[key]~=false)
end
function SD:SetModule(key,enabled)
    if InCombatLockdown() then SD.Print("Change modules after combat.")return false end
    local definition
    for _,entry in ipairs(self.moduleDefinitions)do if entry.key==key then definition=entry break end end
    if not definition then return false end
    if definition.flag then self.db.moduleFlags[key]=enabled else self.db[key]=enabled end
    if key=="profiles"and enabled then self:ActivateCharacterProfile()end
    if key=="session"and enabled then self:ResetSession()end
    if key=="dockPet"then if enabled then self:ApplyPetLayout()else self:DetachPetFrame()end end
    if key=="attachPlayerAuras"then if enabled then self:ApplySessionLayout(true)else self:RestoreOriginalAuras()end end
    if key=="arrangeUtility"and enabled then self:AlignLayout()end
    if (key=="gatheringEnabled" or key=="enabled") and not enabled then self:StopGathering() end
    if key=="gatheringEnabled" and enabled then self:UpdatePoleFishing() end
    self:RefreshPanels()
    if key=="arrangeGroups"or key=="splitRaid"then
        if CompactRaidFrameContainer and CompactRaidFrameContainer.TryUpdate then CompactRaidFrameContainer:TryUpdate()end
        if CompactPartyFrame and CompactPartyFrame.UpdateLayout then CompactPartyFrame:UpdateLayout()end
        self:QueueRaidSplit()
    end
    return true
end
function SD:RestoreOriginalAuras()
    local backup=StoneDockCharDB.preFeatureLayout
    if not backup or not self:IsOurLayoutActive()then return end
    local full=self:GetFullLayouts()if not full then return end
    local layout=full.layouts[full.activeLayout]local changed=false
    for i,info in ipairs(layout.systems)do
        if info.system==Enum.EditModeSystem.AuraFrame then
            local original=self.UnitLayoutHelpers.find(backup,info.system,info.systemIndex)
            if original and not SD.Equal(original,info)then layout.systems[i]=SD.Copy(original)changed=true end
        end
    end
    if changed then self:SaveAndRefreshLayout(full,full.activeLayout)self:CaptureProfile()end
end
function SD:DetachPetFrame()
    if not PetFrame or not PetFrame.GetRect or not self:IsOurLayoutActive()then return end
    local x,y=PetFrame:GetRect()if not x or not y then return end
    local full=self:GetFullLayouts()if not full then return end
    local info=self.UnitLayoutHelpers.find(full.layouts[full.activeLayout],Enum.EditModeSystem.UnitFrame,Enum.EditModeUnitFrameSystemIndices.Pet)
    if not info then return end
    local scale=PetFrame:GetEffectiveScale()/UIParent:GetEffectiveScale()
    self.UnitLayoutHelpers.anchor(info,"BOTTOMLEFT","BOTTOMLEFT",x*scale,y*scale)
    self:SaveAndRefreshLayout(full,full.activeLayout)self:CaptureProfile()
end
