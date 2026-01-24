local addonName, addonTable = ...
local CTL = _G.ChatThrottleLib

local playersInvitedRecently = {}
local recentInviteRequests = {}
local kicked_player_queue = {}
addonTable.send_queue = addonTable.send_queue or {}

-- Request tracker data
local requestQueue = {}
local pendingRequestDetails = {} -- Stores request details until player accepts invite
local requestFrame = nil
local requestFrameRows = {}

-- /who query system for fetching player location
local whoQueryQueue = {} -- Queue of player names to query
local whoQueryPending = nil -- Currently pending /who query
local WHO_QUERY_DELAY = 1.5 -- Delay between /who queries (rate limit)

-- Helper function to remove realm name from player name
local function removeRealmName(name)
	return ({ strsplit("-", name) })[1]
end

-- Normalize player name for use as table key (lowercase, no realm)
local function normalizePlayerName(name)
	return string.lower(removeRealmName(name))
end

-- Parse request keywords from config string
local function ParseRequestKeywords(keywordsStr)
	local keywords = {}
	if not keywordsStr or keywordsStr == "" then
		return keywords
	end
	
	for pair in string.gmatch(keywordsStr, "[^,]+") do
		local keyword, displayName = strsplit(":", pair)
		if keyword and displayName then
			keyword = strtrim(string.lower(keyword))
			displayName = strtrim(displayName)
			keywords[keyword] = displayName
		end
	end
	return keywords
end

-- Detect request type from message using keywords
local function DetectRequest(msg, keywordsStr)
	local keywords = ParseRequestKeywords(keywordsStr)
	local lowerMsg = string.lower(msg)
	
	for keyword, displayName in pairs(keywords) do
		-- Use word boundary matching
		local pattern = "%f[%a]" .. keyword .. "%f[%A]"
		if string.find(lowerMsg, pattern) then
			return displayName
		end
	end
	
	return nil
end

-- Process the /who query queue
local function ProcessWhoQueue()
	if whoQueryPending then
		return -- Already waiting for a query result
	end
	
	local playerName = table.remove(whoQueryQueue, 1)
	if not playerName then
		return -- Queue is empty
	end
	
	whoQueryPending = playerName
	-- Send /who query with exact name match
	C_FriendList.SendWho("n-" .. playerName)
	
	-- Timeout: clear pending after 5 seconds if no response
	C_Timer.After(5, function()
		if whoQueryPending == playerName then
			AutoInvite:DebugPrint("WHO query timed out for: ", playerName)
			whoQueryPending = nil
			ProcessWhoQueue() -- Try next in queue
		end
	end)
end

-- Queue a /who query for a player
local function QueueWhoQuery(playerName)
	table.insert(whoQueryQueue, playerName)
	
	-- If no query is pending, start processing
	if not whoQueryPending then
		ProcessWhoQueue()
	end
end

-- Handle WHO_LIST_UPDATE event
local function OnWhoListUpdate()
	if not whoQueryPending then
		return
	end
	
	local numResults = C_FriendList.GetNumWhoResults()
	local queriedPlayer = whoQueryPending
	whoQueryPending = nil
	
	-- Use normalized key for lookups
	local normalizedKey = string.lower(queriedPlayer)
	
	AutoInvite:DebugPrint("WHO_LIST_UPDATE received, results: ", numResults, " for player: ", queriedPlayer)
	
	for i = 1, numResults do
		local info = C_FriendList.GetWhoInfo(i)
		if info and info.fullName then
			-- Extract name without realm for comparison
			local resultName = ({ strsplit("-", info.fullName) })[1]
			
			if string.lower(resultName) == normalizedKey then
				local zone = info.area or "Unknown"
				AutoInvite:DebugPrint("Found location for ", queriedPlayer, ": ", zone)
				
				-- Update pending request details with location
				if pendingRequestDetails[normalizedKey] then
					pendingRequestDetails[normalizedKey].location = zone
				end
				
				-- Also update the request queue if player already joined
				if requestQueue[normalizedKey] then
					requestQueue[normalizedKey].location = zone
					-- Trigger UI update
					if requestFrame and requestFrame:IsShown() then
						C_Timer.After(0.1, function()
							-- UpdateRequestFrame will be called after it's defined
							if AutoInvite.UpdateRequestFrameDisplay then
								AutoInvite:UpdateRequestFrameDisplay()
							end
						end)
					end
				end
				break
			end
		end
	end
	
	-- Process next query in queue after delay
	C_Timer.After(WHO_QUERY_DELAY, ProcessWhoQueue)
