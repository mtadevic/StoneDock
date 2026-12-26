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
    for map in pairs(GatherMate2MineDB or {}) do if type(map)=="number" then maps[map]=true end end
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
        if type(x)~="number" or type(y)~="number" or x<0 or x>100 or y<0 or y>100 then return end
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
                if nodeIDs[node] then local x,y=gm:DecodeLoc(coord) add(x*100,y*100,"gathermate") end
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
    local map=self.db.gatheringZone
    if not map or map==0 then map=here.map end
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
    if #points>=3 then
        local origin=here.map==map and here or {map=map,x=50,y=50}
        local centers,measured=self:PlanGatheringRoute(points,origin)
        if #centers>0 then
            self.oreRoute={id=ids[1],ids=selection,label=state.targetLabel,index=0,points=centers,arrivalRadius=100}
            if self:AdvanceOreRoute() then
                if not self.oreRouteTicker then self.oreRouteTicker=C_Timer.NewTicker(.5,function()SD:CheckOreRouteArrival()end) end
                if not measured then SD.Print("Map scale is unavailable; use Next to advance the route.") end
            else self.oreRoute=nil end
        end
    else
        SD.Print(destination..": fewer than three matching locations. Recording finds; start again after more nodes are recorded.")
    end
    self:UpdateInfo() self:RefreshExpeditionStatus()
    return true
end
