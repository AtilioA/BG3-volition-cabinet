--[[
--- This file contains helper functions related to managing/detecting lootable objects in the game.
--]]

---@class HelperLootable: Helper
VCHelpers.Lootable = _Class:Create("HelperLootable", Helper)

--- Checks if the given object is a corpse.
---@param object GUIDSTRING|EntityHandle
---@return boolean
-- bg3-lint: allow BG3-MOVABLE -- Shared callers; returns false on the client.
function VCHelpers.Lootable:IsCorpse(object)
    if not Ext.IsServer() then return false end
    if Osi.IsDead(object) ~= 1 then return false end
    return VCHelpers.Inventory:GetInventory(object, true, true) ~= nil
end

---Checks if the given object is knocked out.
---@param object GUIDSTRING|EntityHandle
---@return boolean
function VCHelpers.Lootable:IsKnockedOut(object)
    local objectEntityComponents = Ext.Entity.Get(object)
    return objectEntityComponents ~= nil
        and objectEntityComponents.CanBeLooted ~= nil
        and objectEntityComponents.CanBeLooted.Flags ~= 0
end

---Checks if the given object is a buried chest.
---@param object GUIDSTRING|EntityHandle
---@return boolean
function VCHelpers.Lootable:IsBuriedChest(object)
    local objectEntity = Ext.Entity.Get(object)
    if objectEntity and objectEntity.ServerItem and objectEntity.ServerItem.Template then
        local TemplateName = objectEntity.ServerItem.Template.Name
        return string.find(TemplateName, "BuriedChest", 1, true) ~= nil
    end
    return false
end

---Checks if the given object is lootable.
---@param object GUIDSTRING|EntityHandle
---@return boolean
function VCHelpers.Lootable:IsLootable(object)
    local isLootable = (Ext.IsServer() and Osi.IsContainer(object) == 1)
        or VCHelpers.Lootable:IsCorpse(object)
        or VCHelpers.Lootable:IsKnockedOut(object)

    return isLootable and not VCHelpers.Lootable:IsBuriedChest(object)
end
