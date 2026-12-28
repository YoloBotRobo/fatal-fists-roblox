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
resultSub.Parent = resultFrame

local btnRematch = makeButton("REMATCH  |  ENTER", 394, 452, 236, true)
btnRematch.Parent = resultFrame
local btnMenu = makeButton("MAIN MENU  |  ESC", 642, 452, 240, false)
btnMenu.Parent = resultFrame

-- ============================================================
-- Particles and projectiles
-- ============================================================
local MAX_PARTICLES = 160

function addParticle(x, y, vx, vy, life, maxLife, size, color)
	if #game.particles >= MAX_PARTICLES then
		return
	end
	local ui = new("Frame", {
		Name = "Particle",
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 0,
		ZIndex = 6,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0) }).Parent = ui
	ui.Parent = root
	table.insert(game.particles, {
		x = x, y = y, vx = vx, vy = vy,
		life = life, maxLife = maxLife, size = size,
		ui = ui,
	})
end

function spawnParticles(x, y, count, colors, speed, life, size)
	speed = speed or 320
	life = life or 0.35
	size = size or 5
	for _ = 1, count do
		local angle = math.random() * math.pi * 2
		local v = speed * (0.35 + math.random() * 0.85)
		local maxLife = life
		local pLife = life * (0.6 + math.random() * 0.8)
		local pSize = size * (0.6 + math.random() * 0.8)
		local color = colors[math.random(#colors)]
		addParticle(x, y, math.cos(angle) * v, math.sin(angle) * v - 60, pLife, maxLife, pSize, color)
	end
end

function updateParticles(dt)
	for i = #game.particles, 1, -1 do
		local p = game.particles[i]
		p.life -= dt
		if p.life <= 0 then
			p.ui:Destroy()
			table.remove(game.particles, i)
		else
			p.x += p.vx * dt
			p.y += p.vy * dt
			p.vy += 700 * dt
			p.vx *= 0.2 ^ dt
			local a = math.max(0, p.life / p.maxLife)
			local visualSize = p.size * (0.4 + a * 0.8)
			p.ui.Size = UDim2.fromOffset(visualSize, visualSize)
			p.ui.Position = UDim2.fromOffset(p.x, p.y)
			p.ui.BackgroundTransparency = 1 - math.min(1, a * 1.3)
		end
	end
end

function clearParticles()
	for _, p in game.particles do
		p.ui:Destroy()
	end
	table.clear(game.particles)
end

function clearProjectiles()
	for _, p in game.projectiles do
		if p.ui then
			p.ui:Destroy()
		end
	end
	table.clear(game.projectiles)
end

function spawnProjectile(owner)
	local colors = owner.colors.projectile
	local glow = new("Frame", {
		Name = "Glow",
		BackgroundColor3 = colors[2],
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0) }).Parent = glow

	local core = new("Frame", {
		Name = "Core",
		BackgroundColor3 = colors[1],
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.3, 0.3),
		ZIndex = 6,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0) }).Parent = core
	core.Parent = glow

	local container = new("Frame", {
		Name = "Projectile",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(owner.x + owner.facing * 74, GROUND_Y - 245),
		Size = UDim2.fromOffset(143, 143),
		ZIndex = 5,
	})
	glow.Parent = container
	container.Parent = root

	table.insert(game.projectiles, {
		owner = owner,
		x = owner.x + owner.facing * 74,
		height = 245,
		vx = owner.facing * 640,
		dir = owner.facing,
		radius = 34,
		trail = 0,
		dead = false,
		ui = container,
	})
	spawnParticles(owner.x + owner.facing * 70, GROUND_Y - 250, 10, colors, 180, 0.3, 5)
end

-- ============================================================
-- Hits
-- ============================================================
local function hitPosition(target, attacker)
	return target.x - attacker.facing * 26, GROUND_Y - 210 - target.y
end

