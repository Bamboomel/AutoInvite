local addonName, addonTable = ...

function AutoInvite:SetDebug(info, val)
	AutoInvite:DebugPrint("SetDebug", info, val)
	self.db.profile.debug = val
end

function AutoInvite:GetDebug(info)
	return self.db.profile.debug
end

function AutoInvite:SetEnabled(info, val)
	AutoInvite:DebugPrint("SetEnabled", info, val)
	self.db.profile.enabled = val
end

function AutoInvite:GetEnabled(info)
	return self.db.profile.enabled
end

function AutoInvite:SetTriggers(info, val)
	AutoInvite:DebugPrint("SetTriggers", info, val)
	self.db.profile.triggers = val
end

function AutoInvite:GetTriggers(info)
	return self.db.profile.triggers
end

function AutoInvite:ParseTriggers()
	local triggers = {}
	for trigger in string.gmatch(self.db.profile.triggers, "[^,]+") do
		table.insert(triggers, string.lower("*" .. trigger .. "*"))
	end
	return triggers
end

function AutoInvite:SetBlacklist(info, val)
	AutoInvite:DebugPrint("SetBlacklist", info, val)
	self.db.profile.blacklist = val
end

function AutoInvite:GetBlacklist(info)
	return self.db.profile.blacklist
end

function AutoInvite:ParseBlacklist()
	local blacklist = {}
	for trigger in string.gmatch(self.db.profile.blacklist, "[^,]+") do
		table.insert(blacklist, trigger)
	end
	return blacklist
end

function AutoInvite:GetFilteredChannels(info)
	return self.db.profile.filteredChannels
end

function AutoInvite:ParseFilteredChannels()
	local filteredChannels = {}
	for channel in string.gmatch(self.db.profile.filteredChannels, "[^,]+") do
		table.insert(filteredChannels, string.lower(channel))
	end
	return filteredChannels
end

local bunnyLDB = ...

function AutoInvite:Toggle()
	self.db.profile.enabled = not self.db.profile.enabled
	self:Print(self.db.profile.enabled and "enabled" or "disabled")

	if self.db.profile.enabled then
		if self.db.profile.hideAutoWhispers then
			self.filterChatEventAutoInviteWhisperMessages()
		end
		if self.db.profile.hideSystemGroupMessages then
			self:filterChatEventSystemGroupMessages()
		end

		addonTable.bunnyLDB.icon = [[Interface\AddOns\AutoInvite\Textures\AutoInvite_enabled_icon.png]]
	else
		if self.db.profile.hideAutoWhispers then
			self.unfilterChatEventAutoInviteWhisperMessages()
		end
		if self.db.profile.hideSystemGroupMessages then
			self:unfilterChatEventSystemGroupMessages()
		end

		addonTable.bunnyLDB.icon = [[Interface\AddOns\AutoInvite\Textures\AutoInvite_disabled_icon.png]]
	end
end
