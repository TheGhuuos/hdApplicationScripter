--[[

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
function Main.New(folder : Folder, config : tbl) -- setting up, this script specifically is for a "vault" robbery
	assert(folder, "RobberyClass: folder missing")
	assert(config, "RobberyClass: config missing")
	assert(config.Valuables, "RobberyClass: valuables missing")
	assert(config.Cooldown, "RobberyClass: cooldown missing")
	
	-- Initializing the class/metatable
	local self = setmetatable({}, Main)
	
	-- Variables :: main
	self.Folder = folder
	self.ActiveRobbery = false
	self.Cooldown = true
	
	-- Instances
	self.Valuables = folder.Valuables
	self.VaultInstance = folder.Vault
	
	-- Variables :: misc
	self.Config = config
	self.InVault = {}
	
	-- Setting up zones via ZonePlus
	local Zone = ZonePlus.new(folder.VaultZone)
	Zone.playerEntered:Connect(function(player)
		print("hi")
		if not self.ActiveRobbery then
			self:Kick(player)
			return
		end
		table.insert(
			self.InVault,
			player
		)
	end)
	
	Zone.playerExited:Connect(function(player)
		local Found = table.find(self.InVault, player)
		if not Found then return end
		table.remove(
			self.InVault,
			Found
		)
	end)
	
	self:SetDisplay(string.format("The %s is not being robbed.", self.Config.Name))
	self.VaultInstance.Main.ProximityPrompt.Triggered:Connect(function(player)
		self:Vault(player)
	end)
	
	-- Setting up prompts
	for index, value in self.Valuables:GetChildren() do
		local ProximityPrompt : ProximityPrompt = value:FindFirstChildOfClass("ProximityPrompt")
		if not ProximityPrompt then
			ProximityPrompt = Instance.new("ProximityPrompt")
			ProximityPrompt.HoldDuration = 3
			ProximityPrompt.ActionText = "Steal"
			ProximityPrompt.ObjectText = "Gold bar"
			ProximityPrompt.Parent = value
		end

		ProximityPrompt.Triggered:Connect(function(player)
			self:Steal(player, value)
		end)
	end
	
	for i = self.Config.Cooldown, 1, -1 do
		self:SetDisplay("Cooldown ending in "..i)
		task.wait(1)
	end
	self:SetDisplay(string.format("The %s is not being robbed.", self.Config.Name))
	self.Cooldown = false
	
	return self
end

--[Functions]

function Main:Kick(player : Player)
	player.Character:PivotTo(self.Folder.VaultZone.Attachment.WorldCFrame)
end
function Main:Start()
	if self.ActiveRobbery or self.Cooldown then
		return -- dumb check, ensuring it is "robbable" state
	end
	
	self.ActiveRobbery = true
	NotifyRemote:FireAllClients("Radio", "The bank is being robbed", 15) -- game announcement

	for index, value in self.Folder.Alarms:GetChildren() do
		if not value:IsA("Part") or not value:FindFirstChildOfClass("Sound") then continue end
		value:FindFirstChild("Sound"):Play()
	end

	for i = self.Config.Duration + self.Config.DrillDuration, 1, -1 do
		self:SetDisplay("Robbery ending in "..i)
		task.wait(1)
	end

	self:Reset()
end

function Main:SetDisplay(text : string)
	for index, value in self.Folder.NoticeParts:GetChildren() do
		if not value:IsA("BasePart") then continue end
		value.BillboardGui.TextLabel.Text = text
	end
end
function Main:Reset()
	if not self.ActiveRobbery then
		return
	end

	self.ActiveRobbery = false
	self.Cooldown = true
	
	-- runs the "Kick" function, meaning it teleports everyone inside of the zone outside
	for index, value in self.InVault do
		if not value:IsA("Player") then continue end
		self:Kick(value)
	end

	self.InVault = {}

	for index, value in self.Folder.Alarms:GetChildren() do
		if not value:IsA("Part") or not value:FindFirstChildOfClass("Sound") then continue end
		value:FindFirstChild("Sound"):Stop()
	end

	for index, value in self.Valuables:GetChildren() do
		if not value:IsA("MeshPart") then continue end
		value.Transparency = 0
		local ProximityPrompt = value:FindFirstChildOfClass("ProximityPrompt")
		if not ProximityPrompt then continue end
		ProximityPrompt.Enabled = true
	end

	TweenService:Create(
		self.VaultInstance.Main,
		TweenInfo.new(3),
		{
			CFrame = self.VaultInstance.Closed.CFrame
		}
	):Play()

	for i = self.Config.Cooldown, 1, -1 do
		self:SetDisplay("Cooldown ending in "..i)
		task.wait(1)
	end
	self:SetDisplay(string.format("The %s is not being robbed.", self.Config.Name))

	self.Cooldown = false
end

function Main:Vault(player : Player)
	if self.ActiveRobbery or self.Cooldown then
		return
	end

	local Duffelbag = player.Character:FindFirstChild("Drill")
	if not Duffelbag then
		-- %% auto now to prevent new players from getting confused
		--Remotes.SetWaypoint:FireClient(player, workspace.System.Shops.IllegalDealer.Part)
		--NotifyRemote:FireClient(player, "Error", "You need to buy a duffel bag", 4)
		return
	end
	Duffelbag:Destroy()

	task.spawn(function() self:Start() end) -- this will alert other players of the robbery, i do this before the vault opens to players have time to head to the bank and take over the robbery (pretty fun scenarios happen)

	player:SetAttribute("BankRobberies", player:GetAttribute("BankRobberies") + 1)
	
	NotifyRemote:FireClient(player, "Success", "Protect the drill until it's done", 4)
	
	local Drill = script.Drill:Clone() -- the drill itself
	Drill.Parent = workspace
	Drill.Base.Sound:Play()

	for i = self.Config.DrillDuration, 1, -1 do
		Drill.Screen.Main.SurfaceGui.TIMER.Text = i.. " SECONDS"
		task.wait(1)
	end

	Drill:Destroy()
	TweenService:Create(
		self.VaultInstance.Main,
		TweenInfo.new(3),
		{
			CFrame = self.VaultInstance.Opened.CFrame
		}
	):Play()

end

function Main:Steal(player : Player, part : Instance)
	if not self.ActiveRobbery then
		return
	end

	local Duffelbag = player.Character:FindFirstChild("DuffelBag")
	if not Duffelbag then
		Duffelbag = ServerStorage.Assets.DuffelBag:Clone()
		player.Character.Humanoid:AddAccessory(Duffelbag)
	end

	local CurrentlyStolen = Duffelbag:GetAttribute("Stolen")
	local Limit = player:GetAttribute("X2BAG") and (self.Config.Valuables.Limit * 2) or self.Config.Valuables.Limit
	
	if CurrentlyStolen >= Limit then
		NotifyRemote:FireClient(player, "Error", "You have too much looted!", 4)
		return
	end
	
	if part.Transparency >= 1 then
		return -- some exploits can trigger prompts several times
	end

	if not self.Valuables:IsAncestorOf(part) then
		return
	end

	player:SetAttribute("LastRobbed", self.Folder.Name)
	--part.Parent = Duffelbag
	--NotifyRemote:FireClient(player, "Success", "You have stolen $"..r, 4)
	NotifyRemote:FireClient(player, "Success", "You have stolen a gold bar, sell it at the supplier", 4)

	if CurrentlyStolen + 1 >= Limit then
		Duffelbag:SetAttribute("Stolen", Limit)
	else -- might clamp this check to prevent additional lines mb
		Duffelbag:SetAttribute("Stolen", CurrentlyStolen + 1)
	end
	
	AnimationController:PlayExisting(player.Character, "Steal")
	Duffelbag.Handle.BillboardGui.TextLabel.Text = Duffelbag:GetAttribute("Stolen").."/"..Limit
	part.Transparency = 1 -- hide it
	Remotes.SetWaypoint:FireClient(player, "Supplier")
	
	--Duffelbag.Handle.BillboardGui.TextLabel.Text = string.format("$"..Duffelbag:GetAttribute("Stolen").. " / $10,000")

	local ProximityPrompt = part:FindFirstChild("ProximityPrompt")
	if not ProximityPrompt or not ProximityPrompt.Enabled then return end

	ProximityPrompt.Enabled = false
	--part.Transparency = 1
end

return Main
