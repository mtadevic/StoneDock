local _, SD = ...

-- Frame coordinates are expressed in each frame's effective scale. Normalize
-- them before comparing Blizzard controls with the design canvas.
local function readableNumber(value)
    return (not issecretvalue or not issecretvalue(value)) and type(value)=="number"
end

local function rootRect(frame)
    if not frame or not frame.GetRect then return end
    local x, y, w, h = frame:GetRect()
    if not (readableNumber(x) and readableNumber(y) and readableNumber(w) and readableNumber(h)) then return end
    local scale, rootScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (readableNumber(scale) and readableNumber(rootScale) and rootScale > 0) then return end
    local factor = scale / rootScale
    return x * factor, y * factor, w * factor, h * factor
end

local function union(frames)
    local left, bottom, right, top
    for _, frame in ipairs(frames) do
        if frame and frame:IsShown() then
            local x, y, w, h = rootRect(frame)
            if x and w > 0 and h > 0 then
                left = left and math.min(left, x) or x
                bottom = bottom and math.min(bottom, y) or y
                right = right and math.max(right, x + w) or x + w
                top = top and math.max(top, y + h) or y + h
            end
        end
    end
    if left then return (left + right) / 2, (bottom + top) / 2, right-left, top-bottom end
end

local function bagButtons()
    local frames = {}
    if MainMenuBarBagManager and MainMenuBarBagManager.EnumerateBagButtons then
        for _, button in MainMenuBarBagManager:EnumerateBagButtons() do table.insert(frames, button) end
    elseif MainMenuBarBackpackButton then
        table.insert(frames, MainMenuBarBackpackButton)
    end
    if BagBarExpandToggle then table.insert(frames, BagBarExpandToggle) end
    return frames
end

-- Forever's native tracking bars start at 1192 units, and their Edit Mode
-- slider cannot shrink them far enough for a dashboard well. Resize the
-- existing native containers and their native contents; never replace XP data.
function SD:FitTrackingBars()
    if self.IsWorldTransitioning and self:IsWorldTransitioning() then return false end
    if self.trackingFitBusy or InCombatLockdown() then return end
    local _,_,_,interface=GetBuildInfo()
    if interface~=16001 then return end
    if self.editing or (EditModeManagerFrame and EditModeManagerFrame:IsShown()) then return end
    local active=self.db and self.db.enabled and self.db.arrangeUtility and self:IsOurLayoutActive()
    local g=active and self:GetGeometry()
    self.trackingWidths=self.trackingWidths or {}
    self.trackingFitBusy=true
    local ok,err=pcall(function()
        for i,frame in ipairs({MainStatusTrackingBarContainer,SecondaryStatusTrackingBarContainer}) do
            local previous=self.trackingWidths[frame]
            local width
            if active then
                local well=g.trackingWell or (i==1 and g.leftWell or g.rightWell)
                local factor=frame:GetEffectiveScale()/UIParent:GetEffectiveScale()
                width=(well.w-26)*g.scale/factor
                if not previous then previous={original=frame:GetWidth()}self.trackingWidths[frame]=previous end
                previous.fitted=width
            elseif previous then
                if math.abs(frame:GetWidth()-previous.fitted)<0.25 then width=previous.original end
                self.trackingWidths[frame]=nil
            end
            if width and math.abs(frame:GetWidth()-width)>0.25 then
                frame:SetWidth(width)
                if frame.ResizeContainerBars then frame:ResizeContainerBars() end
                if frame.UpdateDividers and frame.GetExpectedSegments then frame:UpdateDividers(frame:GetExpectedSegments()) end
            end
            if width and frame.BarFrameTexture and math.abs(frame.BarFrameTexture:GetWidth()-width)>0.25 then
                frame.BarFrameTexture:SetWidth(width)
            end
        end
    end)
    self.trackingFitBusy=nil
    if not ok then self:ReportError("Fit tracking bars",err) end
end

