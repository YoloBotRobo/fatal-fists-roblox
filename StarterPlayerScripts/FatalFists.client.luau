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