end

-- Register for WHO_LIST_UPDATE
local whoFrame = CreateFrame("Frame")
whoFrame:RegisterEvent("WHO_LIST_UPDATE")
whoFrame:SetScript("OnEvent", function(self, event, ...)
	if event == "WHO_LIST_UPDATE" then
		OnWhoListUpdate()
	end
end)

-- Create the request tracker UI frame
local function CreateRequestFrame()
	if requestFrame then
		return requestFrame
	end
	
	local frame = CreateFrame("Frame", "AutoInviteRequestFrame", UIParent, "BackdropTemplate")
	frame:SetSize(300, 150)
	frame:SetPoint("CENTER", UIParent, "CENTER", 300, 200)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetClampedToScreen(true)
	
	frame:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		tile = true,
		tileSize = 32,
		edgeSize = 10,
		insets = { left = 4, right = 4, top = 4, bottom = 4 }
	})
	frame:SetBackdropColor(0, 0, 0, 0.8)
	
	-- Title
	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", frame, "TOP", 0, -10)
	title:SetText("Requests")
	
	-- Close button
	local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
	closeBtn:SetScript("OnClick", function()
		frame:Hide()
	end)
	
	-- Scroll frame for requests
	local scrollFrame = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -35)
	scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 10)
	
	local content = CreateFrame("Frame", nil, scrollFrame)
	content:SetSize(260, 1)
	scrollFrame:SetScrollChild(content)
	
	frame.content = content
	frame.scrollFrame = scrollFrame
	
	requestFrame = frame
	return frame
end

-- Update the request frame display
local function UpdateRequestFrame()
	if not requestFrame then
		return
	end
	
	local content = requestFrame.content
	
	-- Clear existing rows
	for _, row in ipairs(requestFrameRows) do
		row:Hide()
		row:SetParent(nil)
	end
	wipe(requestFrameRows)
	
	-- Create rows for each request
	local yOffset = 0
	local profile = AutoInvite:GetActiveProfile()
	local timeout = profile and profile.requestTimeout or 300
	
	for normalizedKey, data in pairs(requestQueue) do
		-- Check if request has timed out
		if time() - data.time > timeout then
			requestQueue[normalizedKey] = nil
		else
			local row = CreateFrame("Button", nil, content)
			row:SetSize(260, 20)
			row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -yOffset)
			
			local text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			text:SetPoint("LEFT", row, "LEFT", 5, 0)
			text:SetWidth(250)
			
			-- Use display name for showing (properly capitalized)
			local displayName = data.displayName or normalizedKey
			
			-- Build display text with location if available
			local displayText = displayName .. " -> " .. data.request
			if data.location then
				displayText = displayName .. " |cff888888(" .. data.location .. ")|r" .. " -> " .. data.request
			end
			text:SetText(displayText)
			text:SetJustifyH("LEFT")
			
			-- Click to remove
			row:SetScript("OnClick", function()
				requestQueue[normalizedKey] = nil
				UpdateRequestFrame()
			end)
			
			row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
			
			table.insert(requestFrameRows, row)
			yOffset = yOffset + 22
		end
	end
	
	content:SetHeight(math.max(yOffset, 1))
	
	-- Hide frame if no requests
	if next(requestQueue) == nil then
		-- Keep frame visible but empty
	end
end

-- Expose UpdateRequestFrame for external calls
function AutoInvite:UpdateRequestFrameDisplay()
	UpdateRequestFrame()
end

