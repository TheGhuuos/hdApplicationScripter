--[[

if you deny me again i will cry yep that's right... cry, and i cry a lot, 🥲🥲🥲🥲
-------------------
MainClass for the RobberyService

public module used:
- ZonePlus by HD

!! FOR APPLICATION READERS:
- Go to the "supplier"
- Grab a "Drill kit"
- Head to the bank and rob the vault
- Run back to the supplier to drop-off

]]

local Main = {}
Main.Robberies = {}
Main.__index = Main

--[Services]
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

--[Remotes]
local Remotes = ReplicatedStorage.Remotes
local NotifyRemote = Remotes.Notify

--[Modules]
local Formatting = require(ReplicatedStorage.Shared.Formatting)
local ZonePlus = require(ServerStorage.Assets.Modules.Zone)

--[Controllers]
local Controllers = ReplicatedStorage.Controllers
local AnimationController = require(Controllers.AnimationController)

--[New]

-- this sets up a metatable and this makes this behave like a "class" since Lua has no real classes
function Main.New(folder : Folder, config : tbl)

	-- sanity checks to avoid broken robbery setups
	-- if any of these are missing, it throws an error and stops the module from loading wrong
	assert(folder, "RobberyClass: folder missing")
	assert(config, "RobberyClass: config missing")
	assert(config.Valuables, "RobberyClass: valuables missing")
	assert(config.Cooldown, "RobberyClass: cooldown missing")

	-- making it into a metatable so i can run functions independently per robbery type (vault, jewelry etc)
	-- acts like creating an "instance" of the robbery
	local self = setmetatable({}, Main)

	-- Variables :: main
	self.Folder = folder
	self.ActiveRobbery = false -- if this specific robbery is ongoing
	self.Cooldown = true -- cooldown always starts true so it can set itself up

	-- Instances
	self.Valuables = folder.Valuables
	self.VaultInstance = folder.Vault

	-- Variables :: misc
	self.Config = config
	self.InVault = {} -- players currently inside the vault zone

	-- -> Setting up zones via ZonePlus
	-- ZonePlus basically creates a 3D region that tracks players entering/exiting
	-- it does not automatically store players so we do it ourselves below
	local Zone = ZonePlus.new(folder.VaultZone)

	-- triggers whenever someone steps into the vault area
	-- ZonePlus is used for checking who is inside the vault zone because .Touched is horrid for this type of thing

	Zone.playerEntered:Connect(function(player)
		print("hi")
		if not self.ActiveRobbery then
			-- somebody trying to glitch in while robbery isn't active -> throw them out
			self:Kick(player)
			return
		end

		-- store them so we can kick on reset etc
		table.insert(self.InVault, player)
	end)

	-- same thing but for leaving the zone
	Zone.playerExited:Connect(function(player)
		local Found = table.find(self.InVault, player)
		if not Found then return end
		table.remove(self.InVault, Found)
	end)

	-- initial display text
	self:SetDisplay(string.format("The %s is not being robbed.", self.Config.Name))

	-- vault prompt triggers vault planting logic
	self.VaultInstance.Main.ProximityPrompt.Triggered:Connect(function(player)
		self:Vault(player)
	end)

	-- Setting up prompts on every valuable (gold bars etc)
	-- if they don't have a prompt, one gets created
	for _, value in self.Valuables:GetChildren() do
		local ProximityPrompt : ProximityPrompt = value:FindFirstChildOfClass("ProximityPrompt")

		if not ProximityPrompt then
			ProximityPrompt = Instance.new("ProximityPrompt")
			ProximityPrompt.HoldDuration = 3
			ProximityPrompt.ActionText = "Steal"
			ProximityPrompt.ObjectText = "Gold bar"
			ProximityPrompt.Parent = value
		end

		-- each valuable can be stolen
		ProximityPrompt.Triggered:Connect(function(player)
			self:Steal(player, value)
		end)
	end

	-- initial cooldown setup before this robbery becomes usable
	for i = self.Config.Cooldown, 1, -1 do
		self:SetDisplay("Cooldown ending in " .. i)
		task.wait(1)
	end

	self:SetDisplay(string.format("The %s is not being robbed.", self.Config.Name))
	self.Cooldown = false

	return self
end

-- teleport a player out of the vault zone
function Main:Kick(player : Player)
	player.Character:PivotTo(self.Folder.VaultZone.Attachment.WorldCFrame)
end

-- robbery actually starts AFTER the drill finishes
-- this handles the "active" robbery state + notifies players etc
function Main:Start()
	if self.ActiveRobbery or self.Cooldown then
		return -- just making sure it's valid to start
	end

	self.ActiveRobbery = true

	-- global broadcast, the radio is a "sort" of template the notification controller uses
	NotifyRemote:FireAllClients("Radio", "The bank is being robbed", 15)

	-- start sirens
	for _, value in self.Folder.Alarms:GetChildren() do
		if not value:IsA("Part") or not value:FindFirstChildOfClass("Sound") then continue end
		value.Sound:Play()
	end

	-- full duration of robbery timer
	-- players have this much time to steal stuff before it resets
	for i = self.Config.Duration + self.Config.DrillDuration, 1, -1 do
		self:SetDisplay("Robbery ending in " .. i)
		task.wait(1)
	end

	self:Reset()
