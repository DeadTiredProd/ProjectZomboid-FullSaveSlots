require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISLabel"
require "ISUI/ISScrollingListBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISModalDialog"

FullSaveSlots = FullSaveSlots or {}

local SLOT_UI = ISPanel:derive("FullSaveSlotsPanel")
local PANEL = nil
local SPACING = 12
local BUTTON_HEIGHT = 32

local function getSelectedEntry(panel)
	if not panel or not panel.listbox or not panel.listbox.items then return nil end
	return panel.listbox.items[panel.listbox.selected]
end

local function setStatus(panel, message)
	panel.status = message or ""
end

local function getInfoLine(info)
	local mode = tostring(info.gameMode or "Unknown mode")
	local date = tostring(info.lastPlayed or "")
	return mode .. (date ~= "" and ("  |  " .. date) or "")
end

local function safeSlotName(value)
	local name = tostring(value or "")
	name = name:trim()
	name = name:gsub("[^A-Za-z0-9 _%-]", "_")
	name = name:gsub("%s+", " ")
	name = name:gsub("^%.*", "")
	name = name:gsub("%.*$", "")
	name = name:sub(1, 48):trim()
	return name
end

local function getCurrentSaveInfo()
	if not MainScreen or not MainScreen.instance or not MainScreen.instance.inGame then return nil, nil end
	local worldName = getWorld():getWorld()
	if not worldName or worldName == "" then return nil, nil end
	local info = getSaveInfo(worldName)
	if not info or not info.saveDir or not info.gameMode or not info.saveName then return nil, nil end
	return tostring(info.saveDir), info
end

local function queueSaveCopy(panel, sourceFolder, sourceInfo, name)
	if not sourceFolder or not sourceInfo or not sourceInfo.gameMode then
		return false, "Could not identify the source save slot."
	end
	local separator = getFileSeparator()
	local destinationFolder = tostring(sourceInfo.gameMode) .. separator .. name
	if checkSaveFolderExists(destinationFolder) then
		return false, "That slot name is already in use for this game mode."
	end
	local sourcePathOK, sourcePath = pcall(getAbsoluteSaveFolderName, sourceFolder)
	local destinationPathOK, destinationPath = pcall(getAbsoluteSaveFolderName, destinationFolder)
	if not sourcePathOK or not destinationPathOK or not sourcePath or not destinationPath then
		return false, "The game could not resolve the source and destination save folders."
	end
	local startedOK, requestId = pcall(fullSaveSlotsBeginCopy, tostring(sourcePath), tostring(destinationPath))
	if not startedOK then
		return false, "The Java save module is unavailable. Enable ZombieBuddy and restart the game."
	end
	requestId = tostring(requestId or "")
	if requestId:sub(1, 6) == "ERROR:" then
		return false, requestId:sub(7)
	end
	if requestId == "" then
		return false, "The Java save module did not start the copy."
	end
	panel.pendingCopy = {
		id = requestId,
		name = name,
		folder = destinationFolder,
		startedAt = getTimestampMs(),
		wasInGame = panel.inGame,
	}
	setStatus(panel, "Copying the complete save slot… keep the game paused until it finishes.")
	return true
end

local function drawWrapped(panel, text, x, y, width, r, g, b, a, font)
	local line = ""
	local height = getTextManager():getFontHeight(font)
	for word in tostring(text):gmatch("%S+") do
		local candidate = (line == "") and word or (line .. " " .. word)
		if line ~= "" and getTextManager():MeasureStringX(font, candidate) > width then
			panel:drawText(line, x, y, r, g, b, a, font)
			y = y + height + 2
			line = word
		else
			line = candidate
		end
	end
	if line ~= "" then panel:drawText(line, x, y, r, g, b, a, font) end
	return y + height
end

function SLOT_UI:initialise()
	ISPanel.initialise(self)
	self.background = true
	self.backgroundColor = { r = 0.035, g = 0.045, b = 0.055, a = 0.97 }
	self.borderColor = { r = 0.72, g = 0.75, b = 0.78, a = 0.9 }
end

