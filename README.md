# AutoInvite - WoW Automatic Invite Addon

AutoInvite is an addon for World of Warcraft designed to automatically invite players (currently) looking for portals. It monitors chat for trigger phrases and sends group invites automatically.

## Features

### General Settings
- **Enable/Disable**: Toggle the addon on or off as needed.
- **Debug Mode**: View detailed logs for troubleshooting.
- **Minimap Icon**: Option to show or hide the minimap icon.
- **Guild Only**: Only invite players from your guild.

### Messaging Settings
- **Invite Triggers**: Customize keywords to detect portal requests in chat (e.g., "wtb port", "lf portal", "need portal").
- **Blacklist**: Exclude messages with specific keywords to avoid unwanted triggers.
- **Channel Filtering**: Choose to exclude certain chat channels from triggering invites, or choose to only trigger from your preferred channels.
- **Whisper Invites**: Send personalized whispers to players being invited.
  - **Template Support**: Customize your invite message.
  - **Reminder Text**: Add an optional second line for additional information.

### Sound and Behavior
- **Mute Sounds**: Suppress party-related sounds while the addon is active.
- **Disable in Raid Assist**: Automatically turn off the addon when you're raid assisting.
- **Auto-Kick**: (Manual interaction required) Automatically remove the last group member when the group is full.
- **Hide AddOn Whispers**: Silence auto whispers sent out by AutoInvite.
- **Hide Group Notices**: Silence system group notices (e.g., "X has left the party").

## Usage

1. Install the addon in your WoW AddOns folder
2. Enable the addon in-game
3. Configure your trigger phrases and whisper templates via `/autoinvite` or `/ai`
4. The addon will automatically invite players who use your trigger phrases in chat
