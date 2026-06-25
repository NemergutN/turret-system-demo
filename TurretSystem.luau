-- Discord: primerrz, Roblox: @PrimeRRZ

--[[
	This script handles the turret system. It includes classes for 
	both a projectile that shoots out of the turret, and a class for
	a turret. The main loop utilizes the update functions for each of
	the active objects to update their state at each step. The turret 
	cooldowns and projectile lifetimes are stored in the activeTurrets 
	and activeProjectiles tables respectively, to prevent creating a 
	separate structure for keeping track of which turrets and projectiles
	we have active within the game.
]]

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local turretModel = ReplicatedStorage.Turret
local projectileModel1 = ReplicatedStorage.Projectile1
local projectileModel2 = ReplicatedStorage.Projectile2
local turretSound1 = SoundService.Turret1
local turretSound2 = SoundService.Turret2
local activateSound = SoundService.Activate
local deactivateSound = SoundService.Deactivate

local COOLDOWN_TIME = 2
local TURN_SPEED = 6
local PROJECTILE_LIFETIME = 5
local PROJECTILE_BASE_SPEED = 100
local MAX_DISTANCE = 100

local activeTurrets = {}
local activeProjectiles ={}

--[[
	Plays a sound from a given part, destroying it once the sound is done playing.
]]
local function playSound(sound : Sound, playFrom : BasePart)
	local clone = sound:Clone()
	clone.Parent = playFrom
	clone:Play()
	clone.Ended:Connect(function()
		clone:Destroy()
	end)
end

local Projectile = {}
Projectile.__index = Projectile

--[[
	Instantiates a new projectile object, using the spawn position of the firedPart 
	to determine which direction it should go in. Creates Raycast parameters for when
	raycasting is used.
]]
function Projectile.new(projectile : BasePart, spawnPos : CFrame, firedFrom : Model, speed : number)
	local self = setmetatable({}, Projectile)
	local clone = projectile:Clone()
	self.Projectile = clone
	self.Direction = spawnPos.LookVector
	self.Speed = speed

	self.RayParams = RaycastParams.new()
	self.RayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.RayParams.FilterDescendantsInstances = { firedFrom }

	clone.Parent = workspace
	clone.CFrame = spawnPos
	return self
end

--[[
	Destroys the projectile part and ensures it is not updated anymore. 
]]
function Projectile:Destroy()
	self.Projectile:Destroy()
	activeProjectiles[self] = nil
end

--[[
	Updates the projectiles position at each timestep based on its direction and speed.
	Also checks for collisions with other models and destroys the projectile if it hits one,
	making the humanoid take one damage if it hits a character. Utilizes raycasting to 
	precisely determine if the projectile hits an object. 
]]
function Projectile:update(dt)
	local updateStep = self.Direction * self.Speed * dt
	local ray = workspace:Raycast(self.Projectile.Position, updateStep, self.RayParams)

	if ray then
		local model = ray.Instance:FindFirstAncestorOfClass("Model")
		if not model then
			self:Destroy()
			return
		end
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:TakeDamage(1)
		end
		self:Destroy()
		return
	end

	self.Projectile.Position = self.Projectile.Position + updateStep
	activeProjectiles[self] = activeProjectiles[self] + dt
end

local Turret = {}
Turret.__index = Turret

--[[
	Instantiates a new Turret object, ensuring all necessary parts are
	included and that the model is properly placed in the workspace. Sets
	up variables to keep track of the current state of the turret.
]]
function Turret.new(model: Model, cframe : CFrame, projectileModel : Model,
	projectileSpeed : number, firingSound: Sound)
	local self = setmetatable({}, Turret)
	local clone = model:Clone()
	local head = clone:FindFirstChild("Head")
	assert(head, "Turret model does not have a Head part!")
	assert(head.PrimaryPart , "Turret model does not have a PrimaryPart!")
	local firePart = head:FindFirstChild("FirePart")
	assert(firePart,"Turret model does not have a Fire part!")
	local attachment = firePart:FindFirstChild("Attachment")
	assert(attachment, "Turret model does not have an attatchment!")
	local fireParticles = attachment:FindFirstChild("FireParticles")
	local smokeParticles = attachment:FindFirstChild("SmokeParticles")
	assert(smokeParticles and fireParticles, "Turret model is missing particles!")

	self.FireParticles = fireParticles
	self.SmokeParticles = smokeParticles

	self.FiringSound = firingSound
	self.Model = clone
	self.Head = head
	self.FirePart = firePart
	self.Target = nil
	self.ProjectileModel = projectileModel
	self.ProjectileSpeed = projectileSpeed
	self.CooldownTime = COOLDOWN_TIME

	self.RayParams = RaycastParams.new()
	self.RayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.RayParams.FilterDescendantsInstances = { clone }

	clone.Parent = workspace
	self.Model:PivotTo(cframe)
	return self
end

--[[
	Starts updates for this turret and plays the activate sound.
]]
function Turret:Activate()
	playSound(activateSound, self.FirePart)
	activeTurrets[self] = 0
end

--[[
	Stops turret from updating and plays deactivate sound.
]]
function Turret:Deactivate()
	playSound(deactivateSound, self.FirePart)
	activeTurrets[self] = nil
