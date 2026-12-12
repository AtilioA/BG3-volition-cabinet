---@class HelperInventory: Helper
VCHelpers.Inventory = _Class:Create("HelperInventory", Helper)

local EQUIPMENT_SLOT_ALIASES = {
    MeleeMainHand = "MainHand",
    MeleeOffHand = "OffHand",
}

--- Returns a name-sorted array of all items in an object's inventory
---@param object any
---@param primaryOnly? boolean
---@param shallow? boolean
---@return {Entity:EntityHandle, Guid:Guid, Name:string, TemplateId:string, TemplateName:string}[]
function VCHelpers.Inventory:GetInventory(object, primaryOnly, shallow)
    local items = {}
    local entity = VCHelpers.Object:GetEntity(object)
    if entity == nil then return items end

    local inventory = entity.InventoryOwner
    if inventory == nil then return items end

    local function processItem(item)
        if item == nil then return nil end

        if item.Uuid == nil then return nil end

        local guid = ""
        if item.Uuid then guid = item.Uuid.EntityUuid end
        local info = {
            Entity = item,
            Guid = guid,
            Name = VCHelpers.Loca:GetDisplayName(item),
            TemplateId = "",
            TemplateName = "",
        }

        local esvObject = VCHelpers.Object:GetObject(item)
        if esvObject ~= nil then
            info.TemplateId = esvObject.Template.Id
            info.TemplateName = esvObject.Template.Name
        end

        table.insert(items, info)

        if not shallow and item.InventoryOwner ~= nil then
            for _, itemInfo in ipairs(self:GetInventory(item)) do
                table.insert(items, itemInfo)
            end
        end
    end

    local inventoryCount = #inventory.Inventories
    if primaryOnly then inventoryCount = 1 end
    for i = 1, inventoryCount do
        if inventory.Inventories[i] and inventory.Inventories[i].InventoryContainer then
            for _, itemObj in pairs(inventory.Inventories[i].InventoryContainer.Items) do
                processItem(itemObj.Item)
            end
        end
    end

    table.sort(items, function(a, b)
        return a.Name < b.Name
    end)
    return items
end

---@param object GUIDSTRING|EntityHandle
---@return EntityHandle|nil
function VCHelpers.Inventory:GetHolder(object)
    local entity = nil
    if type(object) == "string" then
        entity = VCHelpers.Object:GetEntity(object)
    else
        entity = object
    end

    if entity ~= nil and entity.InventoryMember ~= nil then
        return entity.InventoryMember.Inventory.InventoryIsOwned.Owner
    end

    return nil
end

---@param object any
---@return EntityHandle|nil
function VCHelpers.Inventory:GetOwner(object)
    local entity = VCHelpers.Object:GetEntity(object)
    if entity ~= nil and entity.OwneeCurrent ~= nil then return entity.OwneeCurrent.Ownee end
end

---@param item EntityHandle|Guid
---@param holder EntityHandle|Guid
---@return boolean
function VCHelpers.Inventory:ItemIsInInventory(item, holder)
    local itemEntity = VCHelpers.Object:GetEntity(item)
    local holderEntity = VCHelpers.Object:GetEntity(holder)
    if itemEntity ~= nil and holderEntity ~= nil then
        local parentInventory = itemEntity.InventoryMember
            and itemEntity.InventoryMember.Inventory.InventoryIsOwned.Owner
        while parentInventory do
            if parentInventory == holderEntity then
                return true
            else
                parentInventory = parentInventory.InventoryMember
                    and parentInventory.InventoryMember.Inventory.InventoryIsOwned.Owner
            end
        end
    end
    return false
end

---@param template Guid
---@param holder EntityHandle|Guid
---@param recursive? boolean
---@return EntityHandle|nil
---@param helper HelperInventory
---@param template Guid
---@param templateID string
---@param itemObj any
---@param recursive boolean
---@return EntityHandle|nil
local function findItemWithTemplate(helper, template, templateID, itemObj, recursive)
    local esvItem = VCHelpers.Object:GetItemObject(itemObj.Item)
    if esvItem == nil then return nil end
    local itemTemplate = esvItem.Template
    if itemTemplate.Name == templateID or itemTemplate.TemplateName == templateID or itemTemplate.Id == templateID then
        return itemObj.Item
    end
    if recursive then return helper:GetItemTemplateInInventory(template, itemObj.Item.Uuid.EntityUuid, recursive) end
    return nil
end