-- Fit the rendered native controls after Blizzard applies its clamped sliders.
function SD:FitNativeControlSizes()
    if self.IsWorldTransitioning and self:IsWorldTransitioning() then return false end
    if InCombatLockdown() then self.nativeFitAfterCombat=true return end
    local enabled=self.db and self.db.enabled and not self.editing
        and not (EditModeManagerFrame and EditModeManagerFrame:IsShown()) and self:IsOurLayoutActive()
    self.nativeControlScales=self.nativeControlScales or {}
    local wanted={}
    local g=enabled and self:GetGeometry()
    local function fit(frame,frames,width,height,visibleArt)
        if not frame then return end
        wanted[frame]=true
        local _,_,w,h=union(frames)
        if visibleArt and self.GetVisibleArtworkBounds then
            local bounds=self:GetVisibleArtworkBounds(frame)
            if bounds then w,h=bounds.w,bounds.h end
        end
        if not w or w<=0 or h<=0 then return end
        local ratio=math.min(width/w,height/h)
        local scale=frame:GetScale()*ratio
        if math.abs(ratio-1)<.002 then return end
        local saved=self.nativeControlScales[frame]
        if not saved then saved={original=frame:GetScale()} self.nativeControlScales[frame]=saved end
        frame:SetScale(scale)
        saved.fitted=scale
    end
    if enabled then
        local bars={MainActionBar,MultiBarBottomLeft,MultiBarBottomRight,MultiBarRight,MultiBarLeft}
        for i,spec in ipairs(g.bars) do
            local bar=bars[spec.index or i]
            local count,rows=spec.icons or 12,spec.rows or 1
            local columns=math.ceil(count/rows)
            local size=spec.iconSize or (spec.iconPercent and 45*spec.iconPercent/100*g.density)
            local padding=spec.iconPadding or 2
            local well=i<=2 and g.leftWell or g.rightWell
            local width=size and (columns*size+(columns-1)*padding) or (well.w-22)
            local height=size and (rows*size+(rows-1)*padding) or (well.h/2-4)
            if bar then fit(bar,bar.actionButtons or {bar},width*g.scale,height*g.scale) end
        end
        if self.db.arrangeUtility then
            if g.variant=="adept" then
                for _,spec in ipairs({{StanceBar,g.auxLeft},{PetActionBar,g.auxRight},{PossessActionBar,g.auxRight}}) do
                    local frame,well=spec[1],spec[2]
                    if frame and well then fit(frame,frame.actionButtons or {frame},(well.w-12)*g.scale,well.h*g.scale,true) end
                end
            end
            fit(MicroMenu,{MicroMenu},(g.menuDrawer.w-16)*g.scale,(g.menuDrawer.h-4)*g.scale)
            fit(BagsBar,bagButtons(),(g.bagDrawer.w-16)*g.scale,(g.bagDrawer.h-4)*g.scale)
        end
    end
    for frame,saved in pairs(self.nativeControlScales) do
        if not wanted[frame] then
            if not saved.fitted or math.abs(frame:GetScale()-saved.fitted)<.001 then frame:SetScale(saved.original) end
            self.nativeControlScales[frame]=nil
        end
    end
    self.nativeFitAfterCombat=nil
end

