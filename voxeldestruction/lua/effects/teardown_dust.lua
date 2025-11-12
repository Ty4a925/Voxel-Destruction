local FindMetaTable = FindMetaTable
local SetUnpacked = FindMetaTable("Vector").SetUnpacked
local ParticleEmitter = ParticleEmitter
local math_random = math.random
local VECRAND = vector_origin

local GRAVITY = Vector(0, 0, -GetConVar("sv_gravity"):GetInt()) * 0.4
cvars.AddChangeCallback("sv_gravity", function(_, _, c) GRAVITY = Vector(0, 0, -c) * 0.4 end)

local EMITTER_Add = FindMetaTable("CLuaEmitter").Add

local function FASTMATHRAND( low, high )
	return low + ( high - low ) * math_random()
end

local SMOKE = "particle/smokesprites_000"
local DEBRIS = "particle/particle_debris_0"
local CUBIX = "vox/vox_teardown"

function EFFECT:Init(data)
    local NORMAL = data:GetNormal()
    local POS = data:GetOrigin()
	local SCALE = data:GetScale() * 0.15

    local EMITTER = ParticleEmitter(POS)
	local PARTICLE
    for i = 1, 5 do
		SetUnpacked(VECRAND, math_random(-1, 1), math_random(-1, 1), math_random(-1, 1))
		PARTICLE = EMITTER_Add(EMITTER, SMOKE..math_random(1, 9), POS)

		PARTICLE:SetVelocity(NORMAL * -math_random(15, 75) - VECRAND * 40)
		PARTICLE:SetAirResistance(400)
		PARTICLE:SetDieTime(math_random(0.75, 1.5))
		PARTICLE:SetStartAlpha(math_random(100, 175))
		PARTICLE:SetStartSize(math_random(2, 5) * SCALE)
		PARTICLE:SetEndSize(math_random(5, 25) * SCALE)
		PARTICLE:SetRoll(math_random(-25, 25))
		PARTICLE:SetGravity(GRAVITY)
		PARTICLE:SetCollide(true)
		PARTICLE:SetRollDelta(math_random(-0.05, 0.5))

		local LIGHT = math_random(10, 55)
		PARTICLE:SetColor(85 + LIGHT, 60 + LIGHT, 40 + LIGHT, 255)

		SetUnpacked(VECRAND, math_random(-1, 1), math_random(-1, 1), math_random(-1, 1))
		PARTICLE = EMITTER_Add(EMITTER, DEBRIS..math_random(1, 2), POS)

		PARTICLE:SetVelocity(NORMAL * -math_random(25, 75) - VECRAND * 50)
		PARTICLE:SetAirResistance(700)
		PARTICLE:SetDieTime(math_random(0.75, 3.5))
		PARTICLE:SetStartAlpha(math_random(100, 255))
		PARTICLE:SetStartSize(math_random(2, 5) * SCALE)
		PARTICLE:SetEndSize(math_random(5, 25) * SCALE)
		PARTICLE:SetRoll(math_random(-25, 25))
		PARTICLE:SetGravity(GRAVITY * 2)
		PARTICLE:SetCollide(true)
		PARTICLE:SetRollDelta(math_random(-0.05, 0.5))

		local LIGHT = math_random(10, 25)
		PARTICLE:SetColor(45 + LIGHT, 30 + LIGHT, 20 + LIGHT, 255)
	end

	for i = 1, 35 do
		SetUnpacked(VECRAND, FASTMATHRAND(-1, 1), FASTMATHRAND(-1, 1), FASTMATHRAND(-1, 1))
		PARTICLE = EMITTER_Add(EMITTER, CUBIX, POS)

		PARTICLE:SetVelocity(NORMAL * -math_random(35) - VECRAND * 50)
		PARTICLE:SetAirResistance(100)
		PARTICLE:SetDieTime(math_random(2.5))
		PARTICLE:SetStartAlpha(200)
		PARTICLE:SetStartSize(0.5)
		PARTICLE:SetEndSize(0.5)
		PARTICLE:SetGravity(GRAVITY * 2)
		PARTICLE:SetCollide(true)
		PARTICLE:SetBounce(math_random(1.2))

		local LIGHT = math_random(10, 55)
		PARTICLE:SetColor(45 + LIGHT, 30 + LIGHT, 20 + LIGHT, 255)
	end

	PARTICLE = EMITTER_Add(EMITTER, "sprites/heatwave", POS)
	PARTICLE:SetVelocity(NORMAL * -math_random(55))
	PARTICLE:SetDieTime(math_random(0.1, 0.5))
	PARTICLE:SetStartAlpha(255)
	PARTICLE:SetStartSize(math_random(2, 5) * SCALE)
	PARTICLE:SetEndSize(5 * SCALE)

	EMITTER:Finish()
end

local FUNCNULL = function() end
EFFECT.Think = function() return false end
EFFECT.Render = FUNCNULL