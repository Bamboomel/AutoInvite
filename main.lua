---@diagnostic disable: inject-field

local addonName, addonTable = ...

AutoInvite = LibStub("AceAddon-3.0"):NewAddon("AutoInvite", "AceConsole-3.0", "AceEvent-3.0")
AceGUI = LibStub("AceGUI-3.0")
local minimap_icon = LibStub("LibDBIcon-1.0")

--- A helper function to ensure the length of a whisper won't exceed
--- the 255 character limit. Assumes "[AutoInvite] " preceeds the
--- template value in an outgoing whisper message leaving 243 characters to customize.
local function checkTemplateLength(template)
	if #template > 243 then
		return "Value is too long. Maximum length is 243 characters."
	end
	return true
end

local options = {
	name = "AutoInvite",
	handler = AutoInvite,
	type = "group",
	args = {
		generalSettings = {
			type = "group",
			name = "General Settings",
			inline = true,
			order = 0,
			args = {
				enabled = {
					type = "toggle",
					name = "Enabled",
					desc = "Enable or disable AutoInvite.",
					set = "SetEnabled",
					get = "GetEnabled",
					order = 1,
				},
				debug = {
					type = "toggle",
					name = "Debug Mode",
					desc = "Enable or disable debug messages.",
					set = "SetDebug",
					get = "GetDebug",
					order = 2,
				},
				minimap = {
					type = "toggle",
					name = "Hide Minimap Icon",
					desc = "Show or hide the minimap icon.",
					set = function(info, val)
						AutoInvite.db.profile.minimap.hide = val
						if val then
							minimap_icon:Hide("AutoInvite")
						else
							minimap_icon:Show("AutoInvite")
						end
					end,
					get = function(info)
						return AutoInvite.db.profile.minimap.hide
					end,
					order = 3,
				},
				guildOnly = {
					type = "toggle",
					name = "Guild Only",
					desc = "Only invite players from your guild.",
					set = function(info, val)
						AutoInvite.db.profile.guildOnly = val
					end,
					get = function(info)
						return AutoInvite.db.profile.guildOnly
					end,
					order = 4,
				},
			},
		},

		messagingSettings = {
			type = "group",
			name = "Messaging Settings",
			inline = true,
			order = 1,
			args = {
				triggers = {
					type = "input",
					name = "Invite Triggers",
					desc = "Comma-separated phrases to trigger inviting a player (e.g. port, portal, teleport). Case insensitive",
					set = "SetTriggers",
					get = "GetTriggers",
					order = 1,
				},
				blacklist = {
					type = "input",
					name = "Blacklist",
					desc = "Comma-separated words to ignore messages containing them.",
					set = "SetBlacklist",
					get = "GetBlacklist",
					order = 2,
				},
				channelFiltering = {
					type = "select",
					width = 1.2,
					name = "Filter Chat Channels",
					desc = "Select an option to perform inclusive or exclusive chat channel filtering.",
					values = {
						["none"] = "None",
						["inclusive"] = "Trigger only these channels",
						["exclusive"] = "Trigger all channels except",
					},
					set = function(info, val)
						AutoInvite.db.profile.channelFiltering = val
					end,
					get = function(info)
						return AutoInvite.db.profile.channelFiltering
					end,
					order = 4,
				},
				filteredChannels = {
					type = "input",
					width = 1.8,
					name = "Channels names for filtering",
					desc = "Comma-separated channel names for filtering. * can be used as a wildcard",
					set = function(info, val)
						if val == "" then
							AutoInvite.db.profile.channelFiltering = "none"
						end
						AutoInvite.db.profile.filteredChannels = val
					end,
					get = function(info)
						return AutoInvite.db.profile.filteredChannels
					end,
					disabled = function()
						return AutoInvite.db.profile.channelFiltering == "none"
					end,
					order = 5,
				},
				inviteWhisper = {
					type = "toggle",
					name = "Whisper Invites",
					desc = "Send a whisper to players when inviting them.",
					set = function(info, val)
						AutoInvite.db.profile.inviteWhisper = val
					end,
					get = function(info)
						return AutoInvite.db.profile.inviteWhisper
					end,
					order = 6,
				},
				inviteWhisperTemplate = {
					type = "input",
					width = "double",
					name = "Whisper Template",
					desc = "Template for invite whispers.",
					set = function(info, val)
						AutoInvite.db.profile.inviteWhisperTemplate = val
					end,
					get = function(info)
						return AutoInvite.db.profile.inviteWhisperTemplate
					end,
					validate = function(info, val)
						return checkTemplateLength(val)
					end,
					order = 7,
				},
				inviteWhisperReminder = {
					type = "toggle",
					name = "Whisper Reminder Text",
					desc = "Send a friendly message to players after inviting them.",
					set = function(info, val)
						AutoInvite.db.profile.inviteWhisperReminder = val
					end,
					get = function(info)
						return AutoInvite.db.profile.inviteWhisperReminder
					end,
					order = 8,
				},
				inviteWhisperTemplateReminder = {
					type = "input",
					width = "double",
					name = "Whisper Template Second Line",
					desc = "Friendly message to players after inviting them.",
					set = function(info, val)
						AutoInvite.db.profile.inviteWhisperTemplateReminder = val
					end,
					get = function(info)
						return AutoInvite.db.profile.inviteWhisperTemplateReminder
					end,
					validate = function(info, val)
						return checkTemplateLength(val)
					end,
					order = 9,
				},
			},
		},

		soundAndBehavior = {
			type = "group",
			name = "Sound and Behavior",
			inline = true,
			order = 2,
			args = {
				mutesounds = {
					type = "toggle",
					name = "Mute Sounds",
					desc = "Mute party-related sounds while AutoInvite is active.",
					set = function(info, val)
						AutoInvite.db.profile.mutesounds = val
						if val then
							AutoInvite:MuteAnnoyingSounds()
						else
							AutoInvite:UnmuteAnnoyingSounds()
						end
					end,
					get = function(info)
						return AutoInvite.db.profile.mutesounds
					end,
					order = 1,
				},
				turnOffWhileRaidAssist = {
					type = "toggle",
					name = "Disable in Raid Assist",
					desc = "Turn off AutoInvite functionality when you are raid assist.",
					set = function(info, val)
						AutoInvite.db.profile.turnOffWhileRaidAssist = val
					end,
					get = function(info)
						return AutoInvite.db.profile.turnOffWhileRaidAssist
					end,
					order = 2,
				},
				autokick = {
					type = "toggle",
					name = "Auto-Kick on Full",
					desc = "|cffFF0000Requires manual interaction.|r Kicks the last member if the group is full.",
					set = function(info, val)
						AutoInvite.db.profile.autokick = val
					end,
					get = function(info)
						return AutoInvite.db.profile.autokick
					end,
					order = 3,
				},
				hideAutoWhispers = {
					type = "toggle",
					name = "Hide AddOn Whispers",
					desc = "Silence auto whispers sent out by AutoInvite",
					set = function(info, val)
						AutoInvite.db.profile.hideAutoWhispers = val
						if val then
							AutoInvite:filterChatEventAutoInviteWhisperMessages()
						else
							AutoInvite:unfilterChatEventAutoInviteWhisperMessages()
						end
					end,
					get = function(info)
						return AutoInvite.db.profile.hideAutoWhispers
					end,
					order = 4,
				},
				hideSystemGroupMessages = {
					type = "toggle",
					name = "Hide Group Notices",
					desc = 'Silence system group notices eg. "X has left the party"',
					set = function(info, val)
						AutoInvite.db.profile.hideSystemGroupMessages = val
						if val then
							AutoInvite:filterChatEventSystemGroupMessages()
						else
							AutoInvite:unfilterChatEventSystemGroupMessages()
						end
					end,
					get = function(info)
						return AutoInvite.db.profile.hideSystemGroupMessages
					end,
					order = 5,
				},
			},
		},
	},
}