function SD:PrecisionAlign(bagsOnly)
    if self.IsWorldTransitioning and self:IsWorldTransitioning() then return false end
    if InCombatLockdown() or self.editing or not self:IsOurLayoutActive() then return end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return end
    self:FitNativeControlSizes()
    local full = self:GetFullLayouts()
    if not full then return end
    local index = full.activeLayout
    local layout = full.layouts[index]
    local g = self:GetGeometry()
    local changed = false
    local function correct(system, systemIndex, frames, targetX, targetY)
        local x, y = union(frames)
        if not x then return end
        local dx, dy = targetX - x, targetY - y
        if math.abs(dx) < 0.25 and math.abs(dy) < 0.25 then return end
        for _, info in ipairs(layout.systems) do
            if info.system == system and (systemIndex == nil or info.systemIndex == systemIndex) then
                info.anchorInfo.offsetX = info.anchorInfo.offsetX + dx
                info.anchorInfo.offsetY = info.anchorInfo.offsetY + dy
                changed = true
                break
            end
        end
    end
    if not bagsOnly then
        -- Primary banks have explicit dashboard destinations. Never accumulate
        -- corrections from stale native geometry while a saved layout applies.
        for _,spec in ipairs(g.bars) do
            for _,info in ipairs(layout.systems) do
                if info.system==Enum.EditModeSystem.ActionBar and info.systemIndex==spec.index then
                    local anchor={point="CENTER",relativeTo="UIParent",relativePoint="BOTTOMLEFT",
                        offsetX=spec.x*g.scale,offsetY=spec.y*g.scale}
                    local previous=info.anchorInfo or {}
                    if previous.point~=anchor.point or previous.relativeTo~=anchor.relativeTo
                        or previous.relativePoint~=anchor.relativePoint or info.anchorInfo2 or info.isInDefaultPosition
                        or math.abs((previous.offsetX or 0)-anchor.offsetX)>.25
                        or math.abs((previous.offsetY or 0)-anchor.offsetY)>.25 then
                        info.anchorInfo=anchor info.anchorInfo2=nil info.isInDefaultPosition=false
                        changed=true
                    end
                    break
                end
            end
        end
        if self.db.arrangeUtility then
            -- Follow the upper banks through native relative anchors. This keeps
            -- auxiliary controls attached when primary rows swap or scale changes.
            for _,spec in ipairs(self:GetAdeptAuxiliaryAnchors(g)) do
                for _,info in ipairs(layout.systems) do
                    if info.system==Enum.EditModeSystem.ActionBar and info.systemIndex==spec.index then
                        local anchor={point=spec.point,relativeTo=spec.relativeTo,relativePoint=spec.relativePoint,
                            offsetX=spec.x*g.scale,offsetY=spec.y*g.scale}
                        local previous=info.anchorInfo or {}
                        if previous.point~=anchor.point or previous.relativeTo~=anchor.relativeTo
                            or previous.relativePoint~=anchor.relativePoint or info.anchorInfo2 or info.isInDefaultPosition
                            or math.abs((previous.offsetX or 0)-anchor.offsetX)>.25
                            or math.abs((previous.offsetY or 0)-anchor.offsetY)>.25 then
                            info.anchorInfo=anchor info.anchorInfo2=nil info.isInDefaultPosition=false changed=true
                        end
                        break
                    end
                end
            end
        end
        correct(Enum.EditModeSystem.Minimap, nil, { Minimap },
            (g.map.x + g.map.w / 2) * g.scale, (g.map.y + g.map.h / 2) * g.scale)
        if self.db.arrangeUtility then
            local _,_,_,height=union({MicroMenu})
            local y=3*(MicroMenu and MicroMenu:GetEffectiveScale() or UIParent:GetEffectiveScale())/UIParent:GetEffectiveScale()+(height or 0)/2
            if MicroMenu and MicroMenuContainer and MicroMenu:GetParent()==MicroMenuContainer then
                -- Native MicroMenu anchors BOTTOMLEFT to this container in the
                -- dashboard's lower-left quadrant. Position that corner directly;
                -- live GetRect coordinates must never feed back into saved offsets.
                local factor=MicroMenu:GetEffectiveScale()/UIParent:GetEffectiveScale()
                local width=MicroMenu:GetWidth()*factor
                local anchor={point="BOTTOMLEFT",relativeTo="UIParent",relativePoint="BOTTOMLEFT",
                    offsetX=(g.menuDrawer.x+g.menuDrawer.w/2)*g.scale-width/2,
                    offsetY=3*factor}
                for _,info in ipairs(layout.systems) do
                    if info.system==Enum.EditModeSystem.MicroMenu then
                        local previous=info.anchorInfo or {}
                        if previous.point~=anchor.point or previous.relativeTo~=anchor.relativeTo
                            or previous.relativePoint~=anchor.relativePoint or info.anchorInfo2 or info.isInDefaultPosition
                            or math.abs((previous.offsetX or 0)-anchor.offsetX)>.25
                            or math.abs((previous.offsetY or 0)-anchor.offsetY)>.25 then
                            info.anchorInfo=anchor info.anchorInfo2=nil info.isInDefaultPosition=false
                            changed=true
                        end
                        break
                    end
                end
            elseif not MicroMenuContainer then
                correct(Enum.EditModeSystem.MicroMenu,nil,{MicroMenu},(g.menuDrawer.x+g.menuDrawer.w/2)*g.scale,y)
            end
        end
    end
    if self.db.arrangeUtility then
        if BagsBar then
            local factor=BagsBar:GetEffectiveScale()/UIParent:GetEffectiveScale()
            local anchor={point="BOTTOMLEFT",relativeTo="UIParent",relativePoint="BOTTOMLEFT",
                offsetX=(g.bagDrawer.x+g.bagDrawer.w/2)*g.scale-BagsBar:GetWidth()*factor/2,
                offsetY=3*factor}
            for _,info in ipairs(layout.systems) do
                if info.system==Enum.EditModeSystem.Bags then
                    local previous=info.anchorInfo or {}
                    if previous.point~=anchor.point or previous.relativeTo~=anchor.relativeTo
                        or previous.relativePoint~=anchor.relativePoint or info.anchorInfo2 or info.isInDefaultPosition
                        or math.abs((previous.offsetX or 0)-anchor.offsetX)>.25
                        or math.abs((previous.offsetY or 0)-anchor.offsetY)>.25 then
                        info.anchorInfo=anchor info.anchorInfo2=nil info.isInDefaultPosition=false
                        changed=true
                    end
                    break
                end
            end
        end
    end
    if changed then
        self:SaveAndRefreshLayout(full, index)
    end
end

