local _, SD = ...
local pending
-- Skin only the native decorative frame; preserve checked, hover, proc and cooldown regions.
local nativeArt=setmetatable({}, {__mode="k"})
function SD:SkinNativeBarButton(button,show)
    if InCombatLockdown() then self.softBarArtAfterCombat=true return end
    local state=nativeArt[button]
    if not state and not show then return end
    if not state then
        state={regions={}} nativeArt[button]=state
        local media="Interface\\AddOns\\StoneDock\\Media\\"
        state.seat=button:CreateTexture(nil,"BACKGROUND",nil,-8)
        state.seat:SetTexture(media.."AdeptButtonSeat.tga")
        state.bezel=button:CreateTexture(nil,"ARTWORK",nil,2)
        state.bezel:SetTexture(media.."AdeptButtonBezel.tga")
        local function changed()
            if state.active then SD:SkinNativeBarButton(button,true) end
        end
        for _,method in ipairs({"SetNormalTexture","SetNormalAtlas"}) do
            if button[method] and hooksecurefunc then hooksecurefunc(button,method,changed) end
        end
    end
    state.active=show
    if show then
        local pad=button.stoneDockUtilityBorder and math.max(1,math.min(4,button:GetWidth()*.16)) or 4
        if state.pad~=pad then
            state.pad=pad
            for _,region in ipairs({state.seat,state.bezel}) do
                region:ClearAllPoints()
                region:SetPoint("TOPLEFT",button,"TOPLEFT",-pad,pad)
                region:SetPoint("BOTTOMRIGHT",button,"BOTTOMRIGHT",pad,-pad)
            end
        end
    end
    state.seat:SetShown(not not show) state.bezel:SetShown(not not show)
    local name=button.GetName and button:GetName()
    local icon=button.icon or button.Icon or (name and _G[name.."Icon"])
    if show and icon and icon.AddMaskTexture and button.CreateMaskTexture then
        if not state.mask then
            state.mask=button:CreateMaskTexture(nil,"ARTWORK")
            state.mask:SetTexture("Interface\\AddOns\\StoneDock\\Media\\AdeptButtonMask.tga")
        end
        if state.icon~=icon then
            if state.icon and state.icon.RemoveMaskTexture then state.icon:RemoveMaskTexture(state.mask) end
            icon:AddMaskTexture(state.mask) state.icon=icon
        end
        state.mask:ClearAllPoints() state.mask:SetAllPoints(icon)
    elseif not show and state.icon then
        if state.icon.RemoveMaskTexture then state.icon:RemoveMaskTexture(state.mask) end
        state.icon=nil
    end
    if show then
        local function suppress(region)
            if not region or not region.SetAlpha then return end
            if state.regions[region]==nil then state.regions[region]=region:GetAlpha() end
            region:SetAlpha(0)
        end
        suppress(button.GetNormalTexture and button:GetNormalTexture())
        suppress(button.NormalTexture) suppress(button.NormalTexture2) suppress(button.SlotArt) suppress(button.SlotBackground)
        local name=button.GetName and button:GetName()
        if name then suppress(_G[name.."NormalTexture"]) suppress(_G[name.."NormalTexture2"]) end
    else
        for region,alpha in pairs(state.regions) do region:SetAlpha(alpha) end
        state.regions={}
    end
end
function SD:FitItemCooldown(button)
    local cooldown=button and button.cooldown
    if not cooldown then return end
    if cooldown.GetCountdownFontString then
        local font=cooldown:GetCountdownFontString()
        if font then
            font:SetFont("Fonts\\ARIALN.TTF",math.max(6,math.min(10,button:GetWidth()*.45)),"OUTLINE")
            font:SetWordWrap(false) font:ClearAllPoints() font:SetPoint("CENTER",button,"CENTER",0,0)
        end
    end

end
function SD:RefreshSoftBarBorders()
    if self.IsWorldTransitioning and self:IsWorldTransitioning() then return false end
    if InCombatLockdown() then self.softBarArtAfterCombat=true return end
    self.softBarArtAfterCombat=nil
    local show=self.db and self.db.enabled and self.layoutName=="Adept" and self:IsOurLayoutActive() and not self.editing
    local wanted={}
    for _,name in ipairs({"MainActionBar","MultiBarBottomLeft","MultiBarBottomRight","MultiBarRight","MultiBarLeft",
        "MultiBar5","MultiBar6","MultiBar7","StanceBar","PetActionBar","PossessActionBar"}) do
        local bar=_G[name]
        for _,button in ipairs(bar and bar.actionButtons or {}) do wanted[button]=true self:SkinNativeBarButton(button,show) end
    end
    for _,prefix in ipairs({"ActionButton","MultiBarBottomLeftButton","MultiBarBottomRightButton","MultiBarRightButton","MultiBarLeftButton",
        "MultiBar5Button","MultiBar6Button","MultiBar7Button","PetActionButton","StanceButton","PossessButton"}) do
        for i=1,12 do local button=_G[prefix..i] if button then wanted[button]=true self:SkinNativeBarButton(button,show) end end
    end
    for button in pairs(nativeArt) do
        if (not wanted[button] and not button.stoneDockUtilityBorder) or not show then self:SkinNativeBarButton(button,false) end
    end

end
local function queue()
    if pending then return end pending=true
    C_Timer.After(0,function()pending=nil if SD.db then SD:RefreshSoftBarBorders() end end)
end
SD:On("PET_BAR_UPDATE",queue)
SD:On("UPDATE_SHAPESHIFT_FORMS",queue)
SD:On("PLAYER_REGEN_ENABLED",function()if SD.softBarArtAfterCombat then queue()end end)

SD:On("ACTIONBAR_SLOT_CHANGED",queue)
