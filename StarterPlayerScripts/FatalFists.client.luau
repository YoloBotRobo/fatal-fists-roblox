--!nonstrict
--[[
	Fatal Fists - Sunset Showdown (Roblox version)

	How to use:
	1. Upload the images in the "upload-images" folder to Roblox.
	   (Creator Dashboard -> Creations -> Development Items -> Images -> Upload)
	   17 images: 8 sprites, 8 mirrored sprites ("_flip"), and stage.jpg.
	2. Put each image ID in IMAGE_IDS below (0 = not uploaded yet).
	3. Press Play in Studio. With all IDs at 0, simple colored fighters are shown
	   so you can test the gameplay right away.

	This script is a LocalScript for StarterPlayerScripts.
	It is a 1:1 port of the browser version (public/game/game.js): same moves,
	same numbers, same CPU, same round flow.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

-- ============================================================
-- CONFIG: put your Roblox image IDs here. 0 means "not uploaded".
-- ============================================================
local IMAGE_IDS = {
	stage = 0,

	blaze_idle = 0, blaze_idle_flip = 0,
	blaze_punch = 0, blaze_punch_flip = 0,
	blaze_kick = 0, blaze_kick_flip = 0,
	blaze_special = 0, blaze_special_flip = 0,

	volt_idle = 0, volt_idle_flip = 0,
	volt_punch = 0, volt_punch_flip = 0,
	volt_kick = 0, volt_kick_flip = 0,
	volt_special = 0, volt_special_flip = 0,
}

-- ============================================================
-- Constants (same as the browser version)
-- ============================================================
local W, H = 1280, 720
local GROUND_Y = 652
local STAGE_LEFT, STAGE_RIGHT = 95, 1185

local SPRITE_W, SPRITE_H = 760, 1040
local SPRITE_SCALE = 0.44
local FEET_SRC_Y = 1020

local GRAVITY = 2100
local JUMP_V = 720
local AIR_SPEED = 300
local WALK_F = 260
local WALK_B = 205
local PUSH_DIST = 96
local ROUND_TIME = 60
local WIN_ROUNDS = 2

local ATTACKS = {
	punch = { total = 0.36, activeStart = 0.08, activeEnd = 0.18, range = 158, dmg = 8, kb = 230, lunge = 170, hitstun = 0.22 },
	kick = { total = 0.56, activeStart = 0.16, activeEnd = 0.31, range = 188, dmg = 13, kb = 340, lunge = 100, hitstun = 0.32 },
	airkick = { total = 0.55, activeStart = 0.05, activeEnd = 0.32, range = 172, dmg = 11, kb = 290, lunge = 0, hitstun = 0.26 },
	special = { total = 0.62, spawnAt = 0.24, dmg = 16, kb = 390 },
}

local KEYMAP = {
	p1 = {
		left = Enum.KeyCode.A, right = Enum.KeyCode.D, up = Enum.KeyCode.W, down = Enum.KeyCode.S,
		punch = Enum.KeyCode.F, kick = Enum.KeyCode.G, special = Enum.KeyCode.H,
	},
	p2 = {
		left = Enum.KeyCode.Left, right = Enum.KeyCode.Right, up = Enum.KeyCode.Up, down = Enum.KeyCode.Down,
		punch = Enum.KeyCode.J, kick = Enum.KeyCode.K, special = Enum.KeyCode.L,
	},
}

-- ============================================================
-- Small helpers
-- ============================================================
local function hex(h)
	return Color3.fromRGB(tonumber(h:sub(2, 3), 16), tonumber(h:sub(4, 5), 16), tonumber(h:sub(6, 7), 16))
end

local WHITE = Color3.new(1, 1, 1)
local BLOCK_COLORS = { hex("#bfefff"), WHITE, hex("#7fd4ff") }
local BLOCK_SMALL = { hex("#bfefff"), WHITE }
local HIT_COLORS = { hex("#fff3b0"), hex("#ffb347"), hex("#ff6a2a"), WHITE }
local KO_COLORS = { WHITE, hex("#ffd166"), hex("#ff7043") }

local function asset(id)
	if type(id) == "number" and id > 0 then
		return "rbxassetid://" .. tostring(id)
	end
	return ""
end

-- Create an Instance, set its properties, then parent its children.
local function new(className, props, children)
	local inst = Instance.new(className)
	for key, value in props do
		inst[key] = value
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	return inst
end

local function emptyInput()
	return { left = false, right = false, up = false, down = false, punch = false, kick = false, special = false }
end

local function clearInput(t)
	t.left = false
	t.right = false
	t.up = false
	t.down = false
	t.punch = false
	t.kick = false
	t.special = false
end

-- ============================================================
-- Screen and canvas (1280 x 720 canvas, scaled to fit the window)
-- ============================================================
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
end)
pcall(function()
	UserInputService.MouseIconEnabled = false
end)

local screen = new("ScreenGui", {
	Name = "FatalFists",
	IgnoreGuiInset = true,
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 50,
})
screen.Parent = playerGui

local root = new("Frame", {
	Name = "Canvas",
	BackgroundColor3 = Color3.fromRGB(10, 6, 14),
	BorderSizePixel = 0,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(W, H),
	ClipsDescendants = false,
})
local rootScale = new("UIScale", { Scale = 1 })
rootScale.Parent = root
root.Parent = screen

local function applyScale()
	local camera = workspace.CurrentCamera
	local viewport = camera and camera.ViewportSize or Vector2.new(W, H)
	rootScale.Scale = math.min(viewport.X / W, viewport.Y / H)
end
applyScale()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(applyScale)
end

-- Background (shown when the stage image is not uploaded).
local bg = new("Frame", {
	Name = "Background",
	BackgroundColor3 = Color3.fromRGB(26, 12, 38),
	BorderSizePixel = 0,
	Size = UDim2.fromOffset(W, H),
	ZIndex = 1,
})
new("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, hex("#3a1c56")),
		ColorSequenceKeypoint.new(0.55, hex("#e8693a")),
		ColorSequenceKeypoint.new(0.56, hex("#5a2c16")),
		ColorSequenceKeypoint.new(1, hex("#2a140a")),
	}),
}).Parent = bg
bg.Parent = root

