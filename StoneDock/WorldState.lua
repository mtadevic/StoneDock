local _, SD = ...
-- Loading screens and PLAYER_ENTERING_WORLD can arrive in either order. No
-- polling: each transition invalidates older timers and settles exactly once.
function SD:IsWorldTransitioning() return self.worldTransitioning==true end
function SD:HandleWorldEvent(event)
    if event~="PLAYER_LEAVING_WORLD" and event~="PLAYER_ENTERING_WORLD"
        and event~="LOADING_SCREEN_ENABLED" and event~="LOADING_SCREEN_DISABLED" then return end
    local function settle()
        if not self.worldEntered or self.worldLoadingScreen then return end
        self.worldEpoch=(self.worldEpoch or 0)+1
        local epoch=self.worldEpoch
        C_Timer.After(1,function()
            if self.worldEpoch~=epoch or self.worldLoadingScreen or not self.worldEntered then return end
            self.worldTransitioning=nil self.worldEntered=nil
            self.worldResumeCount=(self.worldResumeCount or 0)+1
            self:Run("Resume dashboard after loading",function()
                if not self.db then return end
                if self.profilePending or self.profileNeedsRestore then self:ActivateCharacterProfile() end
                self:ApplySessionLayout()
                self:RefreshPanels()
                self:QueueConsumables()
                self:CheckLoginAlignment()
            end)
        end)
    end
    if event=="PLAYER_LEAVING_WORLD" or event=="LOADING_SCREEN_ENABLED" then
        self.worldEpoch=(self.worldEpoch or 0)+1
        -- A late loading-screen event must not erase an already received
        -- entering-world event for this transition, or settling can stall.
        if event=="PLAYER_LEAVING_WORLD" then
            self.worldAwaitingEntry=true self.worldEntered=nil
        elseif not self.worldTransitioning then
            -- Graphics/loading-screen-only cycles need not send another world entry.
            self.worldEntered=self.worldHasEntered and not self.worldAwaitingEntry or nil
        end
        self.worldTransitioning=true
        if event=="LOADING_SCREEN_ENABLED" then self.worldLoadingScreen=true end
    elseif event=="PLAYER_ENTERING_WORLD" then
        self.worldHasEntered=true self.worldAwaitingEntry=nil
        self.worldTransitioning=true self.worldEntered=true settle()
    elseif event=="LOADING_SCREEN_DISABLED" then
        self.worldLoadingScreen=nil settle()
    end
end
for _,event in ipairs({"PLAYER_LEAVING_WORLD","LOADING_SCREEN_ENABLED","LOADING_SCREEN_DISABLED"}) do
    SD.events:RegisterEvent(event)
end