function SLOT_UI:createButton(x, y, width, title, callback)
	local button = ISButton:new(x, y, width, BUTTON_HEIGHT, title, self, callback)
	button:initialise()
	button:instantiate()
	button:setAnchorLeft(true)
	button:setAnchorTop(false)
	button:setAnchorBottom(true)
	self:addChild(button)
	return button
end

function SLOT_UI:createChildren()
	self.inGame = MainScreen and MainScreen.instance and MainScreen.instance.inGame or false
	local titleHeight = getTextManager():getFontHeight(UIFont.Large)
	local top = SPACING * 2 + titleHeight
	local bottom = self.height - SPACING * 2 - BUTTON_HEIGHT
	local bodyHeight = bottom - top - SPACING
	local listWidth = math.floor(self.width * 0.43)

	self.listbox = ISScrollingListBox:new(SPACING, top, listWidth, bodyHeight)
	self.listbox:initialise()
	self.listbox:instantiate()
	self.listbox:setAnchorLeft(true)
	self.listbox:setAnchorTop(true)
	self.listbox:setAnchorBottom(true)
	self.listbox.drawBorder = true
	self.listbox.itemheight = getTextManager():getFontHeight(UIFont.Medium) + 18
	self.listbox.doDrawItem = function(list, y, entry, alternate)
		local selected = list.selected == entry.index
		if selected then
			list:drawRect(0, y, list.width, list.itemheight - 1, 0.8, 0.23, 0.32, 0.38)
		elseif alternate then
			list:drawRect(0, y, list.width, list.itemheight - 1, 0.18, 0.15, 0.17, 0.19)
		end
		local info = entry.item
		local color = selected and { 1, 1, 1, 1 } or { 0.88, 0.9, 0.91, 1 }
		list:drawText(tostring(info.saveName or entry.text), 10, y + 2, color[1], color[2], color[3], color[4], UIFont.Medium)
		list:drawText(getInfoLine(info), 10, y + getTextManager():getFontHeight(UIFont.Medium) + 3, 0.69, 0.74, 0.77, 1, UIFont.Small)
		return y + list.itemheight
	end
	self.listbox:setOnMouseDoubleClick(self, function(panel) panel:onLoadSlot() end)
	self:addChild(self.listbox)

	local detailX = self.listbox:getRight() + SPACING
	self.detailX = detailX
	self.detailWidth = self.width - detailX - SPACING

	local inputY = bottom - BUTTON_HEIGHT - SPACING
	self.slotName = ISTextEntryBox:new("", detailX, inputY, self.detailWidth, BUTTON_HEIGHT)
	self.slotName:initialise()
	self.slotName:instantiate()
	self.slotName:setAnchorLeft(true)
	self.slotName:setAnchorRight(true)
	self.slotName:setAnchorTop(false)
	self.slotName:setAnchorBottom(true)
	self.slotName:setTooltip("Name for the independent copy of the selected world")
	self:addChild(self.slotName)

	local buttonY = self.height - SPACING - BUTTON_HEIGHT
	self.loadButton = self:createButton(SPACING, buttonY, 150, "Load Slot", SLOT_UI.onLoadSlot)
	self.cloneButton = self:createButton(self.loadButton:getRight() + 8, buttonY, 170, self.inGame and "Save Slot" or "Clone Slot", SLOT_UI.onCloneSlot)
	self.deleteButton = self:createButton(self.cloneButton:getRight() + 8, buttonY, 150, "Delete Slot", SLOT_UI.onDeleteSlot)
	self.closeButton = self:createButton(self.width - SPACING - 130, buttonY, 130, "Back", SLOT_UI.onClose)
	self.loadButton:setAnchorBottom(true)
	self.cloneButton:setAnchorBottom(true)
	self.deleteButton:setAnchorBottom(true)
	self.closeButton:setAnchorLeft(false)
	self.closeButton:setAnchorRight(true)
	self.closeButton:setAnchorBottom(true)

	self:refreshSlots()
end