-- Stage image.
local stageImage = new("ImageLabel", {
	Name = "Stage",
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(W, H),
	ScaleType = Enum.ScaleType.Crop,
	Image = asset(IMAGE_IDS.stage),
	ZIndex = 1,
})
stageImage.Parent = root

-- Floor shading.
local floorShade = new("Frame", {
	Name = "FloorShade",
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(0, GROUND_Y - 70),
	Size = UDim2.fromOffset(W, H - (GROUND_Y - 70)),
	ZIndex = 2,
})
new("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.45),
	}),
}).Parent = floorShade
floorShade.Parent = root

-- Fighter shadows.
local function makeShadow()
	local sh = new("Frame", {
		Name = "Shadow",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(150, 34),
		BackgroundTransparency = 0.58,
		ZIndex = 2,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0) }).Parent = sh
	sh.Parent = root
	return sh
end
local shadow1 = makeShadow()
local shadow2 = makeShadow()

-- Fighter visuals: one ImageLabel (sprite) and one fallback box.
local function makeFighterVisual(name, color)
	local img = new("ImageLabel", {
		Name = name .. "_Sprite",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(SPRITE_W * SPRITE_SCALE, SPRITE_H * SPRITE_SCALE),
		Visible = false,
		ZIndex = 3,
	})
	local box = new("Frame", {
		Name = name .. "_Fallback",
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(150, 330),
		ZIndex = 3,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 28) }).Parent = box
	new("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.5, Thickness = 3 }).Parent = box
	img.Parent = root
	box.Parent = root
	return { img = img, box = box, key = nil }
end
local visuals = {
	p1 = makeFighterVisual("Blaze", hex("#ff8a3d")),
	p2 = makeFighterVisual("Volt", hex("#4db8ff")),
}

-- Block shield (rounded outline in front of the fighter).
local function makeShield()
	local shield = new("Frame", {
		Name = "BlockShield",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(36, 200),
		Visible = false,
		ZIndex = 4,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0) }).Parent = shield
	new("UIStroke", { Color = hex("#9fe8ff"), Thickness = 5, Transparency = 0.45 }).Parent = shield
	shield.Parent = root
	return shield
