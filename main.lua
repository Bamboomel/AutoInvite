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

-- Profile management helper functions
function AutoInvite:GetActiveProfile()
	local profileName = self.db.profile.activeProfile
	if not self.db.profile.profiles[profileName] then
		-- Fallback to first available profile
		profileName = next(self.db.profile.profiles)
		if profileName then
			self.db.profile.activeProfile = profileName
		end
	end
	return self.db.profile.profiles[profileName]
end

function AutoInvite:GetProfileList()
	local list = {}
	for name, _ in pairs(self.db.profile.profiles) do
		list[name] = name
	end
	return list
end

-- Default settings for a new profile (must be defined before CreateProfile)
local defaultProfileSettings = {
	triggers = "",
	blacklist = "",
	channelFiltering = "none",
	filteredChannels = "",
	guildOnly = false,
	whisperOnly = false,
	inviteWhisper = false,
	inviteWhisperTemplate = "",
	inviteWhisperReminder = false,
	inviteWhisperTemplateReminder = "",
	turnOffWhileRaidAssist = false,
	autokick = false,
	-- Request tracker settings
	requestTracker = false,
	-- sameCityOnly = false,
	requestKeywords = "",
	requestTimeout = 300, -- 5 minutes
}

function AutoInvite:CreateProfile(name)
	if not name or name == "" then
		return false, "Profile name cannot be empty"
	end
	if self.db.profile.profiles[name] then
		return false, "Profile already exists"
	end
	
	-- Copy default profile settings
	self.db.profile.profiles[name] = {}
	for key, value in pairs(defaultProfileSettings) do
		self.db.profile.profiles[name][key] = value
	end
	
	return true
end

function AutoInvite:DeleteProfile(name)
	if not self.db.profile.profiles[name] then
		return false, "Profile does not exist"
	end
	
	-- Count profiles
	local count = 0
	for _ in pairs(self.db.profile.profiles) do
		count = count + 1
	end
	
	if count <= 1 then
		return false, "Cannot delete the last profile"
	end
	
	self.db.profile.profiles[name] = nil
	
	-- If we deleted the active profile, switch to another one
	if self.db.profile.activeProfile == name then
		self.db.profile.activeProfile = next(self.db.profile.profiles)
	end
	
	return true
end

-- Default keywords for request tracking presets (must be defined before options table)
local defaultCityKeywords = "OG:Orgrimmar,orgrimmar:Orgrimmar,IF:Ironforge,ironforge:Ironforge,UC:Undercity,undercity:Undercity,TB:Thunderbluff,thunderbluff:Thunderbluff,SW:Stormwind,stormwind:Stormwind,darn:Darnassus,darnassus:Darnassus,exodar:Exodar,silvermoon:Silvermoon,SM:Silvermoon,shatt:Shattrath,shattrath:Shattrath,dal:Dalaran,dalaran:Dalaran,stonard:Stonard,theramore:Theramore"
local defaultEnchantKeywords = "agi:Agility,str:Strength,int:Intellect,stam:Stamina,spirit:Spirit,crit:Critical Strike,haste:Haste,hit:Hit,spell power:Spell Power,attack power:Attack Power,mp5:MP5,armor:Armor,defense:Defense,dodge:Dodge,parry:Parry,resilience:Resilience,mongoose:Mongoose,executioner:Executioner,berserking:Berserking,blade ward:Blade Ward,blood draining:Blood Draining,crusader:Crusader,fiery:Fiery Weapon,lifestealing:Lifestealing,spellsurge:Spellsurge,battlemaster:Battlemaster,greater assault:Greater Assault"

