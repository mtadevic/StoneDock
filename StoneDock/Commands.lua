local _, SD = ...
function SD:LayoutBackdrop(mode)
    if not self.layoutBackdrop then
        local f=CreateFrame("Frame","StoneDockLayoutBackdrop",WorldFrame or UIParent)
        self.layoutBackdrop=f
        f:SetFrameStrata("BACKGROUND")
        f:SetFrameLevel(0)
        f:SetAllPoints(UIParent)
        f:EnableMouse(false)
        f.fill=f:CreateTexture(nil,"BACKGROUND")
        f.fill:SetAllPoints()
        f.fill:SetColorTexture(.115,.135,.16,1)
        f.lines={}
        f:Hide()
    end
    local f=self.layoutBackdrop
    if mode=="off" then f:Hide() return end
    if mode=="grid" then f.grid=not (f:IsShown() and f.grid)
    elseif mode~="on" then
        if f:IsShown() then f:Hide() return end
        f.grid=false
    end
    local width,height=UIParent:GetWidth(),UIParent:GetHeight()
    local used=0
    local function line(x,y,w,h,center)
        used=used+1
        local t=f.lines[used]
        if not t then t=f:CreateTexture(nil,"ARTWORK") f.lines[used]=t end
        t:ClearAllPoints()
        t:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",x,y)
        t:SetSize(w,h)
        t:SetColorTexture(center and .85 or .75,center and .72 or .82,center and .45 or .9,center and .38 or .07)
        t:SetShown(f.grid)
    end
    for x=64,width-1,64 do line(x,0,1,height,false) end
    for y=64,height-1,64 do line(0,y,width,1,false) end
    line(width/2,0,1,height,true)
    line(0,height/2,width,1,true)
    for i=used+1,#f.lines do f.lines[i]:Hide() end
    f:Show()