end
local shield1 = makeShield()
local shield2 = makeShield()

-- ============================================================
-- HUD (inside one container so it can be hidden on the title screen)
-- ============================================================
local BAR_W, BAR_H = 470, 26
local BAR_TOP = 34
local BAR_LEFT_X = 52
local BAR_RIGHT_X = W - 52 - BAR_W

local hud = new("Frame", {
	Name = "Hud",
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(W, H),
	ZIndex = 10,
})
hud.Parent = root

local timerLabel = new("TextLabel", {
	Name = "Timer",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromOffset(W / 2, 66),
	Size = UDim2.fromOffset(240, 76),
	Font = Enum.Font.Bangers,
	TextSize = 58,
	Text = "60",
	TextColor3 = hex("#fff4d6"),
	ZIndex = 2,
})
new("UIStroke", { Color = Color3.fromRGB(20, 10, 8), Thickness = 5, Transparency = 0.25 }).Parent = timerLabel
timerLabel.Parent = hud

local roundLabel = new("TextLabel", {
	Name = "Round",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromOffset(W / 2, 110),
	Size = UDim2.fromOffset(240, 22),
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	Text = "ROUND 1",
	TextColor3 = hex("#ffebc8"),
	TextTransparency = 0.2,
	ZIndex = 2,
})
new("UIStroke", { Color = Color3.fromRGB(20, 10, 8), Thickness = 2, Transparency = 0.4 }).Parent = roundLabel
roundLabel.Parent = hud

local function buildBar(fighter, x, isLeft)
	local frame = new("Frame", {
		Name = "Bar_" .. fighter.id,
		BackgroundColor3 = Color3.fromRGB(8, 6, 12),
		BackgroundTransparency = 0.28,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(x - 4, BAR_TOP - 4),
		Size = UDim2.fromOffset(BAR_W + 8, BAR_H + 8),
		ZIndex = 2,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 9) }).Parent = frame
	new("UIStroke", { Color = Color3.fromRGB(255, 220, 170), Transparency = 0.5, Thickness = 2 }).Parent = frame

	local track = new("Frame", {
		Name = "Track",
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.92,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.fromOffset(BAR_W, BAR_H),
		ZIndex = 2,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 5) }).Parent = track
	track.Parent = frame

	local fill = new("Frame", {
		Name = "Fill",
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		AnchorPoint = isLeft and Vector2.new(0, 0) or Vector2.new(1, 0),
		Position = isLeft and UDim2.fromOffset(4, 4) or UDim2.fromOffset(4 + BAR_W, 4),
		Size = UDim2.fromOffset(BAR_W, BAR_H),
		ZIndex = 3,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 5) }).Parent = fill
	new("UIGradient", {
		Color = ColorSequence.new(fighter.colors.bar[1], fighter.colors.bar[2]),
	}).Parent = fill

	local gloss = new("Frame", {
		Name = "Gloss",
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		AnchorPoint = isLeft and Vector2.new(0, 0) or Vector2.new(1, 0),
		Position = isLeft and UDim2.fromOffset(2, 2) or UDim2.new(1, -2, 0, 2),
		Size = UDim2.new(1, -4, 0, BAR_H * 0.35),
		ZIndex = 4,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 3) }).Parent = gloss
	gloss.Parent = fill
	fill.Parent = frame
	frame.Parent = hud

	local nameLabel = new("TextLabel", {
		Name = "Name",
		BackgroundTransparency = 1,
		Font = Enum.Font.Bangers,
		TextSize = 30,
		Text = fighter.name:upper(),
		TextColor3 = fighter.colors.name,
		TextXAlignment = isLeft and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right,
		AnchorPoint = isLeft and Vector2.new(0, 0) or Vector2.new(1, 0),
		Position = isLeft and UDim2.fromOffset(x + 2, BAR_TOP + BAR_H + 6) or UDim2.fromOffset(x + BAR_W - 2, BAR_TOP + BAR_H + 6),
		Size = UDim2.fromOffset(260, 36),
		ZIndex = 2,
	})
	new("UIStroke", { Color = Color3.fromRGB(10, 6, 8), Thickness = 2, Transparency = 0.2 }).Parent = nameLabel
	nameLabel.Parent = hud

	local pips = {}
	for i = 1, WIN_ROUNDS do
		local px = isLeft and (x + BAR_W - 18 - (i - 1) * 26) or (x + 18 + (i - 1) * 26)
		local py = BAR_TOP + BAR_H + 24
		local pip = new("Frame", {
			Name = "Pip" .. i,
			BackgroundColor3 = hex("#ffd166"),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(px, py),
			Size = UDim2.fromOffset(14, 14),
			Rotation = 45,
			ZIndex = 2,
		})
		new("UIStroke", { Color = WHITE, Transparency = 0.25, Thickness = 2 }).Parent = pip
		pip.Parent = hud
		pips[i] = pip
	end

	return { fill = fill, pips = pips }