local defaults = {
	profile = {
		enabled = true,
		debug = false,
		triggers = "wtb port,wtb portal,lf port,lf portal,looking for portal,looking for port,need port,need portal,want port,want portal",
		blacklist = "wts,lfm,lfg,pst for,guild,raid",
		channelFiltering = "none",
		inviteWhisper = true,
		inviteWhisperTemplate = "Inviting you for a portal!",
		inviteWhisperReminder = true, -- set to true if reminder text is desired
        inviteWhisperTemplateReminder = "Thank you for choosing my trusty portal service!",
		mutesounds = true,
		guildOnly = false,
		hideAutoWhispers = true,
		hideSystemGroupMessages = true,
		invited = 0,
		minimap = {
			hide = false,
		},
		autokick = false,
		turnOffWhileRaidAssist = true,
	},
}

local annoyingSounds = {
	567490, -- invite sent
	567451, -- invite accepted
	539839,
	540356,
	540778,
	540941,
	540984,
	542585,
	542862,
	540287,
	540579,
	541222,
	542952,
	542659,
	539901,
	541298,
	543146,
	543174, -- "they can't join our group"
}

local systemMessages = {
	ERR_INVITE_PLAYER_S,
	ERR_JOINED_GROUP_S,
	ERR_DECLINE_GROUP_S,
	ERR_GROUP_DISBANDED,
	ERR_LEFT_GROUP_S,
	ERR_LEFT_GROUP_YOU,
	ERR_DUNGEON_DIFFICULTY_CHANGED_S,
	ERR_ALREADY_IN_GROUP_S,
}

