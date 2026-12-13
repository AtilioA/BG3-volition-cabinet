--[[
    This Helper file holds functions and types that related to treasure tables, mainly treasure table retrieval without having to spawn containers and such.
-- ]]

---@class HelperTreasureTable: Helper
VCHelpers.TreasureTable = _Class:Create("HelperTreasureTable", Helper)

---@class StatTreasureCategoryItem
---@field Name string
---@field MinAmount integer
---@field MaxAmount integer

---@class StatTreasureCategory
---@field Items? StatTreasureCategoryItem[]

---@class StatTreasureCategoryEdge
---@field TreasureTable? string
---@field TreasureCategory? string
---@field Frequency? integer Omitted when 1

---@class StatTreasureSubTable
---@field Categories? StatTreasureCategoryEdge[]
---@field TotalCount? integer Positive: the game picks this many categories by frequency; negative: every category drops

---@class StatTreasureTable
---@field SubTables? StatTreasureSubTable[]

---@class TreasureCandidate
---@field Name string
---@field Id string
---@field MinAmount integer
---@field MaxAmount integer
---@field NestedItems TreasureEntry[]

---@class TreasureAlternative
---@field Frequency integer
---@field Candidates TreasureEntry[]

--- A subtable from which the game picks Count of its categories instead of dropping all of them.
---@class TreasureAlternativeGroup
---@field Count integer Number of alternatives the game picks (1 <= Count < #Alternatives)
---@field Alternatives TreasureAlternative[]

---@alias TreasureEntry TreasureCandidate|TreasureAlternativeGroup

---@class TreasureRefillAggregate
---@field Id string
---@field MinAmount integer
---@field NestedItems TreasureEntry[]

---@class TreasureResolutionState
---@field active table<string, integer>
---@field path string[]
---@field reportedCycles table<string, boolean>
---@field rootTemplates table<string, GameObjectTemplate>
---@field cache table<string, TreasureEntry[]>

---@class ContainerInventorySnapshot
---@field itemsByTemplate table<string, table[]>
---@field countsByTemplate table<string, integer>
---@field presentTemplates table<string, boolean>
---@field visitedGroups table<TreasureAlternativeGroup, boolean>
---@field repairedCopies table<string, boolean> Existing container copies already repaired in this pass

--Retrieves the treasure table associated with the specified name.
---@param treasureTableName string The name of the treasure table to retrieve.
---@return StatTreasureTable? TreasureTable treasure table associated with the specified name, or nil if not found.
function VCHelpers.TreasureTable:GetTT(treasureTableName)
    return Ext.Stats.TreasureTable.GetLegacy(treasureTableName)
end

--- Retrieves the items contained in the specified treasure category.
---@param treasureCategoryName string The name of the treasure category to retrieve.
---@return StatTreasureCategory? TreasureCategory items contained in the specified treasure category, or nil if not found.
function VCHelpers.TreasureTable:GetTC(treasureCategoryName)
    return Ext.Stats.TreasureCategory.GetLegacy(treasureCategoryName)
end

--- Maps treasure table names to their unmodified snapshot.
---@param helper HelperTreasureTable
---@param treasureTableNames string[]
---@return StatTreasureTable[]
local function getTreasureTableSnapshots(helper, treasureTableNames)
    local snapshots = {}

    for _, treasureTableName in ipairs(treasureTableNames) do
        if treasureTableName and treasureTableName ~= "" and treasureTableName ~= "Empty" then
            local snapshot = helper:GetTT(treasureTableName)
            if snapshot then table.insert(snapshots, snapshot) end
        end
    end

    return snapshots
end

--- Builds a treasure table result entry from a character template.
---@param helper HelperTreasureTable
---@param template GameObjectTemplate
---@return table|nil
local function buildTreasureTableResult(helper, template)
    if template.TemplateType ~= "character" then return nil end
    local treasureTables = getTreasureTableSnapshots(helper, template.TradeTreasures)
    local locaName
    if template.DisplayName and template.DisplayName.Handle then
        locaName = Ext.Loca.GetTranslatedString(template.DisplayName.Handle.Handle)
    end
    locaName = locaName or template.Name
    return {
        LocaName = locaName,
        Name = template.Name,
        Root = template.Id,
        treasureTables = treasureTables,
    }
end

--- Generates a JSON file containing all the treasure tables in the game.
---@param filename? string
function VCHelpers.TreasureTable:GenerateTreasureTableFile(filename)
    filename = filename or "All_TTs.json"
    local templates = Ext.Template.GetAllRootTemplates()
    local localTemp = {}
    if Ext.IsServer() then localTemp = Ext.Template.GetAllLocalTemplates() end
    local result = {}

    local allTemplates = {}
    for _, v in pairs(templates) do
        table.insert(allTemplates, v)
    end
    for _, v in pairs(localTemp) do
        table.insert(allTemplates, v)
    end

    for _, template in ipairs(allTemplates) do
        local entry = buildTreasureTableResult(self, template)
        if entry then table.insert(result, entry) end
    end

    Ext.IO.SaveFile(filename, Ext.DumpExport(result))
end

---@param template GameObjectTemplate
function VCHelpers.TreasureTable:GenerateTreasureTableFromTemplate(template)
    local result = {}
    local entry = buildTreasureTableResult(self, template)
    if entry then table.insert(result, entry) end
    local filename = string.format("%s_TT.json", template.Name)
    Ext.IO.SaveFile(filename, Ext.DumpExport(result))
end

---@type fun(entry: TreasureEntry): TreasureEntry
local copyEntry

--- Copies a candidate list; returns the same list when no entry needed a copy.
---@param entries TreasureEntry[]
---@return TreasureEntry[]
local function copyEntries(entries)
    local copied
    for index, entry in ipairs(entries) do
        local entryCopy = copyEntry(entry)
        if entryCopy ~= entry and not copied then
            copied = {}
            for previous = 1, index - 1 do
                copied[previous] = entries[previous]
            end
        end
        if copied then copied[index] = entryCopy end
    end
    return copied or entries
end

--- Gives each occurrence its own alternative groups; group-free subtrees stay shared, so cached results stay small.
-- Refill keys visited groups and match memos by group identity, so two occurrences must not share a group.
---@param entry TreasureEntry
---@return TreasureEntry
copyEntry = function(entry)
    if entry.Alternatives then
        local alternatives = {}
        for index, alternative in ipairs(entry.Alternatives) do
            local candidates = {}
            for candidateIndex, candidate in ipairs(alternative.Candidates) do
                candidates[candidateIndex] = copyEntry(candidate)
            end
            alternatives[index] = { Frequency = alternative.Frequency, Candidates = candidates }
        end
        return { Count = entry.Count, Alternatives = alternatives }
    end
    local nestedItems = copyEntries(entry.NestedItems)
    if nestedItems == entry.NestedItems then return entry end
    return {
        Name = entry.Name,
        Id = entry.Id,
        MinAmount = entry.MinAmount,
        MaxAmount = entry.MaxAmount,
        NestedItems = nestedItems,
    }
end

--- Appends a copy of each candidate while preserving occurrence order and duplicates.
---@param target TreasureEntry[]
---@param source TreasureEntry[]?
local function appendCandidates(target, source)
    for _, candidate in ipairs(source or {}) do
        table.insert(target, copyEntry(candidate))
    end
end

--- Warns once for the cycle represented by the current active path.
---@param state TreasureResolutionState
---@param treasureTableName string
local function warnForCycle(state, treasureTableName)
    local cycle = {}
    for index = state.active[treasureTableName], #state.path do
        table.insert(cycle, state.path[index])
    end
    table.insert(cycle, treasureTableName)

    local cyclePath = table.concat(cycle, " -> ")
    if not state.reportedCycles[cyclePath] then
        state.reportedCycles[cyclePath] = true
        VCWarn(1, "Treasure table cycle detected: %s", cyclePath)
    end
end

---@type fun(helper: HelperTreasureTable, treasureTableName: string, state: TreasureResolutionState, isRoot: boolean): TreasureEntry[]?, boolean
local resolveTreasureTable

--- Returns whether a value is a finite nonnegative integer.
---@param value any
---@return boolean
local function isNonnegativeInteger(value)
    return type(value) == "number" and value >= 0 and value < math.huge and value == math.floor(value)
end

--- Resolves one item stat or template name into a candidate and appends it.
---@param state TreasureResolutionState
---@param templateId string?
---@return ItemTemplate?
local function getCachedRootTemplate(state, templateId)
    if not templateId or templateId == "" then return nil end
    local cached = state.rootTemplates[templateId]
    if cached == nil then
        cached = Ext.Template.GetRootTemplate(templateId) or false
        state.rootTemplates[templateId] = cached
    end
    return cached or nil
end

---@param helper HelperTreasureTable
---@param itemName string
---@param minAmount integer
---@param maxAmount integer
---@param candidates TreasureEntry[]
---@param state TreasureResolutionState
---@return boolean hitCycle
-- bg3-lint: allow BG3-TOO-MANY-PARAMS -- Internal resolver accumulates into candidates and state.
local function appendItemCandidate(helper, itemName, minAmount, maxAmount, candidates, state)
    -- The game spawns the stats entry's RootTemplate; template Names can be missing or shared between mods
    local stat = Ext.Stats.Get(itemName, nil, false)
    local templateId = stat and stat.RootTemplate
    if not templateId or templateId == "" then
        local templateEntry = VCHelpers.Template
            and VCHelpers.Template.TemplateNameToUUID
            and VCHelpers.Template.TemplateNameToUUID[itemName]
        if type(templateEntry) == "table" then
            templateId = templateEntry.Id
        else
            templateId = templateEntry
        end
    end
    local template = getCachedRootTemplate(state, templateId)
    if not template then
        VCWarn(1, "Treasure template not found: %s", itemName)
        return false
    end

    local candidate = {
        Name = template.Name,
        Id = template.Id,
        MinAmount = minAmount,
        MaxAmount = maxAmount,
        NestedItems = {},
    }

    local hitCycle = false
    for _, nestedTreasureTableName in ipairs(template.InventoryList or {}) do
        local nestedCandidates, nestedHitCycle = resolveTreasureTable(helper, nestedTreasureTableName, state, false)
        if nestedHitCycle then hitCycle = true end
        appendCandidates(candidate.NestedItems, nestedCandidates)
    end

    table.insert(candidates, candidate)
    return hitCycle
end

--- Resolves and appends every item occurrence from a treasure category.
---@param helper HelperTreasureTable
---@param treasureCategoryName string
---@param candidates TreasureEntry[]
---@param state TreasureResolutionState
---@return boolean hitCycle
local function appendTreasureCategoryCandidates(helper, treasureCategoryName, candidates, state)
    if treasureCategoryName:sub(1, 2) == "I_" then
        local itemName = treasureCategoryName:sub(3)
        if itemName:find("%S") == nil then
            VCWarn(1, "Invalid direct treasure item category: %s", treasureCategoryName)
            return false
        end
        return appendItemCandidate(helper, itemName, 1, 1, candidates, state)
    end

    local treasureCategory = helper:GetTC(treasureCategoryName)
    if not treasureCategory then
        VCWarn(1, "Treasure category not found: %s", treasureCategoryName)
        return false
    end

    local hitCycle = false
    for itemIndex, item in ipairs(treasureCategory.Items or {}) do
        local isValidName = type(item.Name) == "string" and item.Name:find("%S") ~= nil
        local isValidMinAmount = isNonnegativeInteger(item.MinAmount)
        local isValidMaxAmount = isNonnegativeInteger(item.MaxAmount)
        if not isValidName or not isValidMinAmount or not isValidMaxAmount or item.MaxAmount < item.MinAmount then
            VCWarn(
                1,
                "Invalid treasure category item in '%s' at index %s: Name=%s, MinAmount=%s, MaxAmount=%s",
                treasureCategoryName,
                itemIndex,
                item.Name,
                item.MinAmount,
                item.MaxAmount
            )
        else
            if appendItemCandidate(helper, item.Name, item.MinAmount, item.MaxAmount, candidates, state) then
                hitCycle = true
            end
        end
    end

    return hitCycle
end

--- Resolves the candidates of one subtable category edge.
---@param helper HelperTreasureTable
---@param category StatTreasureCategoryEdge
---@param state TreasureResolutionState
---@return TreasureEntry[], boolean hitCycle
local function resolveCategory(helper, category, state)
    local candidates = {}
    local hitCycle = false
    if category.TreasureTable then
        local tableCandidates, tableHitCycle = resolveTreasureTable(helper, category.TreasureTable, state, false)
        if tableHitCycle then hitCycle = true end
        appendCandidates(candidates, tableCandidates)
    end
    if category.TreasureCategory then
        if appendTreasureCategoryCandidates(helper, category.TreasureCategory, candidates, state) then
            hitCycle = true
        end
    end
    return candidates, hitCycle
end

--- Appends the candidates of one subtable to the candidate list.
---@param helper HelperTreasureTable
---@param subTable StatTreasureSubTable
---@param candidates TreasureEntry[]
---@param state TreasureResolutionState
---@return boolean hitCycle
local function appendSubTableCandidates(helper, subTable, candidates, state)
    local hitCycle = false
    if subTable.TotalCount == 0 then return hitCycle end
    local categories = subTable.Categories or {}
    local totalCount = subTable.TotalCount or 0
    -- A pick count of at least the category count drops every category, like a negative TotalCount
    if totalCount > 0 and totalCount < #categories then
        ---@type TreasureAlternativeGroup
        local group = { Count = totalCount, Alternatives = {} }
        for _, category in ipairs(categories) do
            local altCandidates, altHitCycle = resolveCategory(helper, category, state)
            if altHitCycle then hitCycle = true end
            table.insert(group.Alternatives, {
                Frequency = category.Frequency or 1,
                Candidates = altCandidates,
            })
        end
        table.insert(candidates, group)
    else
        for _, category in ipairs(categories) do
            local catCandidates, catHitCycle = resolveCategory(helper, category, state)
            if catHitCycle then hitCycle = true end
            appendCandidates(candidates, catCandidates)
        end
    end
    return hitCycle
end

--- Resolves one treasure table without modifying its snapshot.
---@param helper HelperTreasureTable
---@param treasureTableName string
---@param state TreasureResolutionState
---@param isRoot boolean
---@return TreasureEntry[]?, boolean hitCycle
resolveTreasureTable = function(helper, treasureTableName, state, isRoot)
    if not treasureTableName or treasureTableName == "" or treasureTableName == "Empty" then return {}, false end

    if state.active[treasureTableName] then
        warnForCycle(state, treasureTableName)
        return {}, true
    end

    local cached = state.cache[treasureTableName]
    if cached then return cached, false end

    local treasureTable = helper:GetTT(treasureTableName)
    if not treasureTable then
        VCWarn(1, "Treasure table not found: %s", treasureTableName)
        if isRoot then return nil, false end
        return {}, false
    end

    local candidates = {}
    local hitCycle = false
    state.active[treasureTableName] = #state.path + 1
    table.insert(state.path, treasureTableName)

    for _, subTable in ipairs(treasureTable.SubTables or {}) do
        if appendSubTableCandidates(helper, subTable, candidates, state) then hitCycle = true end
    end

    table.remove(state.path)
    state.active[treasureTableName] = nil
    if not hitCycle then state.cache[treasureTableName] = candidates end
    return candidates, hitCycle
end

--- Enumerates all reachable item candidates from a treasure table.
---@param treasureTableName string
---@return TreasureEntry[]? candidates Nil only when the named root table is missing.
function VCHelpers.TreasureTable:ResolveTreasureTableCandidates(treasureTableName)
    local state = {
        active = {},
        path = {},
        reportedCycles = {},
        rootTemplates = {},
        cache = {},
    }

    local candidates = resolveTreasureTable(self, treasureTableName, state, true)
    return candidates
end

--- Returns the Count most frequent alternatives; on a tie the earlier alternative wins.
---@param group TreasureAlternativeGroup
---@return TreasureAlternative[]
local function getMostFrequentAlternatives(group)
    local ranked = {}
    for index, alternative in ipairs(group.Alternatives) do
        ranked[index] = { alternative = alternative, index = index }
    end
    table.sort(ranked, function(a, b)
        if a.alternative.Frequency ~= b.alternative.Frequency then
            return a.alternative.Frequency > b.alternative.Frequency
        end
        return a.index < b.index
    end)
    local picked = {}
    for index = 1, math.min(group.Count or 1, #ranked) do
        picked[index] = ranked[index].alternative
    end
    return picked
end

---@type fun(group: TreasureAlternativeGroup, presentTemplates: table<string, boolean>, memo: table<TreasureAlternativeGroup, boolean>): boolean
local hasAnyAlternative

--- Returns whether any entry in a candidate list (including nested alternative groups) is present in the container.
---@param entries TreasureEntry[]
---@param presentTemplates table<string, boolean>
---@param memo table<TreasureAlternativeGroup, boolean>
---@return boolean
local function hasAnyEntry(entries, presentTemplates, memo)
    for _, entry in ipairs(entries) do
        if entry.Alternatives then
            if hasAnyAlternative(entry, presentTemplates, memo) then return true end
        elseif entry.Id and presentTemplates[entry.Id] then
            return true
        end
    end
    return false
end

--- Returns whether a container directly holds an item of any alternative.
---@param group TreasureAlternativeGroup
---@param presentTemplates table<string, boolean>
---@param memo table<TreasureAlternativeGroup, boolean>
---@return boolean
hasAnyAlternative = function(group, presentTemplates, memo)
    local cached = memo[group]
    if cached ~= nil then return cached end
    memo[group] = false
    for _, alternative in ipairs(group.Alternatives) do
        if hasAnyEntry(alternative.Candidates, presentTemplates, memo) then
            memo[group] = true
            return true
        end
    end
    return false
end

--- Reads a container's direct inventory once and indexes items by template ID.
---@param containerID string
---@return ContainerInventorySnapshot
local function buildContainerSnapshot(containerID)
    local itemsByTemplate = {}
    local presentTemplates = {}
    for _, item in ipairs(VCHelpers.Inventory:GetInventory(containerID, true, true)) do
        if item.TemplateId and item.TemplateId ~= "" then
            presentTemplates[item.TemplateId] = true
            local list = itemsByTemplate[item.TemplateId]
            if not list then
                list = {}
                itemsByTemplate[item.TemplateId] = list
            end
            table.insert(list, item)
        end
    end
    return {
        itemsByTemplate = itemsByTemplate,
        countsByTemplate = {},
        presentTemplates = presentTemplates,
        visitedGroups = {},
        repairedCopies = {},
    }
end

--- Returns the total stacked item count for one template in a container snapshot.
---@param snapshot ContainerInventorySnapshot
---@param templateId string
---@return integer
local function getTemplateCount(snapshot, templateId)
    local count = snapshot.countsByTemplate[templateId]
    if count ~= nil then return count end
    count = 0
    for _, itemInfo in ipairs(snapshot.itemsByTemplate[templateId] or {}) do
        local total = 1
        if Ext.IsServer() then
            local _, stackTotal = Osi.GetStackAmount(itemInfo.Guid)
            total = stackTotal or 1
        end
        count = count + total
    end
    snapshot.countsByTemplate[templateId] = count
    return count
end

---@type fun(helper: HelperTreasureTable, containerID: string, candidates: TreasureEntry[], snapshot: ContainerInventorySnapshot): integer
local refillContainerWithSnapshot

--- Groups candidate entries into per-template aggregates and alternative groups.
---@param candidates TreasureEntry[]
---@return TreasureRefillAggregate[], TreasureAlternativeGroup[]
local function collectRefillTargets(candidates)
    ---@type TreasureRefillAggregate[]
    local aggregates = {}
    ---@type table<string, TreasureRefillAggregate>
    local aggregateById = {}
    ---@type TreasureAlternativeGroup[]
    local groups = {}

    for _, entry in ipairs(candidates) do
        if entry.Alternatives then
            table.insert(groups, entry)
        else
            local aggregate = aggregateById[entry.Id]
            if not aggregate then
                -- Every copy of a template has the same InventoryList, so one copy's contents describe all copies
                aggregate = {
                    Id = entry.Id,
                    MinAmount = 0,
                    NestedItems = entry.NestedItems,
                }
                aggregateById[entry.Id] = aggregate
                table.insert(aggregates, aggregate)
            elseif #aggregate.NestedItems == 0 and #entry.NestedItems > 0 then
                aggregate.NestedItems = entry.NestedItems
            end
            aggregate.MinAmount = aggregate.MinAmount + entry.MinAmount
        end
    end
    return aggregates, groups
end

--- Refills one aggregated template in a container and repairs existing copies.
---@param helper HelperTreasureTable
---@param containerID string
---@param aggregate TreasureRefillAggregate
---@param snapshot ContainerInventorySnapshot
---@return integer refilledCount
local function refillAggregate(helper, containerID, aggregate, snapshot)
    local refilledCount = 0
    -- New copies get their contents from native InventoryList generation, so only existing copies are repaired
    local existingCopies = {}
    if #aggregate.NestedItems > 0 then existingCopies = snapshot.itemsByTemplate[aggregate.Id] or {} end

    local currentCount = getTemplateCount(snapshot, aggregate.Id)
    local itemsToAdd = aggregate.MinAmount - currentCount
    if itemsToAdd > 0 and Ext.IsServer() then
        local itemName = aggregate.Id
        if VCHelpers.Loca and VCHelpers.Loca.GetTranslatedStringFromTemplateUUID then
            local localizedName = VCHelpers.Loca:GetTranslatedStringFromTemplateUUID(aggregate.Id)
            if localizedName then itemName = localizedName end
        end
        VCDebug(2, "Adding %s copies of item '%s' to inventory %s", itemsToAdd, itemName, containerID)
        Osi.TemplateAddTo(aggregate.Id, containerID, itemsToAdd, 0)
        snapshot.countsByTemplate[aggregate.Id] = currentCount + itemsToAdd
        snapshot.presentTemplates[aggregate.Id] = true
        refilledCount = refilledCount + 1
    end

    for _, copy in ipairs(existingCopies) do
        -- Several occurrences of one group can list the same copy; its added items arrive asynchronously
        if not snapshot.repairedCopies[copy.Guid] then
            snapshot.repairedCopies[copy.Guid] = true
            refilledCount = refilledCount
                + helper:RefillContainerWithTreasureCandidates(copy.Guid, aggregate.NestedItems)
        end
    end
    return refilledCount
end

--- Refills one pick-N alternative group in a container.
--- Known limit: when one pick group occurs twice, an empty container gets one pick, because the second occurrence matches the first one's items.
---@param helper HelperTreasureTable
---@param containerID string
---@param group TreasureAlternativeGroup
---@param snapshot ContainerInventorySnapshot
---@return integer refilledCount
local function refillAlternativeGroup(helper, containerID, group, snapshot)
    if snapshot.visitedGroups[group] then return 0 end
    snapshot.visitedGroups[group] = true
    local refilledCount = 0
    local matchMemo = {}
    local matchedAny = false
    for _, alternative in ipairs(group.Alternatives) do
        if hasAnyEntry(alternative.Candidates, snapshot.presentTemplates, matchMemo) then
            matchedAny = true
            refilledCount = refilledCount
                + refillContainerWithSnapshot(helper, containerID, alternative.Candidates, snapshot)
        end
    end
    if not matchedAny then
        for _, alternative in ipairs(getMostFrequentAlternatives(group)) do
            refilledCount = refilledCount
                + refillContainerWithSnapshot(helper, containerID, alternative.Candidates, snapshot)
        end
    end
    return refilledCount
end

--- Refills a container using a single-pass direct inventory snapshot.
---@param helper HelperTreasureTable
---@param containerID string
---@param candidates TreasureEntry[]
---@param snapshot ContainerInventorySnapshot
---@return integer refilledCount
refillContainerWithSnapshot = function(helper, containerID, candidates, snapshot)
    local aggregates, groups = collectRefillTargets(candidates)
    local refilledCount = 0
    for _, aggregate in ipairs(aggregates) do
        refilledCount = refilledCount + refillAggregate(helper, containerID, aggregate, snapshot)
    end
    for _, group in ipairs(groups) do
        refilledCount = refilledCount + refillAlternativeGroup(helper, containerID, group, snapshot)
    end
    return refilledCount
end

--- Refills a container to the summed minimum quantity for each candidate ID.
--- For a pick-N subtable, repairs matching present alternatives or adds the N most frequent alternatives when none is present.
--- Callers must serialize calls per container: Osi.TemplateAddTo is asynchronous, so a second call before the items arrive sees the same deficit and adds it again.
---@param containerID string The ID of the container to refill.
---@param candidates TreasureEntry[]? The candidates returned by ResolveTreasureTableCandidates.
---@return integer refilledCount Number of distinct templates refilled.
function VCHelpers.TreasureTable:RefillContainerWithTreasureCandidates(containerID, candidates)
    if not containerID or containerID == "" or not candidates then return 0 end

    local snapshot = buildContainerSnapshot(containerID)
    return refillContainerWithSnapshot(self, containerID, candidates, snapshot)
end