function resolveHit(attacker, target, dmg, kb, hitstun, strong)
	local result = target:takeHit(dmg, attacker.facing, kb, hitstun)
	local posX, posY = hitPosition(target, attacker)
	if result == "block" then
		spawnParticles(posX + attacker.facing * 18, posY, 8, BLOCK_SMALL, 220, 0.22, 4)
		game.shake = math.max(game.shake, 0.06)
	elseif result == "hit" or result == "ko" then
		spawnParticles(posX, posY, strong and 18 or 11, HIT_COLORS, strong and 440 or 320, 0.34, strong and 6 or 5)
		game.shake = math.max(game.shake, strong and 0.18 or 0.1)
		if result == "ko" then
			game.shake = 0.32
			spawnParticles(posX, posY, 26, KO_COLORS, 500, 0.5, 7)
			onKnockout(target)
		end
	end
	return result
end

function resolveMelee()
	local pairsToCheck = { { p1, p2 }, { p2, p1 } }
	for _, pair in pairsToCheck do
		local attacker, target = pair[1], pair[2]
		local atk = attacker.attack
		local s = attacker.state
		local inActive = s == "punch" or s == "kick" or s == "airkick"
		if atk and inActive and not attacker.hasHit then
			local elapsed = atk.total - attacker.timer
			if elapsed >= atk.activeStart and elapsed <= atk.activeEnd and target.state ~= "ko" then
				local dx = (target.x - attacker.x) * attacker.facing
				local verticalOk = math.abs(target.y - attacker.y) < (attacker.state == "airkick" and 230 or 195)
				if dx >= -14 and dx <= atk.range and verticalOk then
					attacker.hasHit = true
					resolveHit(attacker, target, atk.dmg, atk.kb, atk.hitstun, atk.dmg >= 11)
				end
			end
		end
	end
end