local function matchesAnySystemMessage(msg)
	for _, systemMessage in ipairs(systemMessages) do
		local pattern = systemMessage:gsub("%%s", "(.+)")
		if msg:match(pattern) then
			return true
		end
	end
	return false
end

---@diagnostic disable-next-line: duplicate-set-field
function AutoInvite:OnInitialize()
	LibStub("AceConfig-3.0"):RegisterOptionsTable("AutoInvite", options)
	self.db = LibStub("AceDB-3.0"):New("AutoInviteDB", defaults)
	
	-- Modern API for adding options
	local AceConfigDialog = LibStub("AceConfigDialog-3.0")
	AceConfigDialog:SetDefaultSize("AutoInvite", 600, 500)
	
	-- Register slash commands to open options
	self:RegisterChatCommand("autoinvite", function()
		AceConfigDialog:Open("AutoInvite")
	end)
	self:RegisterChatCommand("ai", function()
		AceConfigDialog:Open("AutoInvite")
	end)
	local icon = ""

	if self.db.profile.enabled then
		icon = [[Interface\AddOns\AutoInvite\Textures\AutoInvite_enabled_icon.png]]
	else
		icon = [[Interface\AddOns\AutoInvite\Textures\AutoInvite_disabled_icon.png]]
	end

	if self.db.profile.mutesounds then
		self:MuteAnnoyingSounds()
	end

	if self.db.profile.hideAutoWhispers then
		self.filterChatEventAutoInviteWhisperMessages()
	end

	if self.db.profile.hideSystemGroupMessages then
		self:filterChatEventSystemGroupMessages()
	end

	---@diagnostic disable-next-line: missing-fields
	local bunnyLDB = LibStub("LibDataBroker-1.1"):NewDataObject("AutoInvite", {
		type = "data source",
		text = "AutoInvite",
		icon = icon,

		OnClick = function(self, button)
			if button == "LeftButton" then
				AutoInvite:Toggle()
			end
		end,

		onMouseUp = function(self, button)
			print(button)
			AutoInvite:Toggle()
		end,
		OnTooltipShow = function(tooltip)
			tooltip:AddLine("AutoInvite")
			tooltip:AddLine("Left-click to toggle AutoInvite")
			tooltip:AddLine("Invited " .. self.db.profile.invited .. " players")
		end,
	})

	addonTable.bunnyLDB = bunnyLDB

	local frame = CreateFrame("Frame", "MuteSoundFrame")
	frame.MuteSoundFile = MuteSoundFile
	minimap_icon:Register("AutoInvite", bunnyLDB, self.db.profile.minimap)
end

function AutoInvite:MuteAnnoyingSounds()
	for _, soundFileId in pairs(annoyingSounds) do
		MuteSoundFile(soundFileId)
	end
end

function AutoInvite:UnmuteAnnoyingSounds()
	for _, soundFileId in pairs(annoyingSounds) do
		UnmuteSoundFile(soundFileId)
	end
end

--For hiding outgoing automatic whispers
local function whisperInformFilter(self, event, msg, author, ...)
	local filtered = string.sub(msg, 1, 12) == "[AutoInvite]"
	return filtered, msg, author, ...
end
function AutoInvite:filterChatEventAutoInviteWhisperMessages()
	ChatFrame_AddMessageEventFilter("CHAT_MSG_WHISPER_INFORM", whisperInformFilter)
end
function AutoInvite:unfilterChatEventAutoInviteWhisperMessages()
	ChatFrame_RemoveMessageEventFilter("CHAT_MSG_WHISPER_INFORM", whisperInformFilter)
end

--For hiding group system messages
local function systemFilter(self, event, msg, author, ...)
	local filtered = AutoInvite:GetEnabled() and matchesAnySystemMessage(msg)
	return filtered, msg, author, ...
end
function AutoInvite:filterChatEventSystemGroupMessages()
	ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", systemFilter)
end
function AutoInvite:unfilterChatEventSystemGroupMessages()
	ChatFrame_RemoveMessageEventFilter("CHAT_MSG_SYSTEM", systemFilter)
end

function AutoInvite:DebugPrint(...)
	if self.db.profile.debug then
		self:Print(...)
	end
end
