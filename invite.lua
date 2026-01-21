local addonName, addonTable = ...
local CTL = _G.ChatThrottleLib

local playersInvitedRecently = {}
local recentInviteRequests = {}
local kicked_player_queue = {}

--- @return boolean is_logging_out Whether the current player is logging out
local function isPlayerLoggingOut()
	local isLoggingOut = false
	StaticPopup_ForEachShownDialog(function(frame)
		if frame and frame:IsShown() and frame.which == "CAMP" then
			isLoggingOut = true
			return true
		end
	end)
	return isLoggingOut
end


function AutoInvite:pruneCache()
	for i, cachedPlayer in ipairs(playersInvitedRecently) do
		-- delete players that are over 5 minutes old
		if cachedPlayer.time + 300 < time() then
			self:DebugPrint("Removing ", cachedPlayer.name, " from players invited recently")
			table.remove(playersInvitedRecently, i)
		end
	end
	for i, cachedPlayer in ipairs(recentInviteRequests) do
		-- delete players that are over 1 minute old
		if cachedPlayer.time + 60 < time() then
			self:DebugPrint("Removing ", cachedPlayer.name, " from recent invite requests")
			table.remove(recentInviteRequests, i)
		end
	end
end


local function removeRealmName(name)
	return ({ strsplit("-", name) })[1]
end

--- Checks if a message contains any word from a given list, with an option to respect word boundaries.
--- @param msg string The message to search through.
--- @param listOfWords table<string> A list of words to search for in the message.
--- @param respectWordBoundaries boolean? (optional) Whether to respect word boundaries in the search. Defaults to true.
--- @return boolean The first word found in the message that matches a word from the list; false otherwise.
local function containsAnyWordFromList(msg, listOfWords, respectWordBoundaries)
	-- Default to true if not explicitly set
	respectWordBoundaries = respectWordBoundaries ~= false
	local lowerMsg = string.lower(msg)

	for _, word in ipairs(listOfWords) do
		local lowerWord = string.lower(word)
		local pattern

		if respectWordBoundaries then
			pattern = "%f[%a]" .. lowerWord .. "%f[%A]"
		else
			pattern = lowerWord
		end

		if string.find(lowerMsg, pattern) then
			return word -- Return the matched word
		end
	end

	return false -- Return false if nothing matched
end

local function containsAnyTriggersFromList(msg, listOfTriggers)
	local lowermsg = string.lower(msg)

	for _, trigger in ipairs(listOfTriggers) do
		local pattern = string.gsub(trigger, "%*", ".*")

		if string.match(lowermsg, "^" .. pattern .. "$") then
			return trigger -- Return the trigger that matched
		end
	end

	return false
end

local function containsAnyChannelFromList(channelName, listOfChannelNames)
	local lowerName = string.lower(channelName)

	for _, pattern in ipairs(listOfChannelNames) do
		local luaPattern = string.gsub(pattern, "%*", ".*")

		if string.match(lowerName, "^" .. luaPattern .. "$") then
			return channelName -- Return the original channel name if it matches
		end
	end

	return nil
end


function AutoInvite:FindOfflineMembersToKick()
	for i = 1, GetNumGroupMembers() do
		local name, _, _, _, _, _, _, online, _, _, _, _ = GetRaidRosterInfo(i)

		if online == false then
			table.insert(kicked_player_queue, name)
		end
	end
end

