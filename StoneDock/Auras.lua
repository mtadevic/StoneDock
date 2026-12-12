local _, SD = ...

function SD:ConfigurePlayerAuras(layout, geometry)
    local E,A,I=Enum.EditModeSystem,Enum.EditModeAuraFrameSetting,Enum.EditModeAuraFrameSystemIndices
    if not A or not I then return false end
    local H=self.UnitLayoutHelpers
    local g=geometry or self:GetGeometry()
    local changed=false
    for _,spec in ipairs({{I.BuffFrame,"BOTTOMLEFT","TOPLEFT",10,A.IconLimitBuffFrame,Enum.AuraFrameIconWrap.Up},
        {I.DebuffFrame,"TOPLEFT","BOTTOMLEFT",-10,A.IconLimitDebuffFrame,Enum.AuraFrameIconWrap.Up}}) do
        local info=H.find(layout,E.AuraFrame,spec[1])
        if info then
            info.anchorInfo={point=spec[2],relativeTo="PlayerFrame",relativePoint=spec[3],offsetX=0,offsetY=spec[4]*g.scale}
            info.anchorInfo2=nil info.isInDefaultPosition=false
            H.setting(info,A.Orientation,Enum.AuraFrameOrientation.Horizontal)
            H.setting(info,A.IconDirection,Enum.AuraFrameIconDirection.Right)
            H.setting(info,A.IconWrap,spec[6])
            H.setting(info,A.IconSize,60*g.scale)
            H.setting(info,A.IconPadding,5)
            H.setting(info,spec[5],10)
            if g.variant=="adept" then
                local y=g.base.h+8*g.density+(spec[1]==I.BuffFrame and 50 or 8)
                info.anchorInfo={point="BOTTOMLEFT",relativeTo="UIParent",relativePoint="BOTTOMLEFT",offsetX=(g.menuDrawer.x+8)*g.scale,offsetY=y*g.scale}
                H.setting(info,A.IconSize,40*g.scale)
                H.setting(info,A.IconPadding,2)
            end
            changed=true
        end
    end
    return changed
end

function SD:ApplySessionLayout(force)
    if self.layoutWriteBusy or self.featureBusy or not self.db or not self.db.enabled or self:IsBusy() or not self:IsOurLayoutActive() then return false end
    local stamp=self.layoutName=="Adept" and "adept-aura-window-2" or "rows-auras-1"
    if not force and StoneDockCharDB.featureLayout==stamp then return true end
    local full=self:GetFullLayouts()
    if not full then return false end
    local layout=full.layouts[full.activeLayout]
    local H,U,S=self.UnitLayoutHelpers,Enum.EditModeUnitFrameSystemIndices,Enum.EditModeUnitFrameSetting
    -- Keep a reviewable native backup before the first group/aura migration.
    if not StoneDockCharDB.preFeatureLayout then StoneDockCharDB.preFeatureLayout=SD.Copy(layout) end
    if self.db.arrangeGroups then
        local party=H.find(layout,Enum.EditModeSystem.UnitFrame,U.Party)
        local raid=H.find(layout,Enum.EditModeSystem.UnitFrame,U.Raid)
        H.setting(party,S.UseRaidStylePartyFrames,1)
        H.setting(party,S.UseHorizontalGroups,1)
        H.setting(raid,S.RaidGroupDisplayType,Enum.RaidGroupDisplayType.SeparateGroupsVertical)
    end
    if self.db.attachPlayerAuras then self:ConfigurePlayerAuras(layout) end
    self.featureBusy=true
    local ok=self:Run("Apply group rows and player auras",function() self:SaveAndRefreshLayout(full,full.activeLayout) end)
    if ok then
        StoneDockCharDB.featureLayout=stamp
        self:InstallRaidSplitHook() self:QueueRaidSplit()
    end
    self.featureBusy=nil
    return ok
end
SD:On("PLAYER_REGEN_ENABLED",function() SD:ApplySessionLayout() end)