function SLOT_UI:refreshSlots(preferredFolder)
	self.listbox:clear()
	local directories = getFullSaveDirectoryTable()
	local entries = {}
	local currentFolder = nil
	if self.inGame then
		currentFolder = getCurrentSaveInfo()
		self.currentSaveFolder = currentFolder
	end
	for _, folder in ipairs(directories) do
		local info = getSaveInfo(folder)
		if info and info.saveName and info.gameMode and info.gameMode ~= "Multiplayer" then
			info.lastPlayed = getLastPlayedDate(folder)
			table.insert(entries, { folder = folder, info = info })
		end
	end
	table.sort(entries, function(a, b)
			local left = tostring(a.info.saveName):lower()
			local right = tostring(b.info.saveName):lower()
			if left == right then return tostring(a.info.gameMode) < tostring(b.info.gameMode) end
			return left < right
		end)
	local selectedIndex = 1
	for index, entry in ipairs(entries) do
		self.listbox:addItem(entry.folder, entry.info)
		if (preferredFolder and entry.folder == preferredFolder) or (not preferredFolder and currentFolder and entry.folder == currentFolder) then
			selectedIndex = index
		end
	end
	self.listbox.selected = (#self.listbox.items > 0) and selectedIndex or 0
	if #self.listbox.items == 0 then
		setStatus(self, "No single-player saves found. Start a world, then return here to manage slots.")
	elseif self.inGame then
		setStatus(self, "Save Slot stores the paused world as a separate, loadable slot.")
	else
		setStatus(self, "Choose a world. Clone Slot makes a separate, complete copy of its save folder.")
	end
end

function SLOT_UI:render()
	self:pollCopyResult()
	ISPanel.render(self)
	self:drawTextCentre("FULL SAVE SLOTS", self.width / 2, SPACING, 1, 1, 1, 1, UIFont.Large)
	local entry = getSelectedEntry(self)
	local x = self.detailX
	local width = self.detailWidth
	local y = self.listbox.y + 4
	if entry then
		local info = entry.item
		self:drawText(tostring(info.saveName or entry.text), x, y, 1, 1, 1, 1, UIFont.Large)
		y = y + getTextManager():getFontHeight(UIFont.Large) + SPACING
		self:drawText("Mode: " .. tostring(info.gameMode or "Unknown"), x, y, 0.83, 0.88, 0.9, 1, UIFont.Medium)
		y = y + getTextManager():getFontHeight(UIFont.Medium) + 6
		local lastPlayed = tostring(info.lastPlayed or "Unknown"):gsub("^Last played:%s*", "")
		self:drawText("Last played: " .. lastPlayed, x, y, 0.72, 0.77, 0.8, 1, UIFont.Small)
		y = y + getTextManager():getFontHeight(UIFont.Small) + 6
		self:drawText("World version: " .. tostring(info.worldVersion or "Unknown"), x, y, 0.72, 0.77, 0.8, 1, UIFont.Small)
		y = y + getTextManager():getFontHeight(UIFont.Small) + 6
		y = drawWrapped(self, "Map: " .. tostring(info.mapName or "Unknown"), x, y, width, 0.72, 0.77, 0.8, 1, UIFont.Small) + SPACING
		local helpText = self.inGame and "Save Slot copies the current paused world. Loading another slot saves this world first; loading the running slot reloads its last saved state and discards unsaved changes." or "Clone this slot to create an independent branch of the full world, including its map, character, settings, and mod list."
		drawWrapped(self, helpText, x, y, width, 0.88, 0.9, 0.92, 1, UIFont.Small)
	else
		self:drawText("Your saved worlds will appear here.", x, y, 0.8, 0.84, 0.86, 1, UIFont.Medium)
	end
	self:drawText("New slot name", x, self.slotName.y - getTextManager():getFontHeight(UIFont.Small) - 3, 0.75, 0.79, 0.82, 1, UIFont.Small)
	if self.status and self.status ~= "" then
		drawWrapped(self, self.status, x, self.slotName:getBottom() + 8, width, 0.82, 0.84, 0.86, 1, UIFont.Small)
	end
end

function SLOT_UI:pollCopyResult()
	local pending = self.pendingCopy
	if not pending then return end
	local now = getTimestampMs()
	if now - (self.lastCopyPoll or 0) < 300 then return end
	self.lastCopyPoll = now
	local statusOK, result = pcall(fullSaveSlotsCopyStatus, pending.id)
	if not statusOK then
		self.pendingCopy = nil
		setStatus(self, "The Java save module stopped responding. Restart the game and try again.")
		return
	end
	result = tostring(result or "")
	if result == "RUNNING" then return end
	self.pendingCopy = nil
	pcall(fullSaveSlotsForgetCopy, pending.id)
	if result == "OK" then
		self.slotName:setText("")
		self:refreshSlots(pending.folder)
		setStatus(self, (pending.wasInGame and "Saved current world as slot: " or "Created independent slot: ") .. pending.name)
	else
		local detail = result:gsub("^ERROR:", "")
		setStatus(self, "Copy failed: " .. (detail ~= "" and detail or "The Java save module could not copy the save folder."))
	end
end

function SLOT_UI:onLoadSlot()
	local entry = getSelectedEntry(self)
	if not entry then
		setStatus(self, "Select a slot first.")
		return
	end
	local info = entry.item
	if self.inGame then
		local reloadCurrentSlot = entry.text == self.currentSaveFolder
		if isClient() or isServer() then
			setStatus(self, "Pause-menu slot switching is supported in single-player only.")
			return
		end
		self:removeFromUIManager()
		PANEL = nil
		if not reloadCurrentSlot then saveGame() end
		local challenge = nil
		for _, candidate in ipairs(ChallengeList or {}) do
			if candidate.gameMode == info.gameMode then
				challenge = candidate
				break
			end
		end
		if challenge then
			ChallengeData.chosenChallenge = challenge
			doChallenge(challenge)
		else
			getWorld():setGameMode(info.gameMode)
		end
		getWorld():setWorld(info.saveName)
		MainScreen.instance:setDefaultSandboxVars()
		MainScreen.continueLatestSaveAux()
		return
	end
	self:removeFromUIManager()
	PANEL = nil
	if MainScreen.instance and MainScreen.instance.bottomPanel then
		MainScreen.instance.bottomPanel:setVisible(true)
	end
	MainScreen.continueLatestSave(info.gameMode, info.saveName)
end

function SLOT_UI:onCloneSlot()
	if self.pendingCopy then
		setStatus(self, "A slot copy is already in progress.")
		return
	end
	local entry = getSelectedEntry(self)
	if not entry then
		setStatus(self, "Select a slot to clone.")
		return
	end
	local name = safeSlotName(self.slotName:getText())
	if name == "" then
		setStatus(self, "Enter a name for the new slot.")
		return
	end
	local sourceFolder = entry.text
	local info = entry.item
	if self.inGame then
		if isClient() or isServer() then
			setStatus(self, "Pause-menu slot saving is supported in single-player only.")
			return
		end
		sourceFolder, info = getCurrentSaveInfo()
		if not sourceFolder or not info then
			setStatus(self, "Could not identify the current save slot.")
			return
		end
		setStatus(self, "Saving the current world before copying its slot…")
		local saveOk, saveError = pcall(saveGame)
		if not saveOk then
			setStatus(self, "The current world could not be saved: " .. tostring(saveError):sub(1, 80))
			return
		end
		info = getSaveInfo(sourceFolder)
	end
	local queued, result = queueSaveCopy(self, sourceFolder, info, name)
	if not queued then
		setStatus(self, result)
		return
	end
end

function SLOT_UI:onDeleteSlot()
	local entry = getSelectedEntry(self)
	if not entry then
		setStatus(self, "Select a slot first.")
		return
	end
	if self.inGame and entry.text == self.currentSaveFolder then
		setStatus(self, "The running slot cannot be deleted. Delete it from the main menu after leaving this world.")
		return
	end
	local text = "Delete the complete save slot '" .. tostring(entry.item.saveName) .. "'? This cannot be undone."
	local modal = ISModalDialog:new(getCore():getScreenWidth() / 2 - 220, getCore():getScreenHeight() / 2 - 60, 440, 120, text, true, self, SLOT_UI.onDeleteConfirm)
	modal:initialise()
	modal:addToUIManager()
	modal:setAlwaysOnTop(true)
	self.deleteModal = modal
end

function SLOT_UI:onDeleteConfirm(button)
	if button and button.internal == "YES" then
		local entry = getSelectedEntry(self)
		if entry then
			deleteSave(entry.text)
			self:refreshSlots()
			setStatus(self, "Deleted the selected slot.")
		end
	end
	self.deleteModal = nil
end

function SLOT_UI:onClose()
	self:removeFromUIManager()
	PANEL = nil
	if MainScreen.instance and MainScreen.instance.bottomPanel then
		MainScreen.instance.bottomPanel:setVisible(true)
	end
end

function FullSaveSlots.open()
	if PANEL then
		PANEL:refreshSlots()
		PANEL:bringToTop()
		return
	end
	local screenWidth = getCore():getScreenWidth()
	local screenHeight = getCore():getScreenHeight()
	local width = math.min(1180, screenWidth - 80)
	local height = math.min(720, screenHeight - 80)
	PANEL = SLOT_UI:new((screenWidth - width) / 2, (screenHeight - height) / 2, width, height)
	PANEL:initialise()
	PANEL:instantiate()
	PANEL:addToUIManager()
	PANEL:setAlwaysOnTop(true)
	if MainScreen.instance and MainScreen.instance.bottomPanel then
		MainScreen.instance.bottomPanel:setVisible(false)
	end
end

local function installMainMenuOption()
	local main = MainScreen and MainScreen.instance
	if not main or main.inGame or not main.bottomPanel or main.saveSlotsOption then return end
	local anchor = main.creditOption or main.exitOption or main.survivalOption
	local y = anchor and (anchor:getBottom() + 16) or (main.bottomPanel:getHeight() - 40)
	local height = getTextManager():getFontHeight(UIFont.Large) + 16
	local option = ISLabel:new(0, y, height, "SAVE SLOTS", 1, 1, 1, 1, UIFont.Large, true)
	option.internal = "SAVE_SLOTS"
	option:initialise()
	option.fade = UITransition.new()
	option.fade:setFadeIn(false)
	option.prerender = MainScreen.prerenderBottomPanelLabel
	option.onMouseDown = function()
		if main.delay > 0 or main.tutorialButton or main.checkSavefileModal then return true end
		getSoundManager():playUISound("UIActivateMainMenuItem")
		FullSaveSlots.open()
		return true
	end
	main.bottomPanel:addChild(option)
	main.saveSlotsOption = option
	main.bottomPanel:setHeight(math.max(main.bottomPanel:getHeight(), option:getBottom() + 8))
end

local function layoutPauseMenuOptions(main)
	if not main or not main.saveSlotsOption or not main.optionsOption or not main.exitOption then return end
	main.saveSlotsOption:setY(main.optionsOption:getBottom() + 16)
	main.exitOption:setY(main.saveSlotsOption:getBottom() + 16)
	if main.quitToDesktopOption then
		main.quitToDesktopOption:setY(main.exitOption:getBottom() + 16)
		main.bottomPanel:setHeight(main.quitToDesktopOption:getBottom() + 8)
	else
		main.bottomPanel:setHeight(main.exitOption:getBottom() + 8)
	end
end

local function hookPauseMenuLayout()
	if MainScreen.FullSaveSlotsLayoutHook then return end
	local originalRender = MainScreen.render
	MainScreen.render = function(self)
		originalRender(self)
		if self.inGame and self.saveSlotsOption then
			layoutPauseMenuOptions(self)
		end
	end
	MainScreen.FullSaveSlotsLayoutHook = true
end

local function installPauseMenuOption()
	local main = MainScreen and MainScreen.instance
	if not main or not main.inGame or not main.bottomPanel or main.saveSlotsOption then return end
	if isClient() or isServer() then return end
	local height = getTextManager():getFontHeight(UIFont.Large) + 16
	local option = ISLabel:new(0, 0, height, "SAVE SLOTS", 1, 1, 1, 1, UIFont.Large, true)
	option.internal = "SAVE_SLOTS"
	option:initialise()
	option.fade = UITransition.new()
	option.fade:setFadeIn(false)
	option.prerender = MainScreen.prerenderBottomPanelLabel
	option.onMouseDown = function()
		getSoundManager():playUISound("UIActivateMainMenuItem")
		FullSaveSlots.open()
		return true
	end
	main.bottomPanel:addChild(option)
	main.saveSlotsOption = option
	main.maxMenuItemWidth = math.max(main.maxMenuItemWidth or 0, option:getWidth())
	for _, child in pairs(main.bottomPanel:getChildren()) do
		if child.Type == "ISLabel" then child:setWidth(math.max(main.bottomPanel:getWidth(), main.maxMenuItemWidth)) end
	end
	hookPauseMenuLayout()
	layoutPauseMenuOptions(main)
end

local ACTIVE_SPLASH = nil
local SPLASH_FADE_IN_MS = 2500
local SPLASH_HOLD_MS = 4000
local SPLASH_FADE_OUT_MS = 2500

local function finishHellfireSplash(splash)
	if not splash or splash.finished then return end
	splash.finished = true
	if splash.player and splash.previousBlockMovement ~= nil then
		pcall(function() splash.player:setBlockMovement(splash.previousBlockMovement) end)
	end
	if splash.pauseGame then
		local pauseMenuOpen = MainScreen and MainScreen.instance and MainScreen.instance.inGame and MainScreen.instance:isVisible()
		pcall(function() setGameSpeed(pauseMenuOpen and 0 or (splash.previousGameSpeed or 1)) end)
	end
	if ACTIVE_SPLASH == splash then ACTIVE_SPLASH = nil end
end

local function drawHellfireSplash()
	local splash = ACTIVE_SPLASH
	if not splash then return end
	if splash.pauseGame then
		local speedOk, speed = pcall(getGameSpeed)
		if speedOk and speed ~= 0 then pcall(function() setGameSpeed(0) end) end
	end
	local elapsed = getTimestampMs() - splash.startedAt
	local screenWidth = getCore():getScreenWidth()
	local screenHeight = getCore():getScreenHeight()
	if elapsed < SPLASH_FADE_IN_MS + SPLASH_HOLD_MS then
		local logoAlpha = math.min(1, elapsed / SPLASH_FADE_IN_MS)
		UIManager.DrawTexture(UIManager.getBlack(), 0, 0, screenWidth, screenHeight, 1)
		if splash.texture then
			UIManager.DrawTexture(splash.texture, 0, 0, screenWidth, screenHeight, logoAlpha)
		end
	elseif elapsed < SPLASH_FADE_IN_MS + SPLASH_HOLD_MS + SPLASH_FADE_OUT_MS then
		local fadeOutElapsed = elapsed - SPLASH_FADE_IN_MS - SPLASH_HOLD_MS
		local alpha = 1 - math.min(1, fadeOutElapsed / SPLASH_FADE_OUT_MS)
		if splash.texture then
			UIManager.DrawTexture(splash.texture, 0, 0, screenWidth, screenHeight, alpha)
		end
	else
		finishHellfireSplash(splash)
	end
end

local function startHellfireSplash()
	if ACTIVE_SPLASH or isClient() or isServer() then return end
	local speedOk, speed = pcall(getGameSpeed)
	local player = getPlayer()
	local splash = {
		startedAt = getTimestampMs(),
		texture = getTexture("media/ui/HellfireMadeIt.png"),
		player = player,
		pauseGame = true,
		previousGameSpeed = (speedOk and speed and speed > 0) and speed or 1,
	}
	if player then
		local blockOk, wasBlocked = pcall(function() return player:isBlockMovement() end)
		if blockOk then splash.previousBlockMovement = wasBlocked end
		pcall(function() player:setBlockMovement(true) end)
	end
	pcall(function() setGameSpeed(0) end)
	ACTIVE_SPLASH = splash
end

Events.OnPostUIDraw.Add(drawHellfireSplash)
Events.OnMainMenuEnter.Add(installMainMenuOption)
Events.OnResetLua.Add(installMainMenuOption)
Events.OnGameStart.Add(installPauseMenuOption)
Events.OnGameStart.Add(startHellfireSplash)