local options = {
	name = "AutoInvite",
	handler = AutoInvite,
	type = "group",
	childGroups = "tab",
	args = {
		-- General Tab
		general = {
			type = "group",
			name = "General",
			order = 1,
			args = {
				enabled = {
					type = "toggle",
					name = "Enable AutoInvite",
					desc = "Master toggle for AutoInvite functionality.",
					set = "SetEnabled",
					get = "GetEnabled",
					order = 1,
					width = "full",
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
				soundHeader = {
					type = "header",
					name = "Sound & Messages",
					order = 10,
				},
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
					order = 11,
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
					order = 12,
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
					order = 13,
				},
			},
		},
		
		-- Profiles Tab
		profiles = {
			type = "group",
			name = "Profiles",
			order = 2,
			args = {
				profileSelection = {
					type = "group",
					name = "Profile Selection",
					inline = true,
					order = 1,
					args = {
						activeProfile = {
							type = "select",
							name = "Active Profile",
							desc = "Select which profile to use.",
							values = function()
								return AutoInvite:GetProfileList()
							end,
							set = function(info, val)
								AutoInvite.db.profile.activeProfile = val
							end,
							get = function(info)
								return AutoInvite.db.profile.activeProfile
							end,
							order = 1,
						},
						newProfileName = {
							type = "input",
							name = "New Profile Name",
							desc = "Enter a name for the new profile.",
							set = function(info, val)
								AutoInvite._newProfileName = val
							end,
							get = function(info)
								return AutoInvite._newProfileName or ""
							end,
							order = 2,
						},
						createProfile = {
							type = "execute",
							name = "Create Profile",
							desc = "Create a new profile with the name above.",
							func = function()
								local name = AutoInvite._newProfileName
								local success, err = AutoInvite:CreateProfile(name)
								if success then
									AutoInvite.db.profile.activeProfile = name
									AutoInvite._newProfileName = ""
									AutoInvite:Print("Created profile: " .. name)
								else
									AutoInvite:Print("Error: " .. (err or "Unknown error"))
								end
							end,
							disabled = function()
								return not AutoInvite._newProfileName or AutoInvite._newProfileName == ""
							end,
							order = 3,
						},
						deleteProfile = {
							type = "execute",
							name = "Delete Current Profile",
							desc = "Delete the currently selected profile.",
							func = function()
								local name = AutoInvite.db.profile.activeProfile
								local success, err = AutoInvite:DeleteProfile(name)
								if success then
									AutoInvite:Print("Deleted profile: " .. name)
								else
									AutoInvite:Print("Error: " .. (err or "Unknown error"))
								end
							end,
							confirm = function()
								return "Are you sure you want to delete the profile '" .. AutoInvite.db.profile.activeProfile .. "'?"
							end,
							order = 4,
						},
					},
				},
				profileSettings = {
					type = "group",
					name = "Profile Settings",
					inline = true,
					order = 2,
					args = {
						triggers = {
							type = "input",
							width = "full",
							name = "Invite Triggers",
							desc = "Comma-separated phrases to trigger inviting a player. Case insensitive.",
							multiline = 2,
							set = "SetTriggers",
							get = "GetTriggers",
							order = 1,
						},
						blacklist = {
							type = "input",
							width = "full",
							name = "Blacklist",
							desc = "Comma-separated words to ignore messages containing them.",
							multiline = 2,
							set = "SetBlacklist",
							get = "GetBlacklist",
							order = 2,
						},
						guildOnly = {
							type = "toggle",
							name = "Guild Only",
							desc = "Only invite players from your guild.",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.guildOnly = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.guildOnly
							end,
							order = 3,
						},
						whisperOnly = {
							type = "toggle",
							name = "Whisper Only",
							desc = "Only scan for triggers in whispers you receive.",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.whisperOnly = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.whisperOnly
							end,
							order = 3.5,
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
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.channelFiltering = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.channelFiltering
							end,
							order = 4,
						},
						filteredChannels = {
							type = "input",
							width = 1.8,
							name = "Channel Names",
							desc = "Comma-separated channel names for filtering. * can be used as a wildcard",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then
									if val == "" then
										profile.channelFiltering = "none"
									end
									profile.filteredChannels = val
								end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.filteredChannels
							end,
							disabled = function()
								local profile = AutoInvite:GetActiveProfile()
								return not profile or profile.channelFiltering == "none"
							end,
							order = 5,
						},
						whisperHeader = {
							type = "header",
							name = "Whisper Settings",
							order = 10,
						},
						inviteWhisper = {
							type = "toggle",
							name = "Whisper Invites",
							desc = "Send a whisper to players when inviting them.",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.inviteWhisper = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.inviteWhisper
							end,
							order = 11,
						},
						inviteWhisperTemplate = {
							type = "input",
							width = "double",
							name = "Whisper Template",
							desc = "Template for invite whispers.",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.inviteWhisperTemplate = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.inviteWhisperTemplate
							end,
							validate = function(info, val)
								return checkTemplateLength(val)
							end,
							order = 12,
						},
						inviteWhisperReminder = {
							type = "toggle",
							name = "Whisper Reminder",
							desc = "Send a second message to players after inviting them.",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.inviteWhisperReminder = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.inviteWhisperReminder
							end,
							order = 13,
						},
						inviteWhisperTemplateReminder = {
							type = "input",
							width = "double",
							name = "Reminder Template",
							desc = "Second message to players after inviting them.",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.inviteWhisperTemplateReminder = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.inviteWhisperTemplateReminder
							end,
							validate = function(info, val)
								return checkTemplateLength(val)
							end,
							order = 14,
						},
						behaviorHeader = {
							type = "header",
							name = "Behavior",
							order = 20,
						},
						turnOffWhileRaidAssist = {
							type = "toggle",
							name = "Disable in Raid Assist",
							desc = "Turn off AutoInvite when you are raid assist.",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.turnOffWhileRaidAssist = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.turnOffWhileRaidAssist
							end,
							order = 21,
						},
						autokick = {
							type = "toggle",
							name = "Auto-Kick on Full",
							desc = "|cffFF0000Requires manual interaction.|r Kicks the last member if the group is full.",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.autokick = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.autokick
							end,
							order = 22,
						},
						requestHeader = {
							type = "header",
							name = "Request Tracker",
							order = 30,
						},
						requestTracker = {
							type = "toggle",
							name = "Enable Request Tracker",
							desc = "Track request details from invite messages and display them in a frame.",
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.requestTracker = val end
								if val then
									AutoInvite:ShowRequestFrame()
								else
									AutoInvite:HideRequestFrame()
								end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.requestTracker
							end,
							order = 31,
						},
						-- Update: when clear how to compare locations better!
						-- sameCityOnly = {
						-- 	type = "toggle",
						-- 	name = "Same City Only",
						-- 	desc = "Only invite players if their request matches your current location.",
						-- 	set = function(info, val)
						-- 		local profile = AutoInvite:GetActiveProfile()
						-- 		if profile then profile.sameCityOnly = val end
						-- 	end,
						-- 	get = function(info)
						-- 		local profile = AutoInvite:GetActiveProfile()
						-- 		return profile and profile.sameCityOnly
						-- 	end,
						-- 	order = 31.5,
						-- },
						keywordPreset = {
							type = "select",
							width = 1.2,
							name = "Keyword Preset",
							desc = "Select a preset to populate the request keywords, or 'None' for custom keywords.",
							values = {
								["none"] = "None",
								["portal"] = "Portal (Cities)",
								["enchanting"] = "Enchanting",
							},
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then
									if val == "none" then
										profile.requestKeywords = ""
									elseif val == "portal" then
										profile.requestKeywords = defaultCityKeywords
									elseif val == "enchanting" then
										profile.requestKeywords = defaultEnchantKeywords
									end
								end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								if not profile or not profile.requestKeywords or profile.requestKeywords == "" then
									return "none"
								elseif profile.requestKeywords == defaultCityKeywords then
									return "portal"
								elseif profile.requestKeywords == defaultEnchantKeywords then
									return "enchanting"
								else
									return "none" -- Custom keywords
								end
							end,
							order = 32,
						},
						requestKeywords = {
							type = "input",
							width = "full",
							name = "Request Keywords",
							desc = "Comma-separated keywords in format 'keyword:DisplayName'. Example: OG:Orgrimmar,AGI:Agility",
							multiline = 3,
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.requestKeywords = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.requestKeywords
							end,
							order = 33,
						},
						requestTimeout = {
							type = "range",
							name = "Request Timeout (seconds)",
							desc = "How long to keep requests before auto-removing them.",
							min = 60,
							max = 600,
							step = 30,
							set = function(info, val)
								local profile = AutoInvite:GetActiveProfile()
								if profile then profile.requestTimeout = val end
							end,
							get = function(info)
								local profile = AutoInvite:GetActiveProfile()
								return profile and profile.requestTimeout or 300
							end,
							order = 34,
						},
						showRequestFrame = {
							type = "execute",
							name = "Show Request Frame",
							desc = "Show the requests frame.",
							func = function()
								AutoInvite:ShowRequestFrame()
							end,
							order = 35,
						},
					},
				},
			},
		},
	},
}

