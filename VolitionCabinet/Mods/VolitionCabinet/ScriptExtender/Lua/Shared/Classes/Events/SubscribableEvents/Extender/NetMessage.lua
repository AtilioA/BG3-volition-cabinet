---@class VCNetMessageParams:VCEventParams
---@field Event LuaNetMessageEvent
---@field Channel string
---@field Message any
VCParams.NetMessage = VCEventParamsBase:Create("VCNetMessageParams")

---@class VCEventNetMessage: VCExtenderEventBase
---@field Subscribe fun(self:VCEventNetMessage, callback:fun(e:VCNetMessageParams))
-- bg3-lint: allow BG3-DEPRECATED-API -- Generic wrapper must observe every legacy channel.
Events.Extender.NetMessage = VCExtenderEventBase:CreateEvent("VCEventNetMessage", {
    ExtenderEvent = Ext.Events.NetMessage,
})

---@param e LuaNetMessageEvent
---@return VCNetMessageParams
function Events.Extender.NetMessage:CreateParams(e)
    local message = ""
    if e.Payload ~= "" then message = VCHelpers.Format:Parse(e.Payload) end
    return VCParams.NetMessage:New({
        Event = e,
        Channel = e.Channel,
        Message = message,
    })
end