function SD:SchedulePrecisionAlignment(bagsOnly)
    if self.IsWorldTransitioning and self:IsWorldTransitioning() then return false end
    if self.precisionBusy then return end
    if self.precisionPending then
        if not bagsOnly then self.precisionBagsOnly = false end
        return
    end
    self.precisionPending, self.precisionBagsOnly = true, bagsOnly == true
    local epoch=self.worldEpoch
    C_Timer.After(0.35, function()
        local onlyBags = SD.precisionBagsOnly
        SD.precisionPending = nil
        if SD.worldEpoch~=epoch or (SD.IsWorldTransitioning and SD:IsWorldTransitioning()) then return end
        if InCombatLockdown() then
            SD.precisionAfterCombat = SD.precisionAfterCombat ~= false and onlyBags
            return
        end
        SD.precisionBusy = true
        SD:Run("Fit dashboard controls", function() SD:PrecisionAlign(onlyBags) end)
        SD.precisionBusy = nil
    end)
end

function SD:DockBags()
    if self.IsWorldTransitioning and self:IsWorldTransitioning() then return false end
    if self.reflowingBags or InCombatLockdown() or self.editing then return end
    if not self.db.enabled or not self.db.arrangeUtility or not self:IsOurLayoutActive() then return end
    local manager = ContainerFrameSettingsManager
    if not manager or not manager.GetBagsShown then return end
    local bags = manager:GetBagsShown()
    if not bags or #bags == 0 then return end
    local g = self:GetGeometry()
    local baseline = (g.right.y + g.right.h + 12) * g.scale
    local available = UIParent:GetHeight() - baseline - 16
    local tallest = 1
    for _, frame in ipairs(bags) do tallest = math.max(tallest, frame:GetHeight()) end
    local scale = math.min(1, bags[1]:GetScale(), available / tallest)
    scale = math.max(0.35, math.floor(scale * 100) / 100)
    self.reflowingBags=true
    local inset, y, columnWidth = 12, baseline, 0
    local previousCombined = false
    local ok,err=pcall(function()
    for n, frame in ipairs(bags) do
        local height, width = frame:GetHeight() * scale, frame:GetWidth() * scale
        if n > 1 and (previousCombined or y + height > UIParent:GetHeight() - 12) then
            inset = inset + columnWidth + 12
            columnWidth, y = 0, baseline
        end
        frame:SetScale(scale)
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -inset / scale, y / scale)
        y = y + height + 6
        columnWidth = math.max(columnWidth, width)
        previousCombined = frame.IsCombinedBagContainer and frame:IsCombinedBagContainer() or false
    end
    end)
    self.reflowingBags=nil
    if not ok then error(err)end
    self.bagsDocked = true
end

function SD:RefreshDocking()
    if self.IsWorldTransitioning and self:IsWorldTransitioning() then return false end
    if InCombatLockdown() then return end
    self:RefreshVariantControls()
    self:RefreshAdeptControlArt()
    self:RefreshSoftBarBorders()
    self:FitNativeControlSizes()
    self:FitTrackingBars()
    local active = self.db.enabled and self.db.arrangeUtility and self:IsOurLayoutActive() and not self.editing
    if active then self:DockBags()
    elseif self.bagsDocked and UpdateContainerFrameAnchors then
        self.bagsDocked = nil
        self.reflowingBags = true
        local ok, err = pcall(UpdateContainerFrameAnchors)
        self.reflowingBags = nil
        if not ok then self:ReportError("Restore bag placement", err) end
    end
end