end

-- ============================================================
-- Forward declarations (functions used before their definition)
-- ============================================================
local p1, p2
local spawnProjectile, onKnockout
local clearProjectiles, addParticle, spawnParticles, updateParticles
local separateFighters, resolveMelee, resolveProjectiles, resolveHit
local cpuInput, playerInput, handleMenuKey
local announce, startRound, startMatch, finishRound, onTimeUp, showResult, toMenu

-- ============================================================
-- Input state
-- ============================================================
local pressed = {}
local justPressed = {}

local function isDown(key)
	return pressed[key] == true
end

function playerInput(map)
	return {
		left = isDown(map.left),
		right = isDown(map.right),
		up = justPressed[map.up] == true,
		down = isDown(map.down),
		punch = justPressed[map.punch] == true,
		kick = justPressed[map.kick] == true,
		special = justPressed[map.special] == true,
	}
end

-- ============================================================
-- Fighters
-- ============================================================
local Fighter = {}
Fighter.__index = Fighter

local function newFighter(id, name, colors)
	local self = setmetatable({}, Fighter)
	self.id = id
	self.name = name
	self.colors = colors
	self.roundsWon = 0
	self.lastInput = emptyInput()
	self:resetRound(0, 1)
	return self
end

function Fighter:resetRound(x, facing)
	self.x = x
	self.y = 0
	self.vx = 0
	self.vy = 0
	self.facing = facing
	self.hp = 100
	self.state = "idle"
	self.timer = 0
	self.attack = nil
	self.hasHit = false
	self.fired = false
	self.invuln = 0
	self.hitFlash = 0
	self.blockFlash = 0
	self.blocking = false
	self.hasAirAttack = false
	self.koProgress = 0
	self.lastInput = emptyInput()
end

function Fighter:grounded()
	return self.y <= 0.001
end

function Fighter:busy()
	local s = self.state
	return s == "punch" or s == "kick" or s == "airkick" or s == "special" or s == "hit" or s == "ko"
end

function Fighter:startAttack(kind)
	self.state = kind
	self.attack = ATTACKS[kind]
	self.timer = self.attack.total
	self.hasHit = false
	self.fired = false
	self.blocking = false
	if self.attack.lunge and self.attack.lunge > 0 then
		self.vx = self.facing * self.attack.lunge
	else
		self.vx = 0
	end
end

local function emptyInputCopy(input)
	local copy = emptyInput()
	for key, value in input do
		copy[key] = value
	end
	return copy
end