---@diagnostic disable-next-line:inject-field
function AutoInvite:ProcessMessage(
	event,
	msg,
	name,
	languageName,
	channelName,
	playerName2,
	specialFlags,
	zoneChannelID,
	channelIndex,
	channelBaseName
)
	if not self.db.profile.enabled or isPlayerLoggingOut() then
		return
	end

	if event ~= "CHAT_MSG_GUILD" and self.db.profile.guildOnly then
		return
	end

	local name_without_realm = removeRealmName(name)
	if name_without_realm == UnitName("player") then
		return
	end

	local triggerMatch = containsAnyTriggersFromList(msg, AutoInvite:ParseTriggers())
	if not triggerMatch then
		return
	end

	local blacklistMatch = containsAnyWordFromList(msg, AutoInvite:ParseBlacklist(), false)
	if blacklistMatch then
		self:DebugPrint(
			"Matched blacklist: '",
			blacklistMatch,
			"' in message: '",
			msg,
			"' from player '",
			name_without_realm,
			"'"
		)
		return
	end

	if self.db.profile.channelFiltering == "inclusive" then
		local inclusiveChannelMatch = containsAnyChannelFromList(channelBaseName, AutoInvite:ParseFilteredChannels())
		if not inclusiveChannelMatch then
			self:DebugPrint(
				"Did not match an included channel. Request came from player: '",
				name,
				"' in channel: '",
				channelBaseName,
				"' but currenty only allowing these channels: '",
				AutoInvite:GetFilteredChannels(),
				"'"
			)
			return
		end
	elseif self.db.profile.channelFiltering == "exclusive" then
		local exclusiveChannelMatch = containsAnyChannelFromList(channelBaseName, AutoInvite:ParseFilteredChannels())
		if exclusiveChannelMatch then
			self:DebugPrint(
				"Matched excluded request from player: '",
				name,
				"' in excluded channel: '",
				exclusiveChannelMatch,
				"' from list of excluded channels: '",
				AutoInvite:GetFilteredChannels(),
				"'"
			)
			return
		end
	end

	-- If we got this far, we have a valid match.
	self:DebugPrint(
		"Matched trigger: '",
		triggerMatch,
		"' in message: '",
		msg,
		"' from player '",
		name_without_realm,
		"' in channel: '",
		channelBaseName,
		"'"
	)

	if self.db.profile.turnOffWhileRaidAssist and IsInRaid() and UnitIsGroupAssistant("player") then
		self:DebugPrint("Ignoring request because we are raid assist!")
		return
	end

	-- local currentLayer = AutoInvite:getCurrentLayer()
	local isHighPriorityRequest = (event == "CHAT_MSG_WHISPER")

	-- TODO: Possily add variation for specific portals here
	-- if string.find(msg, "%d+") then -- Uh oh, this player is picky and wants a specific layer!
	-- 	if not currentLayer or currentLayer <= 0 then
	-- 		self:DebugPrint(
	-- 			"Message requested a specific layer, but we don't know what layer we're in! NWB says: ",
	-- 			NWB_CurrentLayer
	-- 		)
	-- 		return
	-- 	end
	-- 	local requestedLayers = parseLayers(msg)
	-- 	if not requestedLayers or next(requestedLayers) == nil then
	-- 		self:DebugPrint("Message requested a specific layer, but we couldn't parse the message successfully!")
	-- 		return
	-- 	end

	-- 	local requestIsInverted = containsAnyWordFromList(msg, AutoInvite:ParseInvertKeywords(), false)
	-- 	local currLayerMatchesRequest = isNumberInList(currentLayer, requestedLayers)

	-- 	if requestIsInverted then
	-- 		self:DebugPrint("Message requested any layers except:", table.concat(requestedLayers, ", "))
	-- 	else
	-- 		self:DebugPrint("Message requested layers:", table.concat(requestedLayers, ", "))
	-- 	end

	-- 	if
	-- 		(requestIsInverted and currLayerMatchesRequest) or (not requestIsInverted and not currLayerMatchesRequest)
	-- 	then
	-- 		self:DebugPrint("Request not satisfied. We are in layer ", currentLayer)
	-- 		return
	-- 	end
	-- end
	--If we got this far, then the message is a valid layer request that we can fulfill.

	-- check if we've already invited this player in the last 5 minutes
	if not isHighPriorityRequest then
		AutoInvite:pruneCache()
		for _, cachedPlayer in ipairs(playersInvitedRecently) do
			if cachedPlayer.name == name_without_realm and cachedPlayer.time + 300 > time() then
				self:DebugPrint("Already invited", name, "in the last 5 minutes")
				return
			end
		end
	end

	local max_group_size = 4

	if IsInRaid() then
		max_group_size = 39
	end

	-- used to check if we should invite with or without realm name below
	-- due to the fact that era has mega servers (multiple realms in one server)
	-- where we have to invite with the realm name
	-- since those do not exist on anniversary servers and where HasActiveSeason() is true
	-- we can validate it like this for now.
	local isSeasonal = C_Seasons.HasActiveSeason()

	---@diagnostic disable-next-line: undefined-global
	if GetNumGroupMembers() <= max_group_size then
		if isSeasonal then
			C_PartyInfo.InviteUnit(name_without_realm)
		else
			C_PartyInfo.InviteUnit(name)
		end
	else
		self:DebugPrint("Group is already full. Cannot invite", name_without_realm)
	end

	table.insert(recentInviteRequests, { name = name_without_realm, time = time() })
	self:DebugPrint("Added", name_without_realm, "to list of recent invite requests")

	-- check if group is full
	if self.db.profile.autokick and GetNumGroupMembers() == max_group_size then
		self:DebugPrint("Group is full, kicking")

		-- kick last member of raid
		local lastMember = GetRaidRosterInfo(GetNumGroupMembers())
		table.insert(kicked_player_queue, lastMember)

		return
	end
end