function resolveProjectiles(dt)
	for _, p in game.projectiles do
		p.x += p.vx * dt
		p.trail += dt
		if p.trail >= 0.035 then
			p.trail = 0
			local colors = p.owner.colors.projectile
			addParticle(
				p.x - p.dir * 22,
				GROUND_Y - p.height + (math.random() - 0.5) * 20,
				-p.dir * 70,
				(math.random() - 0.5) * 60,
				0.22, 0.22,
				7 + math.random() * 5,
				colors[math.random(#colors)]
			)
		end
	end

	-- Projectile vs projectile.
	for i = 1, #game.projectiles do
		for j = i + 1, #game.projectiles do
			local a = game.projectiles[i]
			local b = game.projectiles[j]
			if a and b and a.owner ~= b.owner and not a.dead and not b.dead then
				if math.abs(a.x - b.x) < a.radius + b.radius + 10 then
					local cx = (a.x + b.x) / 2
					local ac = a.owner.colors.projectile
					local bc = b.owner.colors.projectile
					spawnParticles(cx, GROUND_Y - a.height, 22, { ac[1], ac[2], ac[3], bc[1], bc[2], bc[3] }, 420, 0.4, 6)
					game.shake = math.max(game.shake, 0.12)
					a.dead = true
					b.dead = true
				end
			end
		end
	end

	for _, p in table.clone(game.projectiles) do
		if not p.dead then
			local target = (p.owner == p1) and p2 or p1
			if target.state ~= "ko" and math.abs(target.x - p.x) < p.radius + 28 and target.y < 185 then
				local result = target:takeHit(16, p.dir, 390, 0.34)
				p.dead = true
				local hx = target.x - p.dir * 20
				local hy = GROUND_Y - p.height
				if result == "block" then
					spawnParticles(hx, hy, 14, BLOCK_SMALL, 280, 0.3, 5)
					game.shake = math.max(game.shake, 0.08)
				elseif result == "hit" or result == "ko" then
					local pc = p.owner.colors.projectile
					spawnParticles(hx, hy, 22, { pc[1], pc[2], pc[3], WHITE }, 460, 0.4, 6)
					game.shake = math.max(game.shake, 0.2)
					if result == "ko" then
						game.shake = 0.34
						onKnockout(target)
					end
				end
			end
			if p.x < 20 or p.x > W - 20 then
				p.dead = true
			end
		end
	end

	for i = #game.projectiles, 1, -1 do
		local p = game.projectiles[i]
		if p.dead then
			if p.ui then
				p.ui:Destroy()
			end
			table.remove(game.projectiles, i)
		end
	end
end

function separateFighters()
	if p1.state == "ko" or p2.state == "ko" then
		return
	end
	if math.abs(p1.y - p2.y) > 170 then
		return
	end
	local dx = p2.x - p1.x
	local dist = math.abs(dx)
	if dist < PUSH_DIST then
		local push = (PUSH_DIST - dist) / 2
		local dir = dx >= 0 and 1 or -1
		p1.x = math.clamp(p1.x - dir * push, STAGE_LEFT, STAGE_RIGHT)
		p2.x = math.clamp(p2.x + dir * push, STAGE_LEFT, STAGE_RIGHT)
	end
end

-- ============================================================
-- CPU opponent (same AI as the browser version)
-- ============================================================
function cpuInput(me, opp, dt)
	local cpu = game.cpu
	local input = emptyInput()
	cpu.decisionTimer -= dt
	cpu.actionTimer -= dt
	cpu.specialCooldown = math.max(0, cpu.specialCooldown - dt)

	local dx = opp.x - me.x
	local dist = math.abs(dx)
	local towardKey = dx >= 0 and "right" or "left"
	local awayKey = dx >= 0 and "left" or "right"

	local function hasProjectile(owner)
		for _, p in game.projectiles do
			if p.owner == owner then
				return true
			end
		end
		return false
	end

	local dangerProjectile = false
	for _, p in game.projectiles do
		if p.owner ~= me then
			local ahead = math.abs(p.x - me.x) < 430 and (opp.x - me.x) * p.dir < 0
			local incoming = math.sign(p.vx) == math.sign(me.x - p.x) and math.abs(p.x - me.x) < 380
			if ahead or incoming then
				dangerProjectile = true
				break
			end
		end
	end

	local function projectileThreat()
		for _, p in game.projectiles do
			if p.owner ~= me and math.abs(p.x - me.x) < 400 then
				return true
			end
		end
		return false
	end

	if cpu.decisionTimer <= 0 then
		cpu.decisionTimer = 0.2 + math.random() * 0.26
		cpu.action = "idle"
		cpu.actionTimer = 0.22 + math.random() * 0.2
		local r = math.random()

		if opp.state == "special" and dist > 260 and cpu.specialCooldown <= 0 and not hasProjectile(me) then
			cpu.action = "special"
		elseif dangerProjectile and math.random() < 0.75 then
			cpu.action = (math.random() < 0.55) and "block" or "jump"
		elseif opp:busy() and dist < 250 and math.random() < 0.5 then
			cpu.action = "block"
			cpu.actionTimer = 0.36
		elseif dist > 520 then
			if r < 0.5 then
				cpu.action = "approach"
			elseif r < 0.8 and cpu.specialCooldown <= 0 and not hasProjectile(me) then
				cpu.action = "special"
			else
				cpu.action = "idle"
			end
		elseif dist > 230 then
			if r < 0.45 then
				cpu.action = "approach"
			elseif r < 0.62 and cpu.specialCooldown <= 0 and not hasProjectile(me) then
				cpu.action = "special"
			elseif r < 0.78 then
				cpu.action = "jump"
			elseif r < 0.88 then
				cpu.action = "retreat"
				cpu.actionTimer = 0.28
			end
		else
			if r < 0.3 then
				cpu.action = "punch"
			elseif r < 0.56 then
				cpu.action = "kick"
			elseif r < 0.72 then
				cpu.action = "block"
				cpu.actionTimer = 0.34
			elseif r < 0.86 then
				cpu.action = "retreat"
				cpu.actionTimer = 0.3
			else
				cpu.action = "jump"
			end
		end
	end

	local action = cpu.action
	if action == "approach" then
		if cpu.actionTimer > 0 then
			input[towardKey] = true
		else
			cpu.action = "idle"
		end
	elseif action == "retreat" then
		if cpu.actionTimer > 0 then
			input[awayKey] = true
		else
			cpu.action = "idle"
		end
	elseif action == "block" then
		input[awayKey] = true
		local threat = opp:busy() and dist < 300
		if not threat and not projectileThreat() and cpu.actionTimer <= 0 then
			cpu.action = "idle"
		end
	elseif action == "punch" then
		if me.state ~= "punch" and cpu.actionTimer > 0.05 then
			input.punch = true
		else
			cpu.action = "idle"
		end
		cpu.actionTimer -= dt
	elseif action == "kick" then
		if me.state ~= "kick" and cpu.actionTimer > 0.05 then
			input.kick = true
		else
			cpu.action = "idle"
		end
		cpu.actionTimer -= dt
	elseif action == "special" then
		if me.state ~= "special" and cpu.actionTimer > 0.05 then
			input.special = true
			cpu.specialCooldown = 1.15
		else
			cpu.action = "idle"
		end
		cpu.actionTimer -= dt
	elseif action == "jump" then
		if me:grounded() and cpu.actionTimer > 0.05 then
			input.up = true
		end
		input[towardKey] = true
		if not me:grounded() and me.state == "jump" and dist < 200 and math.random() < 0.12 then
			input.kick = true
		end
		if cpu.actionTimer <= 0 or (me:grounded() and me.state ~= "jump" and cpu.actionTimer < 0.25) then
			cpu.action = "idle"
		end
	end

	-- Avoid double-triggering attack keys while an attack is already active.
	local ms = me.state
	if ms == "punch" or ms == "kick" or ms == "airkick" or ms == "special" then
		input.punch = false
		input.kick = false
		input.special = false
	end
	if not me:grounded() then
		input.up = false
	end
	return input
end

-- ============================================================
-- Round flow
-- ============================================================
function announce(text, sub, duration, style)
	game.announce = {
		text = text,
		sub = sub or "",
		timer = duration or 1.2,
		total = duration or 1.2,
		style = style or "plain",
	}
end

function startMatch(mode)
	game.mode = mode
	game.matchWinner = nil
	game.pendingWinner = nil
	p1.roundsWon = 0
	p2.roundsWon = 0
	game.round = 1
	clearProjectiles()
	clearParticles()
	startRound()
end

function startRound()
	p1:resetRound(P1_START_X, 1)
	p2:resetRound(W - P1_START_X, -1)
	game.timer = ROUND_TIME
	clearProjectiles()
	clearParticles()
	game.shake = 0
	game.phase = "intro"
	game.introTimer = 1.75
	game.fightCalled = false
	game.cpu.decisionTimer = 0.8
	game.cpu.action = "idle"
	game.cpu.actionTimer = 0
	game.cpu.specialCooldown = 0
	announce("ROUND " .. tostring(game.round), "", 1.0)
end

function onKnockout(loser)
	if game.phase ~= "fight" then
		return
	end
	game.phase = "roundOver"
	game.roundOverTimer = 2.1
	game.pendingWinner = (loser == p1) and p2 or p1
	game.koLoser = loser
	clearProjectiles()
	announce("K.O.", "", 1.8, "ko")
end

function onTimeUp()
	if game.phase ~= "fight" then
		return
	end
	game.phase = "roundOver"
	game.roundOverTimer = 2.0
	game.pendingWinner = nil
	if p1.hp > p2.hp then
		game.pendingWinner = p1
	elseif p2.hp > p1.hp then
		game.pendingWinner = p2
	end
	announce("TIME UP", "", 1.7)
end

function finishRound()
	local winner = game.pendingWinner
	if winner then
		winner.roundsWon += 1
	end
	if winner and winner.roundsWon >= WIN_ROUNDS then
		game.phase = "matchOver"
		game.matchWinner = winner
		showResult(winner)
		return
	end
	game.round += 1
	startRound()
end

function showResult(winner)
	if game.mode == "cpu" then
		resultTitle.Text = (winner == p1) and "YOU WIN!" or "CPU WINS!"
	else
		resultTitle.Text = winner.name:upper() .. " WINS!"
	end
	resultSub.Text = tostring(p1.roundsWon) .. " - " .. tostring(p2.roundsWon)
end

function toMenu()
	game.phase = "title"
	game.matchWinner = nil
	game.pendingWinner = nil
	game.koLoser = nil
	game.announce = { text = "", sub = "", timer = 0, total = 0, style = "plain" }
	game.shake = 0
	clearProjectiles()
	clearParticles()
	p1:resetRound(TITLE_P1_X, 1)
	p2:resetRound(TITLE_P2_X, -1)
	p1.roundsWon = 0
	p2.roundsWon = 0
end

function handleMenuKey(key)
	if game.phase == "title" then
		if key == Enum.KeyCode.One or key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter then
			startMatch("cpu")
		elseif key == Enum.KeyCode.Two then
			startMatch("2p")
		end
	elseif game.phase == "matchOver" then
		if key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter or key == Enum.KeyCode.R then
			startMatch(game.mode)
		elseif key == Enum.KeyCode.Escape then
			toMenu()
		end
	end
end

-- ============================================================
-- Update
-- ============================================================
local function updateGame(dt)
	game.time += dt
	if game.announce.timer > 0 then
		game.announce.timer = math.max(0, game.announce.timer - dt)
	end
	game.shake = math.max(0, game.shake - dt)

	if game.phase == "title" or game.phase == "matchOver" then
		return
	end

	if game.phase == "intro" then
		game.introTimer -= dt
		if game.introTimer <= 0.75 and not game.fightCalled then
			game.fightCalled = true
			announce("FIGHT!", "", 0.75, "fight")
		end
		if game.introTimer <= 0 then
			game.phase = "fight"
			game.fightCalled = false
		end
		p1:update(dt, emptyInput(), p2)
		p2:update(dt, emptyInput(), p1)
		updateParticles(dt)
		return
	end

	if game.phase == "fight" then
		game.timer = math.max(0, game.timer - dt)
		local in1 = playerInput(KEYMAP.p1)
		local in2
		if game.mode == "cpu" then
			in2 = cpuInput(p2, p1, dt)
		else
			in2 = playerInput(KEYMAP.p2)
		end

		p1:update(dt, in1, p2)
		p2:update(dt, in2, p1)
		separateFighters()
		resolveMelee()
		resolveProjectiles(dt)
		updateParticles(dt)

		if game.phase == "fight" and game.timer <= 0 then
			onTimeUp()
		end
		return
	end

	if game.phase == "roundOver" then
		game.roundOverTimer -= dt
		p1:update(dt, emptyInput(), p2)
		p2:update(dt, emptyInput(), p1)
		resolveProjectiles(dt)
		updateParticles(dt)
		if game.roundOverTimer <= 0 then
			finishRound()
		end
	end
end

-- ============================================================
-- Draw
-- ============================================================
local function poseFor(f)
	if f.state == "punch" then
		return "punch"
	elseif f.state == "kick" or f.state == "airkick" then
		return "kick"
	elseif f.state == "special" then
		return "special"
	end
	return "idle"
end

local function spriteKeyFor(f, pose)
	local who = (f == p1) and "blaze" or "volt"
	local base = who .. "_" .. pose
	if f.facing < 0 and (IMAGE_IDS[base .. "_flip"] or 0) > 0 then
		return base .. "_flip"
	end
	if (IMAGE_IDS[base] or 0) == 0 then
		local idle = who .. "_idle"
		if f.facing < 0 and (IMAGE_IDS[idle .. "_flip"] or 0) > 0 then
			return idle .. "_flip"
		end
		return idle
	end
	return base
end

local function setFighterImage(visual, key)
	if visual.key == key then
		return
	end
	visual.key = key
	local url = asset(IMAGE_IDS[key])
	visual.img.Image = url
	visual.img.Visible = url ~= ""
	visual.box.Visible = url == ""
end

local function drawFighterShadow(f, shadow)
	local airLift = math.min(1, f.y / 320)
	shadow.BackgroundTransparency = 1 - 0.42 * (1 - airLift * 0.6)
	shadow.Size = UDim2.fromOffset(150 * (1 - airLift * 0.35), 34)
	shadow.Position = UDim2.fromOffset(f.x, GROUND_Y + 2)
end

local function drawFighter(f, t, zindex)
	local visual = (f == p1) and visuals.p1 or visuals.p2
	setFighterImage(visual, spriteKeyFor(f, poseFor(f)))

	local s = SPRITE_SCALE
	local bob = 0
	if f.state == "idle" and f:grounded() then
		bob = math.sin(t * 5 + ((f == p1) and 0 or 1.7)) * 4
	end
	local feetY = GROUND_Y - f.y + bob

	local scaleY = 1
	if f.state == "crouch" then
		scaleY = 0.8
	elseif f.state == "jump" then
		scaleY = 1.03
	elseif f.attack and f.attack.total then
		local p = 1 - f.timer / f.attack.total
		local pulse = math.sin(math.min(1, p * 1.6) * math.pi) * 0.04
		scaleY = 1 + pulse
	end

	local drawW = SPRITE_W * s
	local drawH = SPRITE_H * s * scaleY
	local leftX = f.x - drawW / 2
	local topY = feetY - FEET_SRC_Y * s * scaleY
	local cx, cy = leftX + drawW / 2, topY + drawH / 2
	local rot = 0

	if f.state == "ko" then
		-- Rotate around the fighter's feet, like the browser version.
		local rad = -f.facing * f.koProgress * (math.pi / 2) * 0.92
		local px, py = f.x, GROUND_Y
		local dx, dy = cx - px, cy - py
		local c, sn = math.cos(rad), math.sin(rad)
		cx = px + dx * c - dy * sn
		cy = py + dx * sn + dy * c
		rot = math.deg(rad)
	elseif f.state == "hit" then
		local rad = -f.facing * 0.16
		local px, py = f.x, GROUND_Y - 100 - f.y
		local dx, dy = cx - px, cy - py
		local c, sn = math.cos(rad), math.sin(rad)
		cx = px + dx * c - dy * sn
		cy = py + dx * sn + dy * c
		rot = math.deg(rad)
	end

	visual.img.AnchorPoint = Vector2.new(0.5, 0.5)
	visual.img.Position = UDim2.fromOffset(cx, cy)
	visual.img.Size = UDim2.fromOffset(drawW, drawH)
	visual.img.Rotation = rot
	visual.img.ZIndex = zindex

	visual.box.AnchorPoint = Vector2.new(0.5, 0.5)
	visual.box.Position = UDim2.fromOffset(cx, cy)
	visual.box.Size = UDim2.fromOffset(150, 330 * scaleY)
	visual.box.Rotation = rot
	visual.box.ZIndex = zindex

	if f.hitFlash > 0 then
		visual.img.ImageColor3 = Color3.fromRGB(255, 236, 210)
		visual.box.BackgroundColor3 = (f == p1) and Color3.fromRGB(255, 220, 170) or Color3.fromRGB(190, 230, 255)
	elseif f.blockFlash > 0 then
		visual.img.ImageColor3 = Color3.fromRGB(210, 240, 255)
		visual.box.BackgroundColor3 = Color3.fromRGB(200, 235, 255)
	else
		visual.img.ImageColor3 = WHITE
		visual.box.BackgroundColor3 = f.colors.body
	end
end

local function drawBlockShield(f, t)
	local shield = (f == p1) and shield1 or shield2
	local show = (f.blocking or f.state == "block") and f:grounded() and f.state ~= "hit" and f.state ~= "ko"
	shield.Visible = show
	if show then
		local alpha = 0.55 + (f.blockFlash > 0 and 0.4 or 0) + math.sin(t * 14) * 0.08
		shield.UIStroke.Transparency = math.clamp(1 - alpha, 0, 1)
		shield.Position = UDim2.fromOffset(f.x + f.facing * 92, GROUND_Y - 210 - f.y)
	end
end

local function drawHud()
	hud.Visible = game.phase ~= "title"
	if not hud.Visible then
		return
	end
	local secs = math.ceil(game.timer)
	timerLabel.Text = string.format("%02d", secs)
	timerLabel.TextColor3 = (secs <= 10) and hex("#ff6b5e") or hex("#fff4d6")
	roundLabel.Text = "ROUND " .. tostring(game.round)

	local entries = { { f = p1, bar = bar1 }, { f = p2, bar = bar2 } }
	for _, entry in entries do
		entry.bar.fill.Size = UDim2.fromOffset(BAR_W * math.clamp(entry.f.hp / 100, 0, 1), BAR_H)
		for i, pip in entry.bar.pips do
			pip.BackgroundTransparency = (i <= entry.f.roundsWon) and 0 or 1
		end
	end
end

local function drawAnnounce()
	local a = game.announce
	if game.phase == "title" or a.timer <= 0 or a.text == "" then
		announceFrame.Visible = false
		return
	end
	local progress = 1 - a.timer / a.total
	local pop = math.min(1, progress * 7)
	local scale = 0.55 + 0.45 * pop + (progress > 0.85 and (progress - 0.85) * 1.2 or 0)
	local alpha = (a.timer < 0.18) and (a.timer / 0.18) or 1

	announceFrame.Visible = true
	announceScale.Scale = scale
	announceLabel.Text = a.text
	local color = hex("#ffd9a0")
	if a.style == "ko" then
		color = hex("#ffb347")
	elseif a.style == "fight" then
		color = hex("#ffe066")
	end
	announceLabel.TextColor3 = color
	announceLabel.TextTransparency = 1 - alpha
	announceStroke.Transparency = math.max(0.08, 1 - alpha)
end

local function drawGame()
	local scale = rootScale.Scale
	if game.shake > 0 then
		local mag = game.shake * 34 * scale
		root.Position = UDim2.new(0.5, (math.random() - 0.5) * mag, 0.5, (math.random() - 0.5) * mag)
	else
		root.Position = UDim2.fromScale(0.5, 0.5)
	end

	local inTitle = game.phase == "title"
	menuFrame.Visible = inTitle
	resultFrame.Visible = game.phase == "matchOver"

	shadow1.Visible = not inTitle
	shadow2.Visible = not inTitle
	if not inTitle then
		drawFighterShadow(p1, shadow1)
		drawFighterShadow(p2, shadow2)
	end

	-- Draw the attacker in front so strikes read clearly.
	local p2Behind = p2.state == "hit" or p2.state == "ko"
	drawFighter(p1, game.time, p2Behind and 4 or 3)
	drawFighter(p2, game.time, p2Behind and 3 or 4)
	drawBlockShield(p1, game.time)
	drawBlockShield(p2, game.time)

	for _, p in game.projectiles do
		if p.ui then
			local pulse = 1 + math.sin(game.time * 30) * 0.08
			local diameter = p.radius * 2 * 2.1 * pulse
			p.ui.Size = UDim2.fromOffset(diameter, diameter)
			p.ui.Position = UDim2.fromOffset(p.x, GROUND_Y - p.height)
		end
	end

	drawHud()
	drawAnnounce()
end

-- ============================================================
-- Input events
-- ============================================================
UserInputService.InputBegan:Connect(function(input, _processed)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local key = input.KeyCode
	if not pressed[key] then
		justPressed[key] = true
	end
	pressed[key] = true
	handleMenuKey(key)
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Keyboard then
		pressed[input.KeyCode] = nil
	end
end)

UserInputService.WindowFocusReleased:Connect(function()
	table.clear(pressed)
end)

btnCpu.Activated:Connect(function()
	startMatch("cpu")
end)
btn2p.Activated:Connect(function()
	startMatch("2p")
end)
btnRematch.Activated:Connect(function()
	startMatch(game.mode)
end)
btnMenu.Activated:Connect(function()
	toMenu()
end)

-- ============================================================
-- Start
-- ============================================================
toMenu()

RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.033)
	updateGame(dt)
	drawGame()
	table.clear(justPressed)
end)
