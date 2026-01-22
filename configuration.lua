local addonName, addonTable = ...

-- Global settings (not per-profile)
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

-- Profile-specific settings
function AutoInvite:SetTriggers(info, val)
	AutoInvite:DebugPrint("SetTriggers", info, val)
	local profile = self:GetActiveProfile()
	if profile then
		profile.triggers = val
	end
end

function AutoInvite:GetTriggers(info)
	local profile = self:GetActiveProfile()
	return profile and profile.triggers or ""
end

function AutoInvite:ParseTriggers()
	local profile = self:GetActiveProfile()
	local triggersStr = profile and profile.triggers or ""
	local triggers = {}
	for trigger in string.gmatch(triggersStr, "[^,]+") do
		table.insert(triggers, string.lower("*" .. trigger .. "*"))
	end
	return triggers
end

function AutoInvite:SetBlacklist(info, val)
	AutoInvite:DebugPrint("SetBlacklist", info, val)
	local profile = self:GetActiveProfile()
	if profile then
		profile.blacklist = val
	end
end

function AutoInvite:GetBlacklist(info)
	local profile = self:GetActiveProfile()
	return profile and profile.blacklist or ""
end

function AutoInvite:ParseBlacklist()
	local profile = self:GetActiveProfile()
	local blacklistStr = profile and profile.blacklist or ""
	local blacklist = {}
	for trigger in string.gmatch(blacklistStr, "[^,]+") do
		table.insert(blacklist, trigger)
	end
	return blacklist
end

function AutoInvite:GetFilteredChannels(info)
	local profile = self:GetActiveProfile()
	return profile and profile.filteredChannels or ""
end

function AutoInvite:ParseFilteredChannels()
	local profile = self:GetActiveProfile()
	local channelsStr = profile and profile.filteredChannels or ""
	local filteredChannels = {}
	for channel in string.gmatch(channelsStr, "[^,]+") do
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
