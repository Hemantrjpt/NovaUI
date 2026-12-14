--[[
	LumenUI + Junkie key system (converted from MacUI version)
	UI:  https://github.com/Hemantrjpt/LumenUI
	SDK: https://jnkie.com/sdk/library.lua  (check_key / get_key_link / load_script)

	Fill in CONFIG.Junkie with your dashboard values.
]]

----------------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------------
local CONFIG = {
	Name     = "TITANIC HUB",
	Subtitle = "Key System",
	FileName = "TitanicHub_Pkey.txt",   -- local saved key

	Junkie = {
		Service    = "Premium",
		Identifier = "1165534",
		Provider   = "Premium",   -- used by Get Key
		ScriptId   = "169c0c548db5629f3672bf4723c4f47d593dc47e77384b63aab3e226219eeec2", -- public token of the protected script
	},

	-- true  = this file is a standalone loader: after a valid key it calls Junkie.load_script().
	-- false = this UI is the "UI Source" INSIDE the protected script: it must NOT call
	--         load_script() (it would load itself again); it just lets execution continue.
	LoadProtectedScript = true,

	Links = {
		Buy     = "https://discord.gg/titanichub",             -- shop link
		Discord = "https://discord.gg/titanichub",
	},

	MaxAttempts = 5,   -- failed tries before lockout
	LockSeconds = 30,
}

----------------------------------------------------------------------
-- SDK
----------------------------------------------------------------------
local Junkie = loadstring(game:HttpGet("https://jnkie.com/sdk/library.lua"))()
Junkie.service    = CONFIG.Junkie.Service
Junkie.identifier = CONFIG.Junkie.Identifier
Junkie.provider   = CONFIG.Junkie.Provider
Junkie.script_id  = CONFIG.Junkie.ScriptId

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function copy(text)
	local fn = setclipboard or toclipboard or (Clipboard and Clipboard.set)
	if fn then
		return (pcall(fn, text))
	end
	return false
end

local function saveKey(key)
	if writefile then pcall(writefile, CONFIG.FileName, key) end
end

local function loadSavedKey()
	if isfile and readfile then
		local ok, has = pcall(isfile, CONFIG.FileName)
		if ok and has then
			local ok2, v = pcall(readfile, CONFIG.FileName)
			if ok2 and v then return (tostring(v):gsub("%s+", "")) end
		end
	end
	return ""
end

local function clearSavedKey()
	if delfile then pcall(delfile, CONFIG.FileName) end
end

-- Runs after the key is accepted (and after load_script if enabled).
local function OnSuccess(key, result)
	-- put extra logic here, e.g. check result.JD_TIER == "elite"
end

----------------------------------------------------------------------
-- UI (LumenUI)
----------------------------------------------------------------------
local Lumen = loadstring(game:HttpGet("https://raw.githubusercontent.com/Hemantrjpt/LumenUI/refs/heads/main/LumenUI.lua"))()
if not Lumen then
	warn("[TITANIC HUB] LumenUI failed to load")
	return
end

local Window = Lumen:CreateWindow({
	Title = CONFIG.Name,
	Subtitle = CONFIG.Subtitle,
	Icon = "key-round",
	Size = UDim2.fromOffset(500, 400),
	ToggleKey = Enum.KeyCode.RightShift,
	ConfigFolder = "TitanicHubKey",
	Resizable = false,
	ConfirmClose = false,
})

local function notify(title, content, kind, duration)
	pcall(function()
		Lumen:Notify({
			Title = title,
			Content = content,
			Type = kind or "info",
			Duration = duration or 3,
		})
	end)
end

local Page = Window:AddTab({ Name = "Key", Icon = "key-round" })

local Entry = Page:AddSection({ Title = "Authentication", Icon = "key-round" })

local keyInput = Entry:AddTextbox({
	Title = "License key",
	Placeholder = "Paste your key",
	Flag = "TitanicHubKey",
	ClearOnFocus = false,
})

local statusLabel = Entry:AddLabel("Status: Waiting for key")

local STATUS_COLORS = {
	Neutral = "#8E95A5",
	Accent  = "#A3E635",
	Warning = "#FFA500",
	Danger  = "#FF5252",
	Success = "#00E676",
}

local function setStatus(text, kind)
	local color = STATUS_COLORS[kind or "Neutral"] or STATUS_COLORS.Neutral
	local safe = tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
	pcall(function()
		statusLabel:SetText('Status: <font color="' .. color .. '">' .. safe .. "</font>")
	end)
end