end
SD:On("DISPLAY_SIZE_CHANGED",function()
    if SD.layoutBackdrop and SD.layoutBackdrop:IsShown() then SD:LayoutBackdrop("on") end
end)
function SD:BuildReport()
    local version, build, _, interface = GetBuildInfo()
    local g = self:GetGeometry()
    local physicalW, physicalH
    if GetPhysicalScreenSize then physicalW, physicalH = GetPhysicalScreenSize() end
    local lines = {
        "Lazai Adept " .. self.version .. " diagnostic report",
        self.GetAdeptEnemyStatus and self:GetAdeptEnemyStatus() or "Enemy panel unavailable",
        self.GetRaidLayoutStatus and self:GetRaidLayoutStatus() or "Raid layout unavailable",
        "Character export stage: "..tostring(self.characterExportStage or "not run this session"),
        "Client: " .. tostring(version) .. " / " .. tostring(build) .. " / interface " .. tostring(interface),
        "Physical display: " .. tostring(physicalW) .. " x " .. tostring(physicalH),
        string.format("UI canvas: %.1f x %.1f; scale %.4f; design scale %.4f", UIParent:GetWidth(), UIParent:GetHeight(), UIParent:GetEffectiveScale(), g.scale),
        "Density: " .. tostring(self.db.density) .. "; panels enabled: " .. tostring(self.db.enabled),
        "Combat: " .. tostring(InCombatLockdown()),
        "Loading transition: "..tostring(self.worldTransitioning==true).."; generation="..tostring(self.worldEpoch or 0).."; settled refreshes="..tostring(self.worldResumeCount or 0),
        "Current-session error: " .. tostring(self.lastError or "none"),
        "Current-session blocked-action events: "..tostring(self.sessionBlockedActions or 0).."; attributed to StoneDock: "..tostring(self.sessionOwnBlockedActions or 0),
        "Saved error history (may predate this session/build): " .. tostring(StoneDockCharDB.lastError or "none"),
        "Loading/crash troubleshooting: preserve Logs/gx.log and Logs/General.log in the client folder before relaunching. SavedVariables may not save after a force-quit.",
        "", "Item bar:",
    }
    lines[#lines+1]="Blocked interface action history (most recent 8; retained across sessions):"
    for _,record in ipairs(StoneDockCharDB.blockedActions or {}) do
        lines[#lines+1]=string.format("%s | %s | %s | %s | combat=%s | count=%d | %s",record.time,record.event,record.addon,record.action,tostring(record.combat),record.count,record.context)
        if record.stack then lines[#lines+1]=record.stack end
    end
    if not StoneDockCharDB.blockedActions or #StoneDockCharDB.blockedActions==0 then lines[#lines+1]="None captured. Events before this update cannot be recovered." end
    lines[#lines+1]=""
    local _,primary=self:GetConsumableSpec()
    lines[#lines+1]="Primary stat: "..primary
    lines[#lines+1]="Bag scan: "..(self.itemsDirty and "pending" or self.consumableLists and "ready" or "unavailable")
    for _,category in ipairs(self.itemCategories) do
        local choices=self:GetUtilityChoices(category.key)
        local selected,pinned=self:GetChosenItem(category.key)
        local shown=false
        for _,button in ipairs(self.utilityButtons or {}) do
            if button.category==category then
                shown=button:IsShown()
                break
            end
        end
        local selection=selected and (selected.name.." ["..selected.id.."]") or "none"
        lines[#lines+1]=string.format("%s: %d choices, %s%s, button %s",category.label,
            #choices,selection,pinned and " (pinned)" or "",shown and "shown" or "hidden")
    end
    lines[#lines+1]=""
    lines[#lines+1]="Native frame geometry:"
    for _, name in ipairs({ "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "StanceBar", "PetActionBar", "PossessActionBar", "MinimapCluster", "PlayerFrame", "TargetFrame", "ChatFrame1", "MicroMenu", "MicroMenuContainer", "BagsBar", "CompactPartyFrame", "CompactRaidFrameContainer" }) do
        local f = _G[name]
        if f then
            local point, relative, relativePoint, x, y = f:GetPoint(1)
            local relativeName = relative and relative.GetName and relative:GetName() or "nil"
            table.insert(lines, string.format("%s: %.1fx%.1f scale=%.3f shown=%s; %s %s %s %.1f %.1f", name, f:GetWidth(), f:GetHeight(), f:GetScale(), tostring(f:IsShown()), tostring(point), tostring(relativeName), tostring(relativePoint), x or 0, y or 0))
        else table.insert(lines, name .. ": absent") end
    end
    for _,entry in ipairs({{"BuffFrame",BuffFrame},{"DebuffFrame",DebuffFrame}}) do
        local frame=entry[2]
        if frame then lines[#lines+1]=entry[1].." native row width: "..tostring(frame.AuraContainer and frame.AuraContainer.iconStride).."; system="..tostring(frame.system).." index="..tostring(frame.systemIndex) end
    end
    local full, err = self:GetFullLayouts()
    table.insert(lines, "")
    if full then
        table.insert(lines, "Active layout index: " .. tostring(full.activeLayout))
        local active=full.layouts[full.activeLayout]
        lines[#lines+1]=string.format("Micro-menu intended well: x=%.1f width=%.1f (UIParent units)",g.menuDrawer.x*g.scale,g.menuDrawer.w*g.scale)
        for _,info in ipairs(active and active.systems or {}) do
            if info.system==Enum.EditModeSystem.MicroMenu then
                local a=info.anchorInfo or {}
                lines[#lines+1]=string.format("Saved micro-menu container anchor: %s %s %s %.1f %.1f",tostring(a.point),tostring(a.relativeTo),tostring(a.relativePoint),a.offsetX or 0,a.offsetY or 0)
            end
            if info.system==Enum.EditModeSystem.ActionBar and info.systemIndex<=3 then
                for _,setting in ipairs(info.settings or {}) do
                    if setting.setting==Enum.EditModeActionBarSetting.NumIcons then
                        lines[#lines+1]="Native bar "..info.systemIndex.." saved button count: "..tostring(setting.value)
                    end
                end
            end
        end
        for index, layout in ipairs(full.layouts) do
            table.insert(lines, string.format("Layout %d: %s; type=%s; systems=%d", index, tostring(layout.layoutName), tostring(layout.layoutType), #(layout.systems or {})))
        end
    else table.insert(lines, "Edit Mode unavailable: " .. tostring(err)) end
    local overlapLines={}
    local overlapOK,overlapError=pcall(self.AppendFrameOverlapReport,self,overlapLines)
    if overlapOK then
        for _,line in ipairs(overlapLines) do lines[#lines+1]=line end
    else
        lines[#lines+1]="Frame overlap inspection failed: "..tostring(overlapError)
    end
    return table.concat(lines, "\n")
end
function SD:ShowReport()
    local ok,report=pcall(self.BuildReport,self)
    if not ok then
        report="Lazai Adept "..tostring(self.version).." diagnostic fallback\n"
            .."Report generation failed: "..tostring(report).."\n"
            .."Current-session error: "..tostring(self.lastError or "none").."\n"
            .."Saved error history (may predate this session/build): "..tostring(StoneDockCharDB.lastError or "none")
    end
    StoneDockCharDB.lastReport=report
    local shown,err=pcall(self.ShowCopyDialog,self,"Lazai Adept diagnostics",report)
    if not shown then
        SD.Print("Diagnostic window failed: "..tostring(err))
        SD.Print(report)
    end
end
function SD:Command(message)
    local command, arg = (message or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = string.lower(command or "")
    if command == "" or command == "options" then self:ToggleOptions()
    elseif command=="exportcharacter" or command=="characterexport" then self:ExportCharacterInformation(arg)
    elseif command=="itemsmove" then self:ToggleUtilityMover(arg=="reset")
    elseif command=="enemies" then self:EnemyPanelCommand(arg)
    elseif command=="record" then self:UsageCommand(arg)
    elseif command=="modules"then self:OpenSettingsTab("master")
    elseif command=="session"or command=="readiness"or command=="waypoints"or command=="quests"then self:OpenSettingsTab(command)
    elseif command == "backdrop" then self:LayoutBackdrop(arg)
    elseif command == "profiles" or command=="backups" then self:ShowProfiles()
    elseif command == "move" then self:ShowPositioning()
    elseif command == "snapshot" then self:SaveSnapshot(arg)
    elseif command == "loadsnapshot" then self:RestoreSnapshot(arg)
    elseif command == "hearth" then self:ShowHearthMenu()
    elseif command == "close" then
        self:CloseSettings()
        for _,key in ipairs({"options","advanced","unitOptions","profileWindow","positionWindow","itemPicker"}) do if self[key] then self[key]:Hide() end end
        if self.itemFlyout and not InCombatLockdown() then self.itemFlyout:Hide() end
        if self.hearthMenu and not InCombatLockdown() then self.hearthMenu:Hide() end
    elseif command == "itemauto" then
        local spec=self:GetConsumableSpec()
        if self.db.itemOverrides[spec] then self.db.itemOverrides[spec][arg]=nil end
        self:RefreshUtilityButtons(true)
    elseif command == "items" then
        local key=arg~="" and arg:lower() or "bufffood"
        if key=="refresh" then
            if InCombatLockdown() then
                self:QueueConsumables()
                SD.Print("Item bar refresh queued for after combat.")
            else
                self:RefreshUtilityButtons(true)
                SD.Print("Item bar refreshed.")
            end
            return
        end
        if key=="hearth" then self:ShowItemPicker("hearth","Hearthstones") return end
        for _,category in ipairs(self.itemCategories) do
            if category.key==key then self:ShowItemPicker(key,category.label) return end
        end
        SD.Print("Item categories: bandage, heal, resource, bufffood, buffpotion, alternate, food, drink, utility, hearth. Use /la items refresh to rescan.")
    elseif command == "auras" then self:ApplySessionLayout(true)
    elseif command == "units" then self:ToggleUnitOptions()
    elseif command == "raidpreview" then self:PreviewRaid(tonumber(arg) or 20)
    elseif command == "advanced" or command == "position" or command == "fade" then self:ToggleAdvanced(true)
    elseif command == "install" or command == "activate" then self:ActivateLayout()
    elseif command == "restore" then self:RestoreLayout()
    elseif command == "rebuild" then self:ConfirmRebuild()
    elseif command == "align" then self:AlignLayout()
    elseif command == "edit" then self:OpenEditMode()
    elseif command == "report" then self:ShowReport()
    elseif command == "export" then self:ExportLayout()
    elseif command == "hud" then
        self.db.showHUD = not self.db.showHUD
        self:RefreshHUD()
    elseif command == "hudscale" and tonumber(arg) then
        self.db.hudScale = SD.Clamp(tonumber(arg), 0.6, 1.4)
        self:RefreshHUD()
    elseif command == "preview" then
        self.db.showGuides = not self.db.showGuides
        self:RefreshPanels()
    elseif command == "show" or command == "hide" then
        self.db.enabled = command == "show"
        self:RefreshPanels()
    elseif command == "accent" and self.colors[arg] then
        self.db.accent = arg self:RefreshPanels()
    elseif command == "opacity" and tonumber(arg) then
        self.db.opacity = SD.Clamp(tonumber(arg), 0.4, 1) self:RefreshPanels()
    elseif command == "height" and tonumber(arg) then
        self.db.density = SD.Clamp(tonumber(arg), 0.8, 1.2) self:RefreshPanels()
        SD.Print("Panel height changed. Use /la rebuild to match native frame placement.")
    else
        SD.Print("/la opens settings. Commands: install, restore, rebuild, edit, preview, show, hide, report, export, backdrop [grid|on|off].")
        SD.Print("Appearance: accent silver|violet|green|bronze; opacity 0.4-1; height 0.8-1.2; hud; hudscale 0.6-1.4.")
    end
end
SLASH_STONEDOCK1 = "/la"
SLASH_STONEDOCK2 = "/lazaiadept"
SlashCmdList.STONEDOCK = function(message) SD:Run("Command", function() SD:Command(message) end) end