end

-- loop thru everything via a for loop, this itiriitiares (?) thru all the objects
function Main:SetDisplay(text : string)
	for _, value in self.Folder.NoticeParts:GetChildren() do
		if not value:IsA("BasePart") then continue end
		value.BillboardGui.TextLabel.Text = text
	end
end

-- fully resets robbery state back to default
-- closes vault door, resets valuables, kicks players, restarts cooldown etc
function Main:Reset()
	if not self.ActiveRobbery then return end

	self.ActiveRobbery = false
	self.Cooldown = true

	-- kick everyone out of the vault
	for _, player in self.InVault do
		if not player:IsA("Player") then continue end
		self:Kick(player)
	end

	self.InVault = {}

	-- stop alarms
	for _, value in self.Folder.Alarms:GetChildren() do
		if not value:IsA("Part") or not value:FindFirstChildOfClass("Sound") then continue end
		value.Sound:Stop()
	end

	-- reset valuables + re-enable prompts
	for _, value in self.Valuables:GetChildren() do
		if not value:IsA("MeshPart") then continue end
		value.Transparency = 0
		local prompt = value:FindFirstChildOfClass("ProximityPrompt")
		if prompt then prompt.Enabled = true end
	end

	-- close vault door
	TweenService:Create(
		self.VaultInstance.Main,
		TweenInfo.new(3),
		{ CFrame = self.VaultInstance.Closed.CFrame }
	):Play()

	-- cooldown again
	for i = self.Config.Cooldown, 1, -1 do
		self:SetDisplay("Cooldown ending in " .. i)
		task.wait(1)
	end

	self:SetDisplay(string.format("The %s is not being robbed.", self.Config.Name))
	self.Cooldown = false
end

-- player triggered drill placement
function Main:Vault(player : Player)
	if self.ActiveRobbery or self.Cooldown then
		return
	end

	-- check if they actually have a drill tool
	local DrillTool : Tool = player.Character:FindFirstChild("Drill")
	if not DrillTool then
		-- handled externally to avoid confusing new players
		return
	end

	DrillTool:Destroy()

	-- start robbery in parallel so drill animation/timer doesn't block
	task.spawn(function()
		self:Start()
	end)

	player:SetAttribute("BankRobberies", player:GetAttribute("BankRobberies") + 1)
	NotifyRemote:FireClient(player, "Success", "Protect the drill until it's done", 4)

	-- place drill model
	local Drill = script.Drill:Clone()
	Drill.Parent = workspace
	Drill.Base.Sound:Play()

	-- drill timer
	for i = self.Config.DrillDuration, 1, -1 do
		Drill.Screen.Main.SurfaceGui.TIMER.Text = i.. " SECONDS"
		task.wait(1)
	end

	Drill:Destroy()

	-- open vault
	TweenService:Create(
		self.VaultInstance.Main,
		TweenInfo.new(3),
		{ CFrame = self.VaultInstance.Opened.CFrame }
	):Play()
end

-- handles stealing a specific gold bar
function Main:Steal(player : Player, part : Instance)
	if not self.ActiveRobbery then return end

	-- make sure player has duffel bag
	local Duffelbag = player.Character:FindFirstChild("DuffelBag")
	if not Duffelbag then
		Duffelbag = ServerStorage.Assets.DuffelBag:Clone()
		player.Character.Humanoid:AddAccessory(Duffelbag)
	end

	local CurrentlyStolen = Duffelbag:GetAttribute("Stolen")

	-- X2 bag gamepass or perk
	local Limit = player:GetAttribute("X2BAG") and (self.Config.Valuables.Limit * 2) or self.Config.Valuables.Limit

	if CurrentlyStolen >= Limit then
		NotifyRemote:FireClient(player, "Error", "You have too much looted!", 4)
		return
	end

	-- prevents exploiters from spam-triggering the prompt
	if part.Transparency >= 1 then return end

	-- sanity check to make sure the item belongs to this robbery
	if not self.Valuables:IsAncestorOf(part) then return end

	player:SetAttribute("LastRobbed", self.Folder.Name)
	NotifyRemote:FireClient(player, "Success", "You have stolen a gold bar, sell it at the supplier", 4)

	-- update duffel value
	if CurrentlyStolen + 1 >= Limit then
		Duffelbag:SetAttribute("Stolen", Limit)
	else
		Duffelbag:SetAttribute("Stolen", CurrentlyStolen + 1)
	end

	-- play animation
	AnimationController:PlayExisting(player.Character, "Steal")

	-- update counter on the bag
	Duffelbag.Handle.BillboardGui.TextLabel.Text = Duffelbag:GetAttribute("Stolen").."/"..Limit

	-- hide gold bar visually
	part.Transparency = 1
	Remotes.SetWaypoint:FireClient(player, "Supplier")

	local ProximityPrompt = part:FindFirstChildOfClass("ProximityPrompt")
	if not ProximityPrompt or not ProximityPrompt.Enabled then return end

	ProximityPrompt.Enabled = false
end

return Main