function VCHelpers.Inventory:GetItemTemplateInInventory(template, holder, recursive)
    recursive = recursive ~= false

    local templateID = VCHelpers.Format:GetTemplateName(template)
    local holderEntity = VCHelpers.Object:GetEntity(holder)
    if holderEntity == nil then return nil end
    local inventory = holderEntity.InventoryOwner
    if inventory == nil then return nil end
    for _, container in pairs(inventory.Inventories) do
        for _, itemObj in pairs(container.InventoryContainer.Items) do
            local containedItem = findItemWithTemplate(self, template, templateID, itemObj, recursive)
            if containedItem ~= nil then return containedItem end
        end
    end
    return nil
end

---@param template Guid
---@param holder any
---@param primaryOnly? boolean
---@param shallow? boolean
---@return EntityHandle[]
function VCHelpers.Inventory:GetAllItemsWithTemplateInInventory(template, holder, primaryOnly, shallow)
    local items = {}
    for _, item in pairs(self:GetInventory(holder, primaryOnly, shallow)) do
        if item.TemplateId == template then table.insert(items, item) end
    end
    return items
end

---@param template string
---@param holder EntityHandle|Guid
---@return boolean
---@param helper HelperInventory
---@param template string
---@param templateGuid string|nil
---@param itemObj any
---@return boolean
local function itemMatchesTemplate(helper, template, templateGuid, itemObj)
    local object = VCHelpers.Object:GetItemObject(itemObj.Item)
    if object == nil then return false end
    local itemTemplate = object.Template
    if
        itemTemplate.Name == template
        or itemTemplate.TemplateName == templateGuid
        or itemTemplate.Id == templateGuid
    then
        return true
    end
    return helper:ItemTemplateIsInInventory(template, itemObj.Item.Uuid.EntityUuid)
end

function VCHelpers.Inventory:ItemTemplateIsInInventory(template, holder)
    local templateGuid = VCHelpers.Format:Guid(template)
    local holderEntity = VCHelpers.Object:GetEntity(holder)
    if holderEntity == nil then return false end
    local inventory = holderEntity.InventoryOwner
    if inventory == nil then return false end
    for _, container in pairs(inventory.Inventories) do
        for _, itemObj in pairs(container.InventoryContainer.Items) do
            if itemMatchesTemplate(self, template, templateGuid, itemObj) then return true end
        end
    end
    return false
end

--- Refill a inventory with a certain quantity of an specific item.
---@param templateUUID string The UUID of the item
---@param quantity integer The quantity of copies of the item to add
---@param inventoryUUID string The UUID of the inventory
---@return boolean - True if the item was added to the inventory, false otherwise
-- bg3-lint: allow BG3-MOVABLE -- Shared callers; returns false on the client.
function VCHelpers.Inventory:RefillInventoryWithItem(templateUUID, quantity, inventoryUUID)
    if not Ext.IsServer() then return false end
    -- Get all items of the same template in the inventory
    local inventoryItems =
        VCHelpers.Inventory:GetAllItemsWithTemplateInInventory(templateUUID, inventoryUUID, true, true)

    -- Get the total number of items in the inventory, including different stacks
    local totalItemCount = 0
    for _, itemInfo in ipairs(inventoryItems) do
        local exact, total = Osi.GetStackAmount(itemInfo.Guid)
        totalItemCount = totalItemCount + total
    end

    -- Compute the difference between the number of items in the inventory and the desired quantity
    local itemsToAdd = quantity - totalItemCount

    -- Add the difference to the inventory, if any
    if itemsToAdd > 0 then
        local itemName = VCHelpers.Loca:GetTranslatedStringFromTemplateUUID(templateUUID) or templateUUID
        VCDebug(2, "Adding %s copies of item '%s' to inventory %s", itemsToAdd, itemName, inventoryUUID)
        Osi.TemplateAddTo(templateUUID, inventoryUUID, itemsToAdd, 0)
        return true
    end

    return false
end

---@param item any
---@return EntityHandle|nil
function VCHelpers.Inventory:GetStackRoot(item)
    local entity = VCHelpers.Object:GetItem(item)
    if entity == nil or (entity.IsAlive ~= nil and not entity:IsAlive()) then return nil end
    if entity.InventoryStackMember and entity.InventoryStackMember.Stack then
        local stackRoot = entity.InventoryStackMember.Stack
        if stackRoot.IsAlive == nil or stackRoot:IsAlive() then return stackRoot end
    end
    return entity
end