---@diagnostic disable-next-line: inject-field
function AutoInvite:ProcessSystemMessages(_, SystemMessages)
	if not self.db.profile.enabled then
		return
	end

	local characterName = SystemMessages:match("^" .. ERR_JOINED_GROUP_S:format("(.+)"))
	-- X joins the party
	if characterName then
		local playerNameWithoutRealm = removeRealmName(characterName)
		self:DebugPrint("ERR_JOINED_GROUP_S", playerNameWithoutRealm, "found !")
		-- Track invite only if they were invited via trigger
		for i, entry in ipairs(recentInviteRequests) do
			if entry.name == playerNameWithoutRealm then
				self.db.profile.invited = self.db.profile.invited + 1
				table.insert(playersInvitedRecently, { name = playerNameWithoutRealm, time = time() - 100 })
				break -- Found the player, no need to continue checking
			end
		end
	end

	characterName = SystemMessages:match("^" .. ERR_DECLINE_GROUP_S:format("(.+)"))
	-- X declines your invite
	if characterName then
		local playerNameWithoutRealm = removeRealmName(characterName)
		self:DebugPrint("ERR_DECLINE_GROUP_S", playerNameWithoutRealm, "found !")
		table.insert(playersInvitedRecently, { name = playerNameWithoutRealm, time = time() }) --Extend this timer, they don't want in right now
		self:DebugPrint("Adding ", playerNameWithoutRealm, " to cache, reason: declined invite")
	end

	characterName = SystemMessages:match("^" .. ERR_INVITE_PLAYER_S:format("(.+)"))
	if characterName then
		local playerNameWithoutRealm = removeRealmName(characterName)
		self:DebugPrint("ERR_INVITE_PLAYER_S", playerNameWithoutRealm, "found !")
		if self.db.profile.inviteWhisper then
			-- Don't whisper the player unless they were invited via trigger
			local isPlayerInvited = false
			for i, entry in ipairs(recentInviteRequests) do
				if entry.name == playerNameWithoutRealm then
					isPlayerInvited = true
					break -- Found the player, no need to continue checking
				end
			end

			if not isPlayerInvited then
				return
			end

			local finalMessage = "[AutoInvite] " .. string.format(self.db.profile.inviteWhisperTemplate)
			CTL:SendChatMessage("NORMAL", characterName, finalMessage, "WHISPER", nil, characterName)
		end

		if self.db.profile.inviteWhisperReminder then
			local finalMessage2 = "[AutoInvite] " .. string.format(self.db.profile.inviteWhisperTemplateReminder)
			CTL:SendChatMessage("NORMAL", characterName, finalMessage2, "WHISPER", nil, characterName)
		end
	end
end

function AutoInvite:HandleAutoKick()
	if not self.db.profile.enabled then
		return
	end

	if self.db.profile.autokick and #kicked_player_queue >= 0 then
		local name = table.remove(kicked_player_queue, 1)

		if name == nil then
			return
		end

		if not UnitInRaid(name) and not UnitInParty(name) then
			return
		end

		self:DebugPrint("Kicking ", name)
		C_PartyInfo.UninviteUnit(name)
	end
end

AutoInvite:RegisterEvent("CHAT_MSG_CHANNEL", "ProcessMessage")
AutoInvite:RegisterEvent("CHAT_MSG_WHISPER", "ProcessMessage")
AutoInvite:RegisterEvent("CHAT_MSG_GUILD", "ProcessMessage")
AutoInvite:RegisterEvent("CHAT_MSG_SYSTEM", "ProcessSystemMessages")

function JoinLayerChannel()
	JoinChannelByName("layer")
	local channel_num = GetChannelName("layer")
	if channel_num == 0 then
		print("Failed to join Layer channel")
	end

	for i = 1, 10 do
		if _G["ChatFrame" .. i] then
			ChatFrame_RemoveChannel(_G["ChatFrame" .. i], "layer")
		end
	end
end

function ProccessQueue()
	AutoInvite:HandleAutoKick()
	if #addonTable.send_queue > 0 then
		local payload = table.remove(addonTable.send_queue, 1)
		local l_channel_num = GetChannelName("layer")
		if l_channel_num == 0 then
			JoinLayerChannel()
			do
				return
			end
		end
		CTL:SendChatMessage("BULK", "layer", payload, "CHANNEL", nil, l_channel_num)
	end
end

C_Timer.After(1, function()
	WorldFrame:HookScript("OnMouseDown", function(self, button)
		local l_channel_num = GetChannelName("layer")
		if l_channel_num == 0 then
			JoinLayerChannel()
			do
				return
			end
		end

		AutoInvite:HandleAutoKick()
		ProccessQueue()
	end)
end)

local f = CreateFrame("Frame", "Test", UIParent)
f:SetScript("OnKeyDown", ProccessQueue)
f:SetPropagateKeyboardInput(true)