function SD:CreateDocking()
    if not hooksecurefunc then return end
    self.auxiliaryShowHooks=self.auxiliaryShowHooks or {}
    for _,frame in pairs({StanceBar,PetActionBar,PossessActionBar}) do
        if not self.auxiliaryShowHooks[frame] then
            frame:HookScript("OnShow",function() if SD.db then SD:SchedulePrecisionAlignment() end end)
            self.auxiliaryShowHooks[frame]=true
        end
    end
    if not self.trackingFitHooked and StatusTrackingBarManager then
        self.trackingFitHooked=true
        for _,method in ipairs({"CheckForLayoutChange","UpdateBarVisuals"}) do
            if type(StatusTrackingBarManager[method])=="function" then
                hooksecurefunc(StatusTrackingBarManager,method,function() SD:FitTrackingBars() end)
            end
        end
    end
    if not self.bagWindowHooked and UpdateContainerFrameAnchors then
        self.bagWindowHooked = true
        hooksecurefunc("UpdateContainerFrameAnchors", function()
            if SD.db then SD:Run("Bag window placement", function() SD:DockBags() end) end
        end)
    end
    if not self.microControlsHooked and MicroMenu then
        self.microControlsHooked=true
        local function menuChanged()
            if not SD.db or not SD.db.enabled or not SD.db.arrangeUtility
                or SD.layoutWriteBusy or SD.precisionBusy or SD.editing then return end
            -- Vehicle/pet-battle overrides temporarily own the menu. Let Blizzard
            -- restore its normal parent before correcting the dashboard placement.
            if MicroMenuContainer and MicroMenu:GetParent()~=MicroMenuContainer then return end
            if SD:IsOurLayoutActive() then SD:SchedulePrecisionAlignment() end
        end
        for _,method in ipairs({"Layout","UpdateScale"}) do
            if type(MicroMenu[method])=="function" then hooksecurefunc(MicroMenu,method,menuChanged) end
        end
    end
    if not self.bagControlsHooked and BagsBar and BagsBar.Layout then
        self.bagControlsHooked = true
        hooksecurefunc(BagsBar, "Layout", function()
            if SD.db and SD.db.enabled
                and not SD.layoutWriteBusy and not SD.precisionBusy and SD:IsOurLayoutActive() then
                SD:SchedulePrecisionAlignment(true)
            end
        end)
    end
end

SD:On("ADDON_LOADED", function()
    if SD.db then SD:CreateDocking() end
end)
SD:On("PLAYER_REGEN_ENABLED", function()
    SD:RefreshDocking()
    local onlyBags = SD.precisionAfterCombat
    if onlyBags ~= nil then
        SD.precisionAfterCombat = nil
        SD:SchedulePrecisionAlignment(onlyBags)
    end
end)
-- Blizzard persists the native layout. Check visible controls after login so
-- delayed native sizing does not leave them offset; never rebuild the layout.
function SD:CheckLoginAlignment()
    if self.IsWorldTransitioning and self:IsWorldTransitioning() then return false end
    if self.layoutWriteBusy or self.loginAlignmentBusy or not self.loginAlignmentPending or not self.db then return false end
    if InCombatLockdown() or self.editing then return false end
    if UIParent:GetWidth()<=0 or UIParent:GetHeight()<=0 then return false end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return false end
    if not self.db.enabled or not self:IsOurLayoutActive() then return false end
    -- Claim this pass before SaveLayouts dispatches layout-update callbacks.
    self.loginAlignmentPending=nil
    if StoneDockCharDB and (StoneDockCharDB.auxiliaryPlacement~="edge-bars-6" or self:NeedsGeometryAlignment()) then
        self.loginAlignmentBusy=true
        local ok=self:Run("Position auxiliary bars",function()
            if self:AlignLayout() then StoneDockCharDB.auxiliaryPlacement="edge-bars-6" end
        end)
        self.loginAlignmentBusy=nil
        return ok
    end
    self:SchedulePrecisionAlignment()
    return true
end
SD:On("PLAYER_ENTERING_WORLD",function()
    if SD.loginAlignmentStarted then return end
    SD.loginAlignmentStarted=true
    SD.loginAlignmentPending=true
    C_Timer.After(2,function() SD:CheckLoginAlignment() end)
    -- One settling pass for native frames whose final dimensions load late.
    C_Timer.After(5,function()
        if SD.db and SD.db.enabled and SD:IsOurLayoutActive() then
            SD.loginAlignmentPending=true
            SD:CheckLoginAlignment()
        end
    end)
end)
SD:On("PLAYER_REGEN_ENABLED",function() SD:CheckLoginAlignment() end)
SD:On("EDIT_MODE_LAYOUTS_UPDATED",function()
    SD:CheckLoginAlignment()
end)

local resizeQueued
local function queueResizeAlignment()
    if resizeQueued then return end
    resizeQueued = true
    C_Timer.After(0.4,function()
        resizeQueued = nil
        if not SD.db or not SD:NeedsGeometryAlignment() then return end
        SD.loginAlignmentPending = true
        SD:CheckLoginAlignment()
    end)
end
SD:On("DISPLAY_SIZE_CHANGED",queueResizeAlignment)
SD:On("UI_SCALE_CHANGED",queueResizeAlignment)

SD:On("PLAYER_REGEN_ENABLED",function()
    if SD.nativeFitAfterCombat then SD:FitNativeControlSizes() SD:SchedulePrecisionAlignment() end
end)

SD:On("UNIT_PET",function(unit) if unit=="player" and SD.db then SD:SchedulePrecisionAlignment() end end)
SD:On("PET_BAR_UPDATE",function() if SD.db then SD:SchedulePrecisionAlignment() end end)
