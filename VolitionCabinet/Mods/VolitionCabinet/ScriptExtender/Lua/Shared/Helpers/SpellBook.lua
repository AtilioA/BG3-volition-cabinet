---@class HelperSpellBook: Helper
VCHelpers.SpellBook = _Class:Create("HelperSpellBook", Helper)

---@param list table[]
---@param matches fun(spell: table): boolean
---@param firstOnly boolean
---@return boolean edited
local function removeMatching(list, matches, firstOnly)
    local edited = false
    for i, spell in ipairs(list) do
        if matches(spell) then
            table.remove(list, i)
            edited = true
            if firstOnly then break end
        end
    end
    return edited
end

-- Spells from scrolls are sourceType "ActiveDefense"
---@param object any
---@param learnedSpell string
---@param sourceType SpellSourceType
---@param class Guid
function VCHelpers.SpellBook:RemoveSpell(object, learnedSpell, sourceType, class)
    local entity = VCHelpers.Object:GetEntity(object)
    if entity == nil then return end

    ---@param spellId table
    ---@return boolean
    local function idMatches(spellId)
        return spellId.OriginatorPrototype == learnedSpell and spellId.SourceType == sourceType
    end

    if entity.HotbarContainer ~= nil then
        local hotbar = Ext.Types.Serialize(entity.HotbarContainer)
        local editedHotbar = false
        for containerName, container in pairs(hotbar.Containers) do
            for i, subContainer in ipairs(container) do
                local elements = hotbar.Containers[containerName][i].Elements
                if
                    removeMatching(elements, function(spell)
                        return idMatches(spell.SpellId)
                    end, false)
                then
                    editedHotbar = true
                end
            end
        end

        if editedHotbar then
            Ext.Types.Unserialize(entity.HotbarContainer, hotbar)
            entity:Replicate("HotbarContainer")
        end
    end

    ---@param componentName string
    ---@param getList fun(serialized: table): table[]
    ---@param matches fun(spell: table): boolean
    ---@param useUnserialize boolean
    local function removeFromComponent(componentName, getList, matches, useUnserialize)
        local component = entity[componentName]
        if component == nil then return end
        local serialized = Ext.Types.Serialize(component)
        if removeMatching(getList(serialized), matches, true) then
            if useUnserialize then
                Ext.Types.Unserialize(component, serialized)
            else
                Ext.Types.Serialize(component, serialized)
            end
            entity:Replicate(componentName)
        end
    end

    removeFromComponent("LearnedSpells", function(serialized)
        return serialized.field_18[class]
    end, function(spell)
        return spell == learnedSpell
    end, true)
    removeFromComponent("SpellBook", function(serialized)
        return serialized.Spells
    end, function(spell)
        return idMatches(spell.Id)
    end, true)
    removeFromComponent("PlayerPrepareSpell", function(serialized)
        return serialized.Spells
    end, function(spell)
        return idMatches(spell)
    end, false)
    removeFromComponent("SpellBookPrepares", function(serialized)
        return serialized.PreparedSpells
    end, function(spell)
        return idMatches(spell)
    end, true)
    removeFromComponent("SpellContainer", function(serialized)
        return serialized.Spells
    end, function(spell)
        return idMatches(spell.SpellId)
    end, true)
end

local skills = {
    Projectile_RayOfFrost_Monk = true,
}

-- Character must have passive with "DynamicAnimationTag" "c4598bdb-fc07-40dd-a62c-90cc138bd76f"
---@param object Guid
-- bg3-lint: allow BG3-MOVABLE -- Shared callers; no-ops on the client.
function VCHelpers.SpellBook:SetMonkAnimations(object)
    if not Ext.IsServer() then return end
    Osi.AddBoosts(object, "ActionResource(KiPoint, 10, 0)", "", object)
    Osi.ApplyStatus(object, "FOCUSCORE_MONKANIMATION", -1)
    Osi.AddSpell(object, "Projectile_RayOfFrost_Monk")

    local progression = "c4598bdb-fc07-40dd-a62c-90cc138bd76f" -- Monk
    local source = "Progression1"
    local spellUUID = "d136c5d9-0ff0-43da-acce-a74a07f8d6bf"

    local entity = Ext.Entity.Get(object)
    if entity == nil then return end

    ---@param spells table[]
    ---@param getSpellId fun(spell: table): table
    ---@param onMatch fun(spellId: table, spell: table)
    local function forEachSkillSpell(spells, getSpellId, onMatch)
        for _, spell in pairs(spells) do
            local spellId = getSpellId(spell)
            if skills[spellId.OriginatorPrototype] then onMatch(spellId, spell) end
        end
    end

    ---@param componentName string
    ---@param getSpells fun(): table[]
    ---@param getSpellId fun(spell: table): table
    ---@param setSpellUUID boolean
    ---@param replicate boolean
    local function updateComponentSpells(componentName, getSpells, getSpellId, setSpellUUID, replicate)
        if entity[componentName] == nil then return end
        forEachSkillSpell(getSpells(), getSpellId, function(spellId, spell)
            spellId.SourceType = source
            spellId.ProgressionSource = progression
            if setSpellUUID then spell.SpellUUID = spellUUID end
            if replicate then entity:Replicate(componentName) end
        end)
    end

    ---@param spell table
    ---@return table
    local function identity(spell)
        return spell
    end

    ---@param spell table
    ---@return table
    local function getId(spell)
        return spell.Id
    end

    ---@param spell table
    ---@return table
    local function getSpellIdField(spell)
        return spell.SpellId
    end

    if entity.HotbarContainer ~= nil then
        for _, container in pairs(entity.HotbarContainer.Containers) do
            for _, subContainer in ipairs(container) do
                forEachSkillSpell(subContainer.Elements, getSpellIdField, function(spellId)
                    spellId.SourceType = source
                    spellId.ProgressionSource = progression
                    entity:Replicate("HotbarContainer")
                end)
            end
        end
    end

    updateComponentSpells("SpellBook", function()
        return entity.SpellBook.Spells
    end, getId, true, true)
    updateComponentSpells("AddedSpells", function()
        return entity.AddedSpells.Spells
    end, getSpellIdField, true, false)
    updateComponentSpells("PlayerPrepareSpell", function()
        return entity.PlayerPrepareSpell.Spells
    end, identity, false, true)
    updateComponentSpells("SpellBookPrepares", function()
        return entity.SpellBookPrepares.PreparedSpells
    end, identity, false, true)
    updateComponentSpells("SpellContainer", function()
        return entity.SpellContainer.Spells
    end, getSpellIdField, true, true)

    Ext.Entity.Subscribe("SpellBook", function()
        updateComponentSpells("SpellBook", function()
            return entity.SpellBook.Spells
        end, getId, true, false)
        updateComponentSpells("AddedSpells", function()
            return entity.AddedSpells.Spells
        end, getSpellIdField, true, false)
    end, entity)

    Ext.Entity.Subscribe("PlayerPrepareSpell", function()
        updateComponentSpells("PlayerPrepareSpell", function()
            return entity.PlayerPrepareSpell.Spells
        end, identity, false, false)
    end, entity)

    Ext.Entity.Subscribe("SpellBookPrepares", function()
        updateComponentSpells("SpellBookPrepares", function()
            return entity.SpellBookPrepares.PreparedSpells
        end, identity, false, false)
    end, entity)

    Ext.Entity.Subscribe("SpellContainer", function()
        updateComponentSpells("SpellContainer", function()
            return entity.SpellContainer.Spells
        end, getSpellIdField, true, false)
    end, entity)
end