function Fighter:update(dt, input, opp)
	self.invuln = math.max(0, self.invuln - dt)
	self.hitFlash = math.max(0, self.hitFlash - dt)
	self.blockFlash = math.max(0, self.blockFlash - dt)
	self.lastInput = emptyInputCopy(input)

	if self.state == "ko" then
		self.koProgress = math.min(1, self.koProgress + dt / 0.45)
		self.x += self.vx * dt
		self.vx *= 0.02 ^ dt
		if self.y > 0 or self.vy > 0 then
			self.y += self.vy * dt
			self.vy -= GRAVITY * dt
			if self.y <= 0 then
				self.y = 0
				self.vy = 0
			end
		end
		self.x = math.clamp(self.x, STAGE_LEFT, STAGE_RIGHT)
		return
	end

	local grounded = self:grounded()

	-- Air movement and landing.
	if not grounded then
		self.y += self.vy * dt
		self.vy -= GRAVITY * dt
		self.x += self.vx * dt
		self.x = math.clamp(self.x, STAGE_LEFT, STAGE_RIGHT)
		if self.y <= 0 and self.vy <= 0 then
			self.y = 0
			self.vy = 0
			self.vx = 0
			if self.state == "jump" or self.state == "kick" or self.state == "airkick" then
				self.state = "idle"
				self.timer = 0
				self.attack = nil
			end
		end
		grounded = self:grounded()
	end

	if self.state == "hit" then
		self.timer -= dt
		self.x += self.vx * dt
		self.vx *= 0.015 ^ dt
		self.x = math.clamp(self.x, STAGE_LEFT, STAGE_RIGHT)
		if self.timer <= 0 then
			self.state = "idle"
		end
		return
	end

	local s = self.state
	if s == "punch" or s == "kick" or s == "airkick" or s == "special" then
		self.timer -= dt
		self.x += self.vx * dt
		self.vx *= 0.002 ^ dt
		self.x = math.clamp(self.x, STAGE_LEFT, STAGE_RIGHT)

		if self.state == "special" and not self.fired then
			local elapsed = self.attack.total - self.timer
			if elapsed >= self.attack.spawnAt then
				self.fired = true
				spawnProjectile(self)
			end
		end
		if self.timer <= 0 then
			if not self:grounded() then
				self.state = "jump"
			else
				self.state = "idle"
			end
			self.timer = 0
			self.attack = nil
			self.vx = 0
		end
		return
	end

	if not grounded then
		-- Air attacks.
		if input.kick and not self.hasAirAttack then
			self.hasAirAttack = true
			self:startAttack("airkick")
		end
		return
	end

	-- Grounded and free to act.
	self.facing = (opp.x >= self.x) and 1 or -1
	local moveDir = (input.right and 1 or 0) - (input.left and 1 or 0)
	local awayHeld = moveDir ~= 0 and moveDir ~= self.facing
	self.blocking = awayHeld and grounded

	if input.up then
		self.vy = JUMP_V
		self.vx = moveDir * AIR_SPEED
		self.y = 0.01
		self.state = "jump"
		self.timer = 0
		self.blocking = false
		self.hasAirAttack = false
		return
	end

	if input.punch then
		self:startAttack("punch")
		return
	end
	if input.kick then
		self:startAttack("kick")
		return
	end
	if input.special then
		self:startAttack("special")
		return
	end

	if input.down then
		self.state = "crouch"
		return
	end

	if moveDir ~= 0 then
		local toward = moveDir == self.facing
		self.state = toward and "walk" or "block"
		self.x += moveDir * (toward and WALK_F or WALK_B) * dt
		self.x = math.clamp(self.x, STAGE_LEFT, STAGE_RIGHT)
	else
		self.state = awayHeld and "block" or "idle"
		self.blocking = false
	end
end

function Fighter:takeHit(dmg, dir, kb, hitstun)
	if self.state == "ko" or self.invuln > 0 then
		return "none"
	end
	self.invuln = 0.1
	local blocked = self.blocking and self:grounded()
	if blocked then
		self.x = math.clamp(self.x + dir * 20, STAGE_LEFT, STAGE_RIGHT)
		self.blockFlash = 0.18
		return "block"
	end
	self.hp = math.max(0, self.hp - dmg)
	self.hitFlash = 0.14
	self.vx = dir * kb
	if self.hp <= 0 then
		self.state = "ko"
		self.koProgress = 0
		self.timer = 0
		self.attack = nil
		self.vy = 480
		if self.y <= 0 then
			self.y = 0.01
		end
		return "ko"
	end
	self.state = "hit"
	self.timer = hitstun
	self.attack = nil
	return "hit"
end

-- ============================================================
-- Game state
-- ============================================================
local P1_START_X = 430
local TITLE_P1_X, TITLE_P2_X = 330, 950