-- Add a request to the tracker
function AutoInvite:AddRequest(playerName, request, location)
	self:DebugPrint("AddRequest called: player=", playerName, " request=", request, " location=", tostring(location))
	local normalizedKey = normalizePlayerName(playerName)
	requestQueue[normalizedKey] = {
		request = request,
		time = time(),
		location = location or nil,
		displayName = removeRealmName(playerName)  -- Store original capitalization for display
	}
	
	-- Print to chat
	local displayName = removeRealmName(playerName)
	local chatMsg = displayName .. " wants: " .. request
	if location then
		chatMsg = displayName .. " (at " .. location .. ")" .. " wants: " .. request
	end
	self:Print(chatMsg)
	
	-- Update frame
	if not requestFrame then
		CreateRequestFrame()
	end
	
	local profile = self:GetActiveProfile()
	if profile and profile.requestTracker then
		requestFrame:Show()
	end
	
	UpdateRequestFrame()
end

-- Remove a request from the tracker
function AutoInvite:RemoveRequest(playerName)
	local normalizedKey = normalizePlayerName(playerName)
	if requestQueue[normalizedKey] then
		requestQueue[normalizedKey] = nil
		UpdateRequestFrame()
	end
end

-- Show request frame
function AutoInvite:ShowRequestFrame()
	if not requestFrame then
		CreateRequestFrame()
	end
	requestFrame:Show()
	UpdateRequestFrame()
end

-- Hide request frame
function AutoInvite:HideRequestFrame()
	if requestFrame then
		requestFrame:Hide()
	end
end

-- Prune timed out requests and pending details
local function PruneRequests()
	local profile = AutoInvite:GetActiveProfile()
	local timeout = profile and profile.requestTimeout or 300
	local changed = false
	
	for normalizedKey, data in pairs(requestQueue) do
		if time() - data.time > timeout then
			requestQueue[normalizedKey] = nil
			changed = true
		end
	end
	
	-- Also clean up pending details older than 2 minutes (invite expired)
	for normalizedKey, data in pairs(pendingRequestDetails) do
		if time() - data.time > 120 then
			pendingRequestDetails[normalizedKey] = nil
		end
	end
	
	if changed then
		UpdateRequestFrame()
	end
