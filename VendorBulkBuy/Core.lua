local _, ns = ...
local B, V = ns.Buy, ns.Box

-- WoW Forever only (interface 16001). Other clients may count lots differently.
local interface = select(4, GetBuildInfo())
if type(interface) ~= "number" or interface < 16000 or interface >= 20000 then return end

B.onChange = function() V:Refresh() end
B.onEnd = function(run) V:Finished(run) end

local on = {
    PLAYER_LOGIN = function() V:Attach() end,
    PLAYER_MONEY = function() B:Answered(); V:Refresh() end,
    BAG_UPDATE_DELAYED = function() V:Refresh() end, -- room in your bags
    -- (type, message), or just the message on older clients
    UI_ERROR_MESSAGE = function(...) B:Refused((select(select("#", ...), ...))) end,
    -- The box goes too, or it would come back at the next merchant for an item
    -- they may not sell.
    MERCHANT_CLOSED = function()
        B:MerchantClosed()
        if V.frame then V.frame:Hide() end
    end,
}
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...) on[event](...) end)
for event in pairs(on) do events:RegisterEvent(event) end