local busy, fails, lockedUntil, finished = false, 0, 0, false
local verifyBtn

local function setBusy(on)
	pcall(function()
		if verifyBtn and verifyBtn.SetDisabled then
			verifyBtn:SetDisabled(on == true)
		end
	end)
end

local function readKey()
	local raw = ""
	pcall(function() raw = keyInput:Get() or "" end)
	return (tostring(raw):gsub("%s+", ""))
end

local function attempt(key, silent)
	if busy or finished then return end
	if key == "" then
		setStatus("Enter a key first", "Warning")
		return
	end
	if os.clock() < lockedUntil then
		setStatus(("Locked, wait %ds"):format(math.ceil(lockedUntil - os.clock())), "Danger")
		return
	end

	busy = true
	setBusy(true)
	setStatus("Checking key...", "Accent")

	-- check_key can yield and can raise, so always pcall it
	local ok, result = pcall(Junkie.check_key, key)

	setBusy(false)
	busy = false

	if not ok or type(result) ~= "table" then
		setStatus("Request failed, try again", "Warning")
		if not silent then
			notify("Request failed", "Could not reach the key server.", "warning", 3)
		end
		return
	end

	if result.valid then
		finished = true
		saveKey(key)
		local tier = result.JD_TIER_NAME or (result.is_premium and "Premium" or "Standard")
		setStatus("Key valid (" .. tier .. ")", "Success")
		notify("Key accepted", "Tier: " .. tier, "success", 3)
		task.wait(1)
		Window:Destroy(true)

		getgenv().SCRIPT_KEY = key
		task.spawn(function()
			if CONFIG.LoadProtectedScript then
				local lok, lerr = pcall(Junkie.load_script)
				if not lok then warn("[" .. CONFIG.Name .. "] load_script failed: " .. tostring(lerr)) end
			end
			OnSuccess(key, result)
		end)
		return
	end

	local err = tostring(result.error or "Invalid key")
	local transient = err == "ERROR" or err:find("^http") ~= nil
	local msg = err
	if err == "http 429" then msg = "Too many requests, wait a bit" end
	setStatus(msg, transient and "Warning" or "Danger")
	if not silent then
		notify("Key rejected", msg, "error", 3)
	end
	if transient then return end

	clearSavedKey()
	fails += 1
	if fails >= CONFIG.MaxAttempts then
		fails = 0
		lockedUntil = os.clock() + CONFIG.LockSeconds
		setStatus(("Too many attempts, locked %ds"):format(CONFIG.LockSeconds), "Danger")
	end
end

verifyBtn = Entry:AddButton({
	Title = "Verify key",
	Icon = "circle-check",
	Style = "Primary",
	Callback = function() task.spawn(attempt, readKey()) end,
})

-- Links ----------------------------------------------------------------
local Links = Page:AddSection({ Title = "Get access", Icon = "link" })

local function shareLink(title, url)
	if copy(url) then
		notify(title, "Link copied to clipboard", "success", 2)
	else
		notify(title, url, "info", 10)
	end
end

-- Get Key (Junkie access flow)
local gettingLink = false
Links:AddButton({
	Title = "Get Key link",
	Description = "Free key via the access flow",
	Icon = "key-round",
	Callback = function()
		if gettingLink then return end
		gettingLink = true
		task.spawn(function()
			local ok, link, err = pcall(Junkie.get_key_link)
			gettingLink = false
			if not ok then
				notify("Get Key", "Request failed, try again.", "warning", 3)
			elseif link then
				shareLink("Get Key", link)
			elseif err == "RATE_LIMITED" then -- exact SDK spelling
				notify("Get Key", "Too many requests, wait before trying again.", "warning", 3)
			else
				notify("Get Key", "Could not create a link: " .. tostring(err), "error", 4)
			end
		end)
	end,
})

Links:AddButton({
	Title = "Buy Premium",
	Description = "Instant delivery - copy shop link",
	Icon = "shopping-cart",
	Callback = function() shareLink("Buy Premium", CONFIG.Links.Buy) end,
})

Links:AddButton({
	Title = "Discord",
	Description = "Support and announcements - copy invite link",
	Icon = "message-circle",
	Callback = function() shareLink("Discord", CONFIG.Links.Discord) end,
})

-- Auto-check the saved key (one check per launch) ----------------------
task.spawn(function()
	local saved = loadSavedKey()
	if saved ~= "" then
		pcall(function() keyInput:Set(saved) end)
		attempt(saved, true)
	end
end)

Lumen:LoadAutoConfig()

return Window