local defaults = {
	profile = {
		-- Global settings
		enabled = false,
		debug = false,
		activeProfile = "Default",
		minimap = {
			hide = false,
		},
		mutesounds = true,
		hideAutoWhispers = true,
		hideSystemGroupMessages = true,
		invited = 0,
		
		-- Named profiles (only one active at a time)
		profiles = {
			["Default"] = {
				triggers = "inv,Inv",
				blacklist = "wts,wtb,lfm,lfg,pst for,guild,raid,portal",
				channelFiltering = "none",
				filteredChannels = "",
				guildOnly = false,
				whisperOnly = true,
				inviteWhisper = true,
				inviteWhisperTemplate = "",
				inviteWhisperReminder = false,
				inviteWhisperTemplateReminder = "",
				turnOffWhileRaidAssist = false,
				autokick = false,
				requestTracker = false,
				-- sameCityOnly = false,
				requestKeywords = "",
				requestTimeout = 300,
			},
			["Portal Service"] = {
				triggers = "wtb port,wtb portal,lf port,lf portal,looking for portal,looking for port,need port,need portal,want port,want portal",
				blacklist = "wts,lfm,lfg,pst for,guild,raid",
				channelFiltering = "none",
				filteredChannels = "",
				guildOnly = false,
				whisperOnly = false,
				inviteWhisper = true,
				inviteWhisperTemplate = "Inviting you for a portal!",
				inviteWhisperReminder = true,
				inviteWhisperTemplateReminder = "Thank you for choosing my trusty portal service!",
				turnOffWhileRaidAssist = false,
				autokick = false,
				requestTracker = false,
				-- sameCityOnly = false,
				requestKeywords = defaultCityKeywords,
				requestTimeout = 300,
			}
		}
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
	
	-- Migration: Convert old flat settings to new profile structure
	if self.db.profile.triggers and not self.db.profile.profiles then
		self:Print("Migrating settings to new profile system...")
		self.db.profile.profiles = {
			["Default"] = {
				triggers = self.db.profile.triggers,
				blacklist = self.db.profile.blacklist or "",
				channelFiltering = self.db.profile.channelFiltering or "none",
				filteredChannels = self.db.profile.filteredChannels or "",
				guildOnly = self.db.profile.guildOnly or false,
				inviteWhisper = self.db.profile.inviteWhisper ~= false,
				inviteWhisperTemplate = self.db.profile.inviteWhisperTemplate or "Inviting you for a portal!",
				inviteWhisperReminder = self.db.profile.inviteWhisperReminder ~= false,
				inviteWhisperTemplateReminder = self.db.profile.inviteWhisperTemplateReminder or "Thank you for choosing my trusty portal service!",
				turnOffWhileRaidAssist = self.db.profile.turnOffWhileRaidAssist or false,
				autokick = self.db.profile.autokick or false,
				requestTracker = false,
				-- sameCityOnly = false,
				requestKeywords = "",
				requestTimeout = 300,
			}
		}
		self.db.profile.activeProfile = "Default"
		-- Clean up old flat settings (optional, keeps db cleaner)
		self.db.profile.triggers = nil
		self.db.profile.blacklist = nil
		self.db.profile.channelFiltering = nil
		self.db.profile.filteredChannels = nil
		self.db.profile.guildOnly = nil
		self.db.profile.inviteWhisper = nil
		self.db.profile.inviteWhisperTemplate = nil
		self.db.profile.inviteWhisperReminder = nil
		self.db.profile.inviteWhisperTemplateReminder = nil
		self.db.profile.turnOffWhileRaidAssist = nil
		self.db.profile.autokick = nil
		self:Print("Migration complete! Your settings are now in the 'Default' profile.")
	end
	
	-- Ensure profiles table exists (for fresh installs)
	if not self.db.profile.profiles then
		self.db.profile.profiles = {}
		for key, value in pairs(defaultProfileSettings) do
			if not self.db.profile.profiles["Default"] then
				self.db.profile.profiles["Default"] = {}
			end
			self.db.profile.profiles["Default"][key] = value
		end
		self.db.profile.activeProfile = "Default"
	end
	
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