end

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
		-- Primary pattern: convert * to .* for wildcard matching
		local pattern = string.gsub(trigger, "%*", ".*")

		if string.match(lowermsg, "^" .. pattern .. "$") then
			return trigger -- Return the trigger that matched
		end

		-- Flex pattern: allow optional words between trigger parts
		-- This lets "wtb port" also match "wtb UC port" or "wtb org port"
		-- Replace spaces with pattern that allows optional word(s) between
		local flexPattern = string.gsub(trigger, "%*", ".*")
		flexPattern = string.gsub(flexPattern, "%s+", "%%s[%%w%%s]-")

		if string.match(lowermsg, "^" .. flexPattern .. "$") then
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

	local profile = self:GetActiveProfile()
	if not profile then
		return
	end

	if event ~= "CHAT_MSG_GUILD" and profile.guildOnly then
		return
	end

	if event ~= "CHAT_MSG_WHISPER" and profile.whisperOnly then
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

	if profile.channelFiltering == "inclusive" then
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
	elseif profile.channelFiltering == "exclusive" then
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

	if profile.turnOffWhileRaidAssist and IsInRaid() and UnitIsGroupAssistant("player") then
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
		
		-- Request tracker: store pending details until player accepts
		if profile.requestTracker then
			local success, err = pcall(function()
				local request = DetectRequest(msg, profile.requestKeywords or "")
				if not request then
					request = "Unknown"
				end
				local normalizedKey = normalizePlayerName(name_without_realm)
				self:Print("DEBUG: Storing pending details - key: " .. normalizedKey .. ", request: " .. request)
				pendingRequestDetails[normalizedKey] = {
					request = request,
					time = time(),
					displayName = name_without_realm  -- Store original capitalization for display
				}
				
				-- Queue a /who query to get the player's location (use normalized name)
				QueueWhoQuery(normalizedKey)
			end)
			if not success then
				self:Print("Request tracker store error: " .. tostring(err))
			end
		else
			self:Print("DEBUG: Request tracker is disabled, not storing pending details")
		end
	else
		self:DebugPrint("Group is already full. Cannot invite", name_without_realm)
	end

	table.insert(recentInviteRequests, { name = name_without_realm, time = time() })
	self:DebugPrint("Added", name_without_realm, "to list of recent invite requests")

	-- check if group is full
	if profile.autokick and GetNumGroupMembers() == max_group_size then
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
	
	self:DebugPrint("ProcessSystemMessages received: ", SystemMessages)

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
		
		-- Request tracker: add request now that player has joined
		self:Print("DEBUG: About to look up request tracker for: " .. playerNameWithoutRealm)
		local success, err = pcall(function()
			local normalizedKey = normalizePlayerName(playerNameWithoutRealm)
			self:Print("DEBUG: Normalized key is: " .. normalizedKey)
			
			-- Debug: show all keys in pendingRequestDetails
			local keyList = ""
			for k, v in pairs(pendingRequestDetails) do
				keyList = keyList .. "[" .. k .. "] "
			end
			self:Print("DEBUG: pendingRequestDetails keys: " .. (keyList ~= "" and keyList or "(empty)"))
			
			self:DebugPrint("Request tracker: looking up pending details for key: ", normalizedKey)
			local pendingData = pendingRequestDetails[normalizedKey]
			if pendingData then
				self:DebugPrint("Request tracker: found pending data, request: ", pendingData.request, " location: ", tostring(pendingData.location))
				-- Use the stored display name for proper capitalization
				local displayName = pendingData.displayName or playerNameWithoutRealm
				self:AddRequest(displayName, pendingData.request, pendingData.location)
				pendingRequestDetails[normalizedKey] = nil
			else
				self:DebugPrint("Request tracker: no pending data found for key: ", normalizedKey)
			end
		end)
		if not success then
			self:Print("Request tracker error: " .. tostring(err))
		end
	end

	characterName = SystemMessages:match("^" .. ERR_DECLINE_GROUP_S:format("(.+)"))
	-- X declines your invite
	if characterName then
		local playerNameWithoutRealm = removeRealmName(characterName)
		self:DebugPrint("ERR_DECLINE_GROUP_S", playerNameWithoutRealm, "found !")
		table.insert(playersInvitedRecently, { name = playerNameWithoutRealm, time = time() }) --Extend this timer, they don't want in right now
		self:DebugPrint("Adding ", playerNameWithoutRealm, " to cache, reason: declined invite")
		-- Remove from pending request details
		pendingRequestDetails[normalizePlayerName(playerNameWithoutRealm)] = nil
	end
	
	-- X has left the party/raid
	characterName = SystemMessages:match("^" .. ERR_LEFT_GROUP_S:format("(.+)"))
	if characterName then
		local playerNameWithoutRealm = removeRealmName(characterName)
		self:DebugPrint("ERR_LEFT_GROUP_S", playerNameWithoutRealm, "found !")
		-- Remove from request tracker when they leave
		self:RemoveRequest(playerNameWithoutRealm)
	end

	characterName = SystemMessages:match("^" .. ERR_INVITE_PLAYER_S:format("(.+)"))
	if characterName then
		local playerNameWithoutRealm = removeRealmName(characterName)
		self:DebugPrint("ERR_INVITE_PLAYER_S", playerNameWithoutRealm, "found !")
		
		local profile = self:GetActiveProfile()
		if not profile then
			return
		end
		
		if profile.inviteWhisper then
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

			local finalMessage = "[AutoInvite] " .. string.format(profile.inviteWhisperTemplate or "")
			CTL:SendChatMessage("NORMAL", characterName, finalMessage, "WHISPER", nil, characterName)
		end

		if profile.inviteWhisperReminder then
			local finalMessage2 = "[AutoInvite] " .. string.format(profile.inviteWhisperTemplateReminder or "")
			CTL:SendChatMessage("NORMAL", characterName, finalMessage2, "WHISPER", nil, characterName)
		end
	end
end

function AutoInvite:HandleAutoKick()
	if not self.db.profile.enabled then
		return
	end

	local profile = self:GetActiveProfile()
	if profile and profile.autokick and #kicked_player_queue >= 0 then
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

-- Timer to prune timed out requests
C_Timer.NewTicker(30, function()
	PruneRequests()
end)

-- Initialize request frame after addon loads
C_Timer.After(2, function()
	local profile = AutoInvite:GetActiveProfile()
	if profile and profile.requestTracker then
		CreateRequestFrame()
	end
end)

