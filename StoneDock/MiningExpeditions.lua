local _, SD = ...

-- Item IDs are the expedition targets. Older bundled routes use a mixture of
-- item IDs and node IDs; GatherMate uses its own stable mining-node IDs.
SD.miningItems = {
    {2770,"Copper Ore",{2770},{201}},
    {2771,"Tin Ore",{2771},{202}},
    {2775,"Silver Ore",{2775},{204,209}},
    {2772,"Iron Ore",{2772},{203}},
    {2776,"Gold Ore",{2776},{205,210}},
    {3858,"Mithril Ore",{3858},{206,207}},
    {7911,"Truesilver Ore",{7911},{208,211}},
    {10620,"Thorium Ore",{10620,175404,180215,566779},{212,213,214,215,216,4201}},
    {11370,"Dark Iron Ore",{11370},{217}},
}

function SD:GetMiningSelection()
    if type(self.db.gatheringOreItems)=="table" then return SD.Copy(self.db.gatheringOreItems) end
    local legacy=self.db.gatheringResource
    for _,item in ipairs(self.miningItems) do
        for _,node in ipairs(item[3]) do if node==legacy then return {[item[1]]=true} end end
    end
    return {[2770]=true}
end

function SD:GetMiningZoneChoices()
    local names=StoneDockCharDB.gatheringZoneNames or {}
    StoneDockCharDB.gatheringZoneNames=names
    local maps={[2482]=true} -- Hyjal: present in the user's Forever GatherMate data.
    local here=self:GetCurrentLocation()
    if here then maps[here.map]=true names[here.map]=here.name end
    for key in pairs(self.foreverOreNodes or {}) do local map=tonumber(tostring(key):match("^(%d+):")) if map then maps[map]=true end end
    for key in pairs(StoneDockCharDB.oreNodes or {}) do local map=tonumber(tostring(key):match("^(%d+):")) if map then maps[map]=true end end
    for _,db in ipairs({GatherMate2MineDB or {},GatherMate2HerbDB or {},GatherMate2FishDB or {}}) do
        for map in pairs(db) do if type(map)=="number" then maps[map]=true end end
    end
    for map in pairs(names) do maps[map]=true end
    local choices={}
    for map in pairs(maps) do
        local info=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        local name=info and info.name or names[map] or (map==2482 and "Hyjal")
        if name then names[map]=name choices[#choices+1]={map,name} end
    end
    table.sort(choices,function(a,b)return a[2]<b[2] end)
    table.insert(choices,1,{0,"Current zone"})
    return choices
end

function SD:GetMiningPoints(selection,map)
    local points,seen,nodeIDs={}, {}, {}
    local sources={recorded=0,reference=0,gathermate=0}
    local function add(x,y,source)
        if type(x)~="number" or type(y)~="number" or x~=x or y~=y or x<0 or x>100 or y<0 or y>100 then return end
        local key=string.format("%.2f:%.2f",x,y)
        if seen[key] then return end
        seen[key]=true points[#points+1]={map=map,x=x,y=y}
        sources[source]=sources[source]+1
    end
    for _,item in ipairs(self.miningItems) do
        if selection[item[1]] then
            for _,id in ipairs(item[3]) do
                local key=map..":"..id
                for _,point in ipairs((StoneDockCharDB.oreNodes or {})[key] or {}) do add(point.x,point.y,"recorded") end
                local reference=(self.foreverOreNodes or {})[key] or {}
                for i=1,#reference,2 do add(reference[i],reference[i+1],"reference") end
            end
            for _,id in ipairs(item[4]) do nodeIDs[id]=true end
        end
    end
    local gm=GatherMate2
    if gm and type(gm.GetNodesForZone)=="function" and type(gm.DecodeLoc)=="function" then
        -- One read-only scan when starting a route; no database copy or polling.
        local ok,err=pcall(function()
            for coord,node in gm:GetNodesForZone(map,"Mining",true) do
                if nodeIDs[node] then local x,y=gm:DecodeLoc(coord) if type(x)=="number" and type(y)=="number" then add(x*100,y*100,"gathermate") end end
            end
        end)
        if not ok then self:ReportError("Read GatherMate mining nodes",err) end
    end
    return points,sources
end

function SD:StartMiningExpedition()
    if self:IsBusy() or not self.db.gatheringEnabled then
        SD.Print("Enable Gathering and start outside combat, loading screens and Edit Mode.") return false
    end
    local selection=self:GetMiningSelection()
    local ids,names={},{}
    for _,item in ipairs(self.miningItems) do
        if selection[item[1]] then ids[#ids+1]=item[1] names[#names+1]=item[2] end
    end
    if #ids==0 then SD.Print("Select at least one ore item.") return false end
    local here=self:GetCurrentLocation()
    if not here then SD.Print("Your current zone coordinates are unavailable.") return false end
    local map=self:GetConfiguredExpeditionZone()
    if not map then SD.Print("No matching locations are known. Choose a zone to record finds.") return false end
    local zones=self:GetMiningZoneChoices()
    local destination=here.map==map and here.name or nil
    for _,zone in ipairs(zones) do if zone[1]==map then destination=zone[2] end end
    if not destination then SD.Print("The selected zone is unavailable. Choose another zone.") return false end
    local points,sources=self:GetMiningPoints(selection,map)
    if not (self.gathering and self.gathering.active and self.gathering.mode=="materials") then
        if not self:StartGathering("materials") then return false end
    end
    local state=self.gathering
    self:StopOreRoute()
    state.targetID=ids[1] state.targetIDs=selection state.targetLabel=table.concat(names,", ") state.destination=destination
    self.miningRouteSources=sources
    if #points>0 then
        local origin=self:GetGatheringRouteOrigin(points,here,map)
        local centers,measured=self:PlanGatheringRoute(points,origin,{exactNodes=true,nearestFirst=true})
        if #centers>0 then
            self.oreRoute={id=ids[1],ids=selection,label=state.targetLabel,index=0,points=centers,arrivalRadius=10,activity="ore"}
            if self:AdvanceOreRoute() then
                if not self.oreRouteTicker then self.oreRouteTicker=C_Timer.NewTicker(.5,function()SD:CheckOreRouteArrival()end) end
                if not measured then SD.Print("Map scale is unavailable; use Next to advance the route.") end
            else self.oreRoute=nil SD.Print("Could not set the expedition waypoint.") return false end
        end
    else
        SD.Print(destination..": no matching locations. Recording finds; start again after nodes are recorded.")
    end
    self:UpdateInfo() self:RefreshExpeditionStatus()
    return true
end

-- Shared by the viewport controls and the full settings page. Recommendations
-- use available locations, not assumptions about yields or unrecorded spawns.
function SD:GetExpeditionSetupFields()
    self.expeditionSetupFields=self.expeditionSetupFields or {}
    local activity=self.expeditionActivityField or {key="gatheringMode",kind="select",label="Activity",rebuild=true,
        choices={{"materials","Gather materials"},{"fishing","Fish with equipped pole"},{"ore","Find ore"},{"herb","Find herbs"},{"fish","Find fish"},{"pool","Find fishing pools"}},
        read=function()return SD.db.gatheringMode or "materials" end}
    self.expeditionActivityField=activity
    local mode=self:PreferenceValue("gathering",activity)
    local cached=self.expeditionSetupFields[mode]
    if cached then return activity,cached.resource,cached.zone end
    local resource
    if mode=="ore" then
        local choices={}
        for _,item in ipairs(self.miningItems) do choices[#choices+1]={item[1],item[2]} end
        resource={key="gatheringOreItems",kind="multi",label="Resource",choices=choices,read=function()return SD:GetMiningSelection()end}
    else
        local choices=self.foreverGatheringOptions[mode] or {{0,"All materials"}}
        if mode=="fishing" then choices={{0,"Equipped fishing pole"}} end
        resource={key="gatheringResource",kind="select",label="Resource",choices=choices,read=function()
            local id=SD.db.gatheringResource
            for _,choice in ipairs(choices) do if choice[1]==id then return id end end
            return choices[1][1]
        end}
    end
    resource.rebuild=true
    local zone={key="gatheringZone",kind="select",label="Zone",read=function()return SD.db.gatheringZone or 0 end}
    self.expeditionSetupFields[mode]={resource=resource,zone=zone}
    return activity,resource,zone
end

function SD:GetExpeditionZoneSetup(force)
    local activity,resource=self:GetExpeditionSetupFields()
    local mode=self:PreferenceValue("gathering",activity)
    local value=self:PreferenceValue("gathering",resource)
    if resource.kind~="multi" then
        local valid=false
        for _,choice in ipairs(resource.choices) do if choice[1]==value then valid=true break end end
        if not valid then value=resource.choices[1][1] end
    end
    local here=self:GetCurrentLocation()
    local signature=mode..":"..tostring(here and here.map)
    if type(value)=="table" then
        for _,item in ipairs(self.miningItems) do if value[item[1]] then signature=signature..":"..item[1] end end
    else signature=signature..":"..tostring(value) end
    if not force and self.expeditionZoneSetup and self.expeditionZoneSetup.signature==signature then return self.expeditionZoneSetup end
    local zones=self:GetMiningZoneChoices()
    local known={}
    for _,zone in ipairs(zones) do known[zone[1]]=true end
    for _,zone in ipairs((self.foreverFishZones or {})[value] or {}) do
        if zone[1] and not known[zone[1]] then zones[#zones+1]={zone[1],zone[2]} known[zone[1]]=true end
    end
    local best,bestCount,bestName=nil,0,nil
    if mode=="materials" or mode=="fishing" then
        best=here and here.map bestName=here and here.name
    else
        for _,zone in ipairs(zones) do
            local map=zone[1]
            if map~=0 then
                local count=0
                if mode=="ore" then count=#self:GetMiningPoints(value,map)
                else
                    count=#self:GetExpeditionPoints(mode,value,map)
                    for _,catchZone in ipairs((self.foreverFishZones or {})[value] or {}) do if catchZone[1]==map then count=math.max(count,1) end end
                end
                if count>bestCount or (count>0 and count==bestCount and (map==(here and here.map) or (best~=(here and here.map) and map<(best or math.huge)))) then
                    best,bestCount,bestName=map,count,zone[2]
                end
            end
        end
    end
    zones[1]={0,bestName and ("Auto: "..bestName) or "Auto: no known locations"}
    local result={signature=signature,choices=zones,map=best,name=bestName,count=bestCount}
    self.expeditionZoneSetup=result
    return result
end

function SD:GetConfiguredExpeditionZone()
    local chosen=self.db.gatheringZone
    if chosen and chosen~=0 then return chosen end
    return self:GetExpeditionZoneSetup().map
end

-- GatherMate node categories describe spawns, not arbitrary fish caught in open
-- water. Fish with no exact coordinates retain the documented-zone fallback.
function SD:GetExpeditionPoints(activity,id,map)
    if activity=="ore" then return self:GetMiningPoints(id,map) end
    local points,seen={},{}
    local function add(x,y)
        if type(x)~="number" or type(y)~="number" or x~=x or y~=y or x<0 or x>100 or y<0 or y>100 then return end
        local key=string.format("%.2f:%.2f",x,y)
        if not seen[key] then seen[key]=true points[#points+1]={map=map,x=x,y=y} end
    end
    local key=map..":"..id
    for _,point in ipairs((StoneDockCharDB.oreNodes or {})[key] or {}) do add(point.x,point.y) end
    local bundled=(self.foreverOreNodes or {})[key] or {}
    for i=1,#bundled,2 do add(bundled[i],bundled[i+1]) end
    local gm=GatherMate2
    local kind=activity=="herb" and "Herb Gathering" or activity=="pool" and "Fishing"
    if kind and gm and type(gm.GetNodesForZone)=="function" and type(gm.DecodeLoc)=="function" and type(gm.GetIDForNode)=="function" then
        local ok,err=pcall(function()
            local nodeID
            for _,choice in ipairs((self.foreverGatheringOptions or {})[activity] or {}) do
                if choice[1]==id then nodeID=gm:GetIDForNode(kind,choice[2]) break end
            end
            if nodeID then
                for coord,node in gm:GetNodesForZone(map,kind,true) do
                    if node==nodeID then
                        local x,y=gm:DecodeLoc(coord)
                        if type(x)=="number" and type(y)=="number" then add(x*100,y*100) end
                    end
                end
            end
        end)
        if not ok then self:ReportError("Read GatherMate expedition nodes",err) end
    end
    return points
end