local game = {
	phase = "title", -- title | intro | fight | roundOver | matchOver
	mode = "cpu",
	round = 1,
	timer = ROUND_TIME,
	introTimer = 0,
	roundOverTimer = 0,
	matchWinner = nil,
	pendingWinner = nil,
	koLoser = nil,
	fightCalled = false,
	announce = { text = "", sub = "", timer = 0, total = 0, style = "plain" },
	shake = 0,
	projectiles = {},
	particles = {},
	time = 0,
	cpu = { decisionTimer = 0, action = "idle", actionTimer = 0, specialCooldown = 0 },
}

p1 = newFighter("p1", "Blaze", {
	bar = { hex("#ffe36e"), hex("#ff8a3d") },
	name = hex("#ffcf7a"),
	body = hex("#ff8a3d"),
	projectile = { hex("#fff1a8"), hex("#ff8a2a"), hex("#c62f0a") },
})
p2 = newFighter("p2", "Volt", {
	bar = { hex("#8fe8ff"), hex("#3a7bff") },
	name = hex("#9be3ff"),
	body = hex("#4db8ff"),
	projectile = { hex("#e6fbff"), hex("#38b6ff"), hex("#1e4bd8") },
})

local bar1 = buildBar(p1, BAR_LEFT_X, true)
local bar2 = buildBar(p2, BAR_RIGHT_X, false)

-- ============================================================
-- Announcement (ROUND 1 / FIGHT! / K.O. / TIME UP)
-- ============================================================
local announceFrame = new("Frame", {
	Name = "Announce",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromOffset(W / 2, 330),
	Size = UDim2.fromOffset(1000, 190),
	Visible = false,
	ZIndex = 12,
})
local announceScale = new("UIScale", { Scale = 1 })
announceScale.Parent = announceFrame
local announceLabel = new("TextLabel", {
	Name = "Text",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Font = Enum.Font.Bangers,
	TextScaled = true,
	Text = "",
	TextColor3 = hex("#ffd9a0"),
	ZIndex = 2,
})
local announceStroke = new("UIStroke", {
	Color = Color3.fromRGB(20, 8, 4),
	Thickness = 8,
	LineJoinMode = Enum.LineJoinMode.Round,
	Transparency = 0.08,
})
announceStroke.Parent = announceLabel
announceLabel.Parent = announceFrame
announceFrame.Parent = root

-- ============================================================
-- Menu and result overlays
-- ============================================================
local function makeLabel(text, props)
	local label = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = text,
		TextColor3 = hex("#e9dcc8"),
		Size = UDim2.fromOffset(W, 26),
		ZIndex = 2,
	})
	for key, value in props or {} do
		label[key] = value
	end
	return label
end

local function makeButton(text, x, y, width, primary)
	local btn = new("TextButton", {
		Name = "Button",
		BackgroundColor3 = primary and hex("#ff8a3d") or Color3.fromRGB(32, 18, 26),
		AutoButtonColor = true,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, 64),
		Font = Enum.Font.GothamBlack,
		TextSize = 22,
		TextColor3 = primary and Color3.fromRGB(255, 250, 235) or hex("#ffe9c8"),
		Text = text,
		ZIndex = 2,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 12) }).Parent = btn
	new("UIStroke", {
		Color = primary and hex("#ffe36e") or Color3.fromRGB(255, 200, 140),
		Transparency = primary and 0.15 or 0.5,
		Thickness = 2,
	}).Parent = btn
	return btn
end

-- Title menu.
local menuFrame = new("Frame", {
	Name = "Menu",
	BackgroundColor3 = Color3.fromRGB(10, 4, 8),
	BackgroundTransparency = 0.32,
	BorderSizePixel = 0,
	Size = UDim2.fromOffset(W, H),
	ZIndex = 20,
})
menuFrame.Parent = root

makeLabel("ARCADE FIGHTER", {
	Position = UDim2.fromOffset(0, 62),
	Size = UDim2.fromOffset(W, 24),
	TextSize = 16,
	TextColor3 = hex("#ffd9a0"),
	TextTransparency = 0.1,
	ZIndex = 2,
}).Parent = menuFrame

