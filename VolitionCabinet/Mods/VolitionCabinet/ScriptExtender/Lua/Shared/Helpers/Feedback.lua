---@class HelperFeedback: Helper
VCHelpers.Feedback = _Class:Create("HelperFeedback", Helper)

-- bg3-lint: allow BG3-MOVABLE -- Shared callers; no-ops on the client.
function VCHelpers.Feedback:PlayEffect(guid)
    if not Ext.IsServer() then return end
    Osi.PlayEffect(Osi.GetHostCharacter(), guid)
    Osi.PlaySound(Osi.GetHostCharacter(), guid)
    Osi.PlaySoundResource(Osi.GetHostCharacter(), guid)
end