---@param item any
---@return EntityHandle[]
function VCHelpers.Inventory:GetStackElements(item)
    local root = self:GetStackRoot(item)
    if root == nil then return {} end
    if root.InventoryStack and root.InventoryStack.Elements and #root.InventoryStack.Elements > 0 then
        local elements = {}
        for _, stackEntity in pairs(root.InventoryStack.Elements) do
            if stackEntity ~= nil and (stackEntity.IsAlive == nil or stackEntity:IsAlive()) then
                table.insert(elements, stackEntity)
            end
        end
        return elements
    end
    return { root }
end

---@param item any
---@return boolean
function VCHelpers.Inventory:IsMainStackEntity(item)
    local entity = VCHelpers.Object:GetItem(item)
    return entity ~= nil and entity.InventoryStack ~= nil
end

---@param item any
-- bg3-lint: allow BG3-MOVABLE -- Shared callers; no-ops on the client.
function VCHelpers.Inventory:DestroyEntireStack(item)
    if not Ext.IsServer() then return end
    local entity = VCHelpers.Object:GetItem(item)
    if entity == nil or entity.InventoryStackMember == nil then return end

    local mainEntity = entity.InventoryStackMember.Stack
    for _, stackEntity in pairs(mainEntity.InventoryStack.Arr_u64) do
        Osi.RequestDelete(stackEntity.Uuid.EntityUuid)
    end
end

---@param mainEntity EntityHandle
---@param n integer
---@return boolean
-- bg3-lint: allow BG3-MOVABLE -- Only called by the server-guarded DestroyItemOrStack.
local function deleteFromStack(mainEntity, n)
    if not Ext.IsServer() then return false end
    local elements = mainEntity.InventoryStack.Elements
    local stackSize = #elements
    if stackSize == 0 then return false end
    if n >= stackSize then
        Osi.RequestDelete(mainEntity.Uuid.EntityUuid)
        return true
    end

    local deleted = 0
    local rootUuid = mainEntity.Uuid.EntityUuid
    -- Prefer deleting non-root elements first
    for _, stackEntity in pairs(elements) do
        if deleted >= n then break end
        local stackUuid = stackEntity.Uuid.EntityUuid
        if stackUuid ~= rootUuid then
            Osi.RequestDelete(stackUuid)
            deleted = deleted + 1
        end
    end

    -- If we still need to delete more, only delete root if it's the last remaining one
    if deleted < n and stackSize - deleted <= 1 then
        Osi.RequestDelete(rootUuid)
        deleted = deleted + 1
    end
    return deleted > 0
end

---@param item any
---@param n? integer
-- bg3-lint: allow BG3-MOVABLE -- Shared callers; returns false on the client.
function VCHelpers.Inventory:DestroyItemOrStack(item, n)
    if not Ext.IsServer() then return false end
    local entity = VCHelpers.Object:GetItem(item)
    if not entity then return false end

    n = n or 1

    -- Non-stacked item
    if entity.InventoryStack == nil and entity.InventoryStackMember == nil then
        Osi.RequestDelete(entity.Uuid.EntityUuid)
        return true
    end

    -- Resolve stack root
    local mainEntity = entity
    if entity.InventoryStackMember and entity.InventoryStackMember.Stack then
        mainEntity = entity.InventoryStackMember.Stack
    end

    if not mainEntity or not mainEntity.InventoryStack or not mainEntity.InventoryStack.Elements then
        -- Fallback: treat as normal item
        Osi.RequestDelete(entity.Uuid.EntityUuid)
        return true
    end

    return deleteFromStack(mainEntity, n)
end

---@param object any
---@param slot StatsItemSlot|EQUIPMENTSLOTNAME|integer
---@return EntityHandle|nil
function VCHelpers.Inventory:GetEquippedItem(object, slot)
    local entity = VCHelpers.Object:GetCharacter(object)
    if entity ~= nil then
        local equippedItems = entity.InventoryOwner.Inventories[2]
        if equippedItems ~= nil then
            local equipmentSlot
            if type(slot) == "string" then
                if slot == "Melee Main Weapon" then
                    slot = "MeleeMainHand"
                elseif slot == "Melee Offhand Weapon" then
                    slot = "MeleeOffHand"
                elseif slot == "Ranged Main Weapon" then
                    slot = "RangedMainHand"
                elseif slot == "Ranged Offhand Weapon" then
                    slot = "RangedOffHand"
                end
                local slotInfo = Ext.Enums.StatsItemSlot[slot]
                if slotInfo == nil and EQUIPMENT_SLOT_ALIASES[slot] then
                    slotInfo = Ext.Enums.StatsItemSlot[EQUIPMENT_SLOT_ALIASES[slot]]
                end
                if slotInfo == nil then return nil end
                equipmentSlot = slotInfo.Value
            else
                equipmentSlot = slot
            end

            if equippedItems.InventoryContainer.Items[equipmentSlot] ~= nil then
                return equippedItems.InventoryContainer.Items[equipmentSlot].Item
            end
        end
    end
    return nil
