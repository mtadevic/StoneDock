local _, SD = ...
function SD:ConfigurePetLayout(layout)
    if not self.db.dockPet then return end
    local H=self.UnitLayoutHelpers
    local info=H.find(layout,Enum.EditModeSystem.UnitFrame,Enum.EditModeUnitFrameSystemIndices.Pet)
    if not info then return end
    info.anchorInfo={point="BOTTOMRIGHT",relativeTo="PlayerFrame",relativePoint="BOTTOMLEFT",offsetX=self.db.petOffsetX*self:GetGeometry().scale,offsetY=self.db.petOffsetY*self:GetGeometry().scale}
    info.anchorInfo2=nil info.isInDefaultPosition=false
    H.setting(info,Enum.EditModeUnitFrameSetting.FrameSize,self.db.petScale*self:GetGeometry().scale)
end
function SD:ApplyPetLayout()
    if self:IsBusy() or not self:IsOurLayoutActive() then return false end
    local full=self:GetFullLayouts() if not full then return false end
    local layout=full.layouts[full.activeLayout]
    local info=self.UnitLayoutHelpers.find(layout,Enum.EditModeSystem.UnitFrame,Enum.EditModeUnitFrameSystemIndices.Pet)
    local before=SD.Copy(info)
    self:ConfigurePetLayout(layout)
    if SD.Equal(before,info)then return true end
    local ok=self:Run("Dock pet frame",function()self:SaveAndRefreshLayout(full,full.activeLayout)end)
    if ok then self:CaptureProfile() end
    return ok
end
local function initializePetDocking()
    SD.petDockAfterCombat = nil
    if not SD.db.dockPet then return end
    if InCombatLockdown() then
        SD.petDockAfterCombat = true
    elseif not SD:IsBusy() then
        SD:ApplyPetLayout()
    end
end
SD:On("PLAYER_LOGIN",function()
    C_Timer.After(3,function() SD:Run("Initialize pet docking",initializePetDocking) end)
end)
SD:On("PLAYER_REGEN_ENABLED",function()
    if SD.petDockAfterCombat then initializePetDocking() end
end)