local menuTitle = makeLabel("FATAL FISTS", {
	Position = UDim2.fromOffset(0, 86),
	Size = UDim2.fromOffset(W, 112),
	Font = Enum.Font.Bangers,
	TextSize = 100,
	TextColor3 = hex("#ffe9b0"),
	ZIndex = 2,
})
new("UIStroke", { Color = Color3.fromRGB(24, 8, 4), Thickness = 6, Transparency = 0.1 }).Parent = menuTitle
menuTitle.Parent = menuFrame

makeLabel("SUNSET SHOWDOWN", {
	Position = UDim2.fromOffset(0, 198),
	Size = UDim2.fromOffset(W, 36),
	Font = Enum.Font.Bangers,
	TextSize = 32,
	TextColor3 = hex("#ffb347"),
	ZIndex = 2,
}).Parent = menuFrame

local btnCpu = makeButton("1 PLAYER  |  vs CPU", 385, 252, 250, true)
btnCpu.Parent = menuFrame
local btn2p = makeButton("2 PLAYERS  |  LOCAL", 645, 252, 250, false)
btn2p.Parent = menuFrame

local function controlsBlock(centerX, title, line1, line2)
	makeLabel(title, {
		Position = UDim2.fromOffset(centerX - 200, 344),
		Size = UDim2.fromOffset(400, 24),
		TextSize = 17,
		TextColor3 = hex("#ffcf7a"),
		ZIndex = 2,
	}).Parent = menuFrame
	makeLabel(line1, {
		Position = UDim2.fromOffset(centerX - 200, 372),
		Size = UDim2.fromOffset(400, 22),
		TextSize = 15,
		ZIndex = 2,
	}).Parent = menuFrame
	makeLabel(line2, {
		Position = UDim2.fromOffset(centerX - 200, 396),
		Size = UDim2.fromOffset(400, 22),
		TextSize = 15,
		ZIndex = 2,
	}).Parent = menuFrame
end

controlsBlock(460, "PLAYER 1  -  BLAZE", "A / D  move   |   W  jump   |   S  crouch", "F  punch   |   G  kick   |   H  fireball")
controlsBlock(820, "PLAYER 2  -  VOLT", "LEFT / RIGHT  move   |   UP  jump   |   DOWN  crouch", "J  punch   |   K  kick   |   L  lightning")

makeLabel("Hold BACK (away from your rival) to block.  Jump + Kick = air kick.  First to 2 rounds wins.", {
	Position = UDim2.fromOffset(0, 444),
	Size = UDim2.fromOffset(W, 24),
	TextSize = 15,
	TextColor3 = hex("#d9cdb8"),
	TextTransparency = 0.1,
	ZIndex = 2,
}).Parent = menuFrame

-- Result overlay.
local resultFrame = new("Frame", {
	Name = "Result",
	BackgroundColor3 = Color3.fromRGB(8, 3, 6),
	BackgroundTransparency = 0.42,
	BorderSizePixel = 0,
	Size = UDim2.fromOffset(W, H),
	Visible = false,
	ZIndex = 21,
})
resultFrame.Parent = root

makeLabel("K.O.", {
	Position = UDim2.fromOffset(0, 214),
	Size = UDim2.fromOffset(W, 28),
	TextSize = 20,
	TextColor3 = hex("#ffd9a0"),
	ZIndex = 2,
}).Parent = resultFrame

local resultTitle = makeLabel("YOU WIN!", {
	Position = UDim2.fromOffset(0, 244),
	Size = UDim2.fromOffset(W, 114),
	Font = Enum.Font.Bangers,
	TextSize = 92,
	TextColor3 = hex("#ffe9b0"),
	ZIndex = 2,
})
new("UIStroke", { Color = Color3.fromRGB(24, 8, 4), Thickness = 6, Transparency = 0.1 }).Parent = resultTitle
resultTitle.Parent = resultFrame

local resultSub = makeLabel("2 - 0", {
	Position = UDim2.fromOffset(0, 364),
	Size = UDim2.fromOffset(W, 60),
	Font = Enum.Font.Bangers,
	TextSize = 48,
	TextColor3 = hex("#ffb347"),
	ZIndex = 2,
})