end

---@param treasureTable string
---@param target? any
---@param level? integer
---@param finder? any
---@param generateInBag? boolean
-- bg3-lint: allow BG3-MOVABLE -- Shared callers; no-ops on the client.
function VCHelpers.Inventory:GenerateTreasureTable(treasureTable, target, level, finder, generateInBag)
    if not Ext.IsServer() then return end
    target = VCHelpers.Object:GetEntity(target or Osi.GetHostCharacter())
    local targetGuid = target.Uuid.EntityUuid
    if level == nil then
        if Osi.IsItem(targetGuid) == 1 then
            level = -1
        else
            level = Osi.GetLevel(targetGuid)
        end
    end

    if finder == nil then
        if Osi.IsItem(targetGuid) == 1 then
            finder = Osi.GetHostCharacter()
        else
            finder = targetGuid
        end
    end

    if generateInBag then
        local bag = Osi.CreateAt("3e6aac21-333b-4812-a554-376c2d157ba9", 0, 0, 0, 0, 0, "")
        Osi.GenerateTreasure(bag, treasureTable, level, finder)
        Osi.ToInventory(bag, targetGuid)
    else
        Osi.GenerateTreasure(targetGuid, treasureTable, level, finder)
    end
end

---@param item any
---@return boolean
function VCHelpers.Inventory:IsItemInPartyInventory(item)
    local itemEntity = VCHelpers.Object:GetEntity(item)
    if itemEntity == nil then return false end

    local topOwner = nil
    local current = itemEntity.InventoryMember
        and itemEntity.InventoryMember.Inventory
        and itemEntity.InventoryMember.Inventory.InventoryIsOwned
        and itemEntity.InventoryMember.Inventory.InventoryIsOwned.Owner
    while current do
        topOwner = current
        current = current.InventoryMember
            and current.InventoryMember.Inventory
            and current.InventoryMember.Inventory.InventoryIsOwned
            and current.InventoryMember.Inventory.InventoryIsOwned.Owner
    end

    if topOwner == nil then return false end
    if topOwner.PartyMember ~= nil then return true end
    if Ext.IsServer() and topOwner.Uuid ~= nil then return Osi.IsPartyMember(topOwner.Uuid.EntityUuid, 1) == 1 end
    return false
end

--- Check if item is (probably) quest related. Adapted from Fararagi (this was from the Auto Sell Loot mod though, not Mark Book as Read)
---@param item GUIDSTRING|ItemEntity
---@return boolean
-- bg3-lint: allow BG3-MOVABLE -- Shared callers; returns false on the client.
function VCHelpers.Inventory:IsProbablyQuestItem(item)
    if not Ext.IsServer() then return false end
    if type(item) == "string" then
        ---@cast item string
        return Osi.IsStoryItem(item) == 1
            or VCHelpers.String:StringContains(Osi.GetStatString(item), "quest")
            or VCHelpers.String:StringContains(item, "quest")
    elseif type(item) == "userdata" then
        ---@cast item ItemEntity
        local uuid = item.Uuid.EntityUuid or VCHelpers.Format.NullUuid
        return Osi.IsStoryItem(uuid) == 1
            or VCHelpers.String:StringContains(item.Data.StatsId, "quest")
            or VCHelpers.String:StringContains(item.ServerItem.Template.Name, "quest")
    else
        return false
    end
end

--- Get the inventory of the camp chest
---@param shallow? boolean
function VCHelpers.Inventory:GetCampChestInventory(shallow)
    local chestGUID = VCHelpers.Camp:GetChestTemplateUUID()
    if chestGUID then
        return VCHelpers.Inventory:GetInventory(chestGUID, true, shallow)
    else
        return {}
    end
end

---@param item Guid
---@param recursive? boolean
---@return boolean
function VCHelpers.Inventory:IsItemInCampChest(item, recursive)
    local chestGUID = VCHelpers.Camp:GetChestTemplateUUID()
    if chestGUID then
        return VCHelpers.Inventory:GetItemTemplateInInventory(item, chestGUID, recursive) ~= nil
    else
        return false
    end
end
