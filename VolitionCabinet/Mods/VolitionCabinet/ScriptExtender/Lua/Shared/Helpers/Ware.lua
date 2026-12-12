--[[
--- This file contains helper functions related to managing wares in the game.
--- DontAddToHotbar is strangely used to mark items as wares in the game. There has been no indication of any side effects of using this flag.
--]]

---@class HelperWare: Helper
VCHelpers.Ware = _Class:Create("HelperWare", Helper)

--- Check if an object is a ware.
---@param object string|userdata
---@return boolean
function VCHelpers.Ware:IsWare(object)
    if type(object) == "string" then
        local objectEntity = Ext.Entity.Get(object)
        if objectEntity ~= nil then
            return objectEntity.ServerItem and objectEntity.ServerItem.DontAddToHotbar == true
        end
    elseif type(object) == "userdata" then
        return object.ServerItem and object.ServerItem.DontAddToHotbar == true
    end

    return false
end

--- Mark an item (and all members if stacked) as a ware.
---@param item string|userdata
function VCHelpers.Ware:MarkAsWare(item)
    if not VCHelpers.Inventory:IsProbablyQuestItem(item) then
        local elements = VCHelpers.Inventory:GetStackElements(item)
        for _, stackEntity in ipairs(elements) do
            if stackEntity.ServerItem then stackEntity.ServerItem.DontAddToHotbar = true end
        end
    end
end
