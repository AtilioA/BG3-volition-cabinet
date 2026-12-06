---@class HelperTeleporting: Helper
VCHelpers.Teleporting = _Class:Create("HelperTeleporting", Helper)

--- Checks if a character is currently in dialogue
---@param character string The character to check
---@return boolean isInDialogue True if the character is in dialogue, false otherwise
function VCHelpers.Teleporting:IsCharacterInDialogue(character)
    if not character then return false end

    local success, inDialogue = xpcall(function()
        local entity = Ext.Entity.Get(character)
        local result = false
        if entity and entity.ServerCharacter then result = entity.ServerCharacter.Flags.InDialog end
        return result
    end, function(err)
        VCWarn(1, "Error checking if character is in dialogue: " .. tostring(err))
        return false
    end)

    if success and inDialogue then return true end
    return false
end

--- Checks if a character can be teleported based on game state
---@param character string The character to check
---@param settings table|nil Settings for the check (IgnoreDialogue, IgnoreRestricted)
---@return boolean canTeleport True if the character can be teleported, false otherwise
---@return string? reason The reason why teleport is blocked, if any
function VCHelpers.Teleporting:CanCharacterTeleport(character, settings)
    if not character then return false, "Invalid character" end

    settings = settings or {}
    -- Default to true if nil, so we check by default
    local checkDialogue = settings.IgnoreDialogue ~= false
    local checkRestricted = settings.IgnoreRestricted ~= false

    -- Check if character is in dialogue
    if checkDialogue and self:IsCharacterInDialogue(character) then return false, "Character is in dialogue" end

    -- Check fast travel and movement restrictions
    -- bg3-lint: allow BG3-MOVABLE -- Only called by the shared CanCharacterTeleport check.
    local function isRestricted()
        if not Ext.IsServer() then return false end
        return next(Osi.DB_InDangerZone:Get(character, nil)) ~= nil
            or next(Osi.DB_FastTravelBlock_BlockedZone_StatusSet:Get(character)) ~= nil
            or next(Osi.DB_FastTravelBlock_CantMove_StatusSet:Get(character)) ~= nil
            or next(Osi.DB_FastTravelBlock_Arrested_StatusSet:Get(character)) ~= nil
            or next(Osi.DB_FastTravelBlock_CampNightMode_StatusSet:Get(character)) ~= nil
            or next(Osi.DB_FastTravelBlock_FugitiveInPrison_StatusSet:Get(character, nil)) ~= nil
    end

    if checkRestricted then
        local success, restricted = xpcall(isRestricted, function(err)
            VCWarn(
                1,
                "Error checking teleport restrictions for character " .. tostring(character) .. ": " .. tostring(err)
            )
            return false
        end)

        if success and restricted then return false, "Teleport restricted by game state" end
    end

    return true
end

--- Teleports a character and summons to the specified position.
--- It is just a wrapper for Osi.TeleportToPosition teleporting only summons + snapping to ground.
---@param character string
---@param x number
---@param y number
---@param z number
---@param vfx GUIDSTRING | nil The VFX to play when teleporting the character.
---@param settings table | nil Settings for the teleport check.
-- bg3-lint: allow BG3-TOO-MANY-PARAMS -- Public teleport signature with trailing optional settings.
function VCHelpers.Teleporting:TeleportToPosition(character, x, y, z, vfx, settings)
    if not character or not x or not y or not z then
        VCWarn(0, "VCHelpers.Teleporting:TeleportToPosition() - Invalid parameters provided.")
        return
    end
    if not Ext.IsServer() then return end

    local canTeleport, reason = self:CanCharacterTeleport(character, settings)
    if not canTeleport then
        VCDebug(1, "Skipping teleport for character " .. tostring(character) .. ": " .. (reason or "Unknown reason"))
        return
    end

    if vfx then
        Osi.PlayEffect(character, vfx)
        Osi.ApplyStatus(character, vfx, 1, 0, character)
    end

    Osi.TeleportToPosition(character, x, y, z, "VCTeleportToPosition_" .. character, 0, 0, 1, 0, 1)
end

--- Teleports linked/grouped party members to the specified character's position.
--- This is better than teleporting the character to itself with teleportLinkedCharacters set to true since it will not interrupt the character's current action.
---@param character string
function VCHelpers.Teleporting:TeleportLinkedPartyMembersToCharacter(character)
    local otherPartyMembers = VCHelpers.Character:GetCharactersLinkedWith(character)
    if #otherPartyMembers > 0 then
        VCHelpers.Teleporting:TeleportCharactersToCharacter(character, otherPartyMembers)
    else
        VCWarn(0, "VCHelpers.Teleporting:TeleportLinkedPartyMembersToCharacter() - No linked party members found.")
    end
end

--- Teleports a table of characters to the specified character's position.
--- This is useful for moving a group of characters to a leader's position.
---@param targetCharacter string
---@param charactersToTeleport table
---@param vfx GUIDSTRING | nil The VFX to play when teleporting the characters.
---@param settings table | nil Settings for the teleport check.
function VCHelpers.Teleporting:TeleportCharactersToCharacter(targetCharacter, charactersToTeleport, vfx, settings)
    if not targetCharacter or #charactersToTeleport == 0 then return end
    if not Ext.IsServer() then return end

    -- Check if target character can be teleported to
    local canTeleport, reason = self:CanCharacterTeleport(targetCharacter, settings)
    if not canTeleport then
        VCDebug(
            1,
            "Skipping teleport to character " .. tostring(targetCharacter) .. ": " .. (reason or "Unknown reason")
        )
        return
    end

    local x, y, z = Osi.GetPosition(targetCharacter)
    if not x or not y or not z then
        VCWarn(0, "VCHelpers.Teleporting:TeleportCharactersToCharacter() - Target character position not found.")
        return
    end

    for _, character in ipairs(charactersToTeleport) do
        VCHelpers.Teleporting:TeleportToPosition(character, x, y, z, vfx, settings)
    end
end