end

--[[
	Updates the CFrame angle of the turret to 
	move towards the target.
]] 
function Turret:update(dt)
	if not self.Target then return end
	local char = self.Target.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local look = CFrame.lookAt(self.Head.PrimaryPart.Position, hrp.Position)
	local alpha = math.min(TURN_SPEED * dt, 1)
	self.Head:PivotTo(self.Head:GetPivot():Lerp(look, alpha))
end

--[[ 
	Finds the closest player within MAX_DISTANCE range,
	to the turret and set it as the target.
]]
function Turret:findNewTarget()
	local minDist = MAX_DISTANCE
	local closestPlayer = nil
	for _, player in Players:GetPlayers() do
		local char = player.Character
		if not char then continue end
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if not hrp then continue end
		local distance = (self.Head.PrimaryPart.Position - hrp.Position).Magnitude
		if distance < minDist then
			minDist = distance
			closestPlayer = player
		end
	end
	self.Target = closestPlayer
end

--[[ 
	Checks if a turret is aimed at the target, ensuring that the look 
	vector and target direction are similar by calculating the dot product.
	If that value is adequate, it also makes sure that the projectile path 
	is not obstructed by any obstacles using raycasting.
]]
function Turret:isAimedAtTarget()
	if not self.Target then return false end
	local char = self.Target.Character
	if not char then return false end
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end
	local toTarget = (hrp.Position - self.FirePart.Position).Unit

	if self.FirePart.CFrame.LookVector:Dot(toTarget) < 0.95 then
		return false
	end

	local ray = workspace:Raycast(self.FirePart.Position, self.FirePart.CFrame.LookVector * 1000, self.RayParams)
	if ray then
		if not ray.Instance:IsDescendantOf(self.Target.Character) then
			return false
		end
	end

	return true
end

--[[
	Activates the VFX particles within the
	turret model once fired. Also plays the 
	firing sound effect.
]]
function Turret:PlayFiringFX()
	playSound(self.FiringSound, self.FirePart)
	self.FireParticles.Enabled = true
	self.SmokeParticles.Enabled = true
	self.FireParticles:Emit(50)
	self.SmokeParticles:Emit(50)
	task.delay(0.1, function()
		self.FireParticles.Enabled = false
		self.SmokeParticles.Enabled = false
	end)
end

--[[
	Creates and properly initializes a projectile from 
	the turret's FirePart in the direction it is facing,
	also playing the effects of the firing.
]]
function Turret:fire()
	if not self.Target then return end
	local projectile = Projectile.new(self.ProjectileModel,
		self.FirePart.CFrame, self.Model, self.ProjectileSpeed)
	activeProjectiles[projectile] = 0
	self:PlayFiringFX()
end

--[[
	Main loop that updates all activated turrets and projectiles,
	first checking to see if we have a valid target, initializing/
	reinitializing one if needed, then checking to see if we are
	properly aimed at our target and firing if possible. At each timestep,
	the rotation of the turret is updated to match the direction to the target.
	Updated the projectiles or destroy them if they have been in air for too long.
]]
local function turretLoop(dt)
	for turret : typeof(Turret), cooldown : number in pairs(activeTurrets) do
		if turret.Target then
			local char = turret.Target.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if not hrp or (hrp.Position - turret.Head.PrimaryPart.Position).Magnitude > MAX_DISTANCE then
				turret.Target = nil
			end
		end
		
		if not turret.Target then
			turret:findNewTarget()
		elseif cooldown > turret.CooldownTime and turret:isAimedAtTarget() then
			turret:fire()
			cooldown = 0
		end
		turret:update(dt)
		activeTurrets[turret] = cooldown + dt
	end

	for projectile, timeInAir in activeProjectiles do
		if timeInAir > PROJECTILE_LIFETIME then
			projectile:Destroy()
		else
			projectile:update(dt)
		end
	end
end

--[[
	Created 4 new turrets with different properties and runs 
	a loop to activate and deactivate them every 10 seconds.
	Also runs the main update loop for the turrets and projectile.
]]
local function main()
	local turret1 = Turret.new(turretModel, CFrame.new(0,3, 20), projectileModel1, PROJECTILE_BASE_SPEED, turretSound1)
	local turret2 = Turret.new(turretModel, CFrame.new(0,3, -20), projectileModel2, PROJECTILE_BASE_SPEED * 2, turretSound2)
	local turret3 = Turret.new(turretModel, CFrame.new(20,3, 0), projectileModel1, PROJECTILE_BASE_SPEED, turretSound1)
	local turret4 = Turret.new(turretModel, CFrame.new(-20,3, -20), projectileModel2, PROJECTILE_BASE_SPEED * 2, turretSound2)
	local turrets = {turret1, turret2, turret3, turret4}
	task.spawn(function()
		local active = false
		while task.wait(10) do
			if active then
				for _, turret in turrets do
					turret:Deactivate()
				end
			else
				for _, turret in turrets do
					turret:Activate()
				end
			end
			active = not active
		end
	end)
	RunService.Heartbeat:Connect(turretLoop)
	
end

main()
