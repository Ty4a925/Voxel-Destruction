AddCSLuaFile( "cl_init.lua" )
AddCSLuaFile( "shared.lua" )
AddCSLuaFile( "autorun/shared/n_simplex.lua" )
include( "shared.lua" )

util.AddNetworkString("VOX_DESTRUCTION")
util.AddNetworkString("VOX_COLLISION")
util.AddNetworkString("VOX_PARTSV")
util.AddNetworkString("VOX_PARTCL")
util.AddNetworkString("VOX_PARTSPAWN")

ENT.IsTD = true
util.AddNetworkString("VOX_DETOURMAT") --щит

local SOUNDSCRACK = {
    [MAT_METAL] = {"physics/metal/metal_grate_impact_hard", 3},
    [MAT_VENT] = {"physics/metal/metal_grate_impact_hard", 3},
    [MAT_GRATE] = {"physics/metal/metal_grate_impact_hard", 3},
    [MAT_CONCRETE] = {"physics/concrete/boulder_impact_hard", 4},
    [MAT_GLASS] = {"physics/glass/glass_sheet_impact_hard", 4},
    [MAT_PLASTIC] = {"physics/plastic/plastic_box_break", 2},
    [MAT_WOOD] = {"physics/wood/wood_plank_impact_hard", 5}
}

local COLLISION_GROUP_BREAKABLE_GLASS = 6
function ENT:Initialize()
    self:DrawShadow(false)
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(USE_TOGGLE)
    self.ENTINDEX = self:EntIndex()
    self:EnableCustomCollisions(true)
    self.DENTS = {}

    local SOUND = SOUNDSCRACK[self:GetMaterialType()]
    if SOUND then 
        self.MATSOUND = SOUND[1]
        self.MATSOUNDLEN = SOUND[2]
    end

    --self:SetCollisionGroup(COLLISION_GROUP_BREAKABLE_GLASS)
end

local getmetatable = getmetatable
local METAPLY = FindMetaTable("Player")

function ISPLAYER(ent) return getmetatable(ent) == METAPLY end

function ENT:Use(v)
    local phys = self:GetPhysicsObject()
    if phys:GetMass() > 35 then return end

    if ISPLAYER(v) then
        if self:IsPlayerHolding() then return end
        v:PickupObject(self)
    end
end

local net_Start, net_WriteUInt, net_WriteFloat, net_WriteVector, net_WriteString, net_Broadcast = net.Start, net.WriteUInt, net.WriteFloat, net.WriteVector, net.WriteString, net.Broadcast

function ENT:OnTakeDamage(dmginfo)
    local HITPOS = dmginfo:GetDamagePosition()
    if !HITPOS then return end

    local NORMAL = dmginfo:GetDamageForce():GetNormalized()

    local DMG = dmginfo:IsExplosionDamage() and self:GetDmgCoef() * 5 or self:GetDmgCoef()

    local SOUND = self.MATSOUND
    if SOUND then
        self:EmitSound(SOUND..math.random(self.MATSOUNDLEN)..".wav")
    end

    net_Start("VOX_DESTRUCTION")
        net_WriteUInt(self.ENTINDEX, 13)
        net_WriteVector(HITPOS)
        net_WriteVector(NORMAL)
        net_WriteFloat(DMG)
    net_Broadcast()
end

function ENT:PhysicsCollide(data, phys)
    if data.DeltaTime <= 0.1 then return end

    local SPEED = data.Speed
    if SPEED >= 200 then
        if ISPLAYER(data.HitEntity) then return end
        net_Start("VOX_DESTRUCTION")
            net_WriteUInt(self.ENTINDEX, 13)
            net_WriteVector(data.HitPos)
            net_WriteVector(data.HitNormal)
            net_WriteFloat(SPEED * 0.05)
        net_Broadcast()

        local SOUND = self.MATSOUND
        if SOUND then
            self:EmitSound(SOUND..math.random(self.MATSOUNDLEN)..".wav")
        end
    end
end

local METAENT = FindMetaTable("Entity")
local ENT_IsValid, ENT_Remove, GetTable, EntIndex, ENT_Spawn = METAENT.IsValid, METAENT.Remove, METAENT.GetTable, METAENT.EntIndex, METAENT.Spawn
function ENT:OnRemove()
    local TBL = GetTable(self)
    local DENTS = TBL.DENTS
    if DENTS then
        local DENTSLEN = #DENTS
        for i=1, DENTSLEN do
            local ENT = DENTS[i]
            if ENT_IsValid(ENT) then ENT_Remove(ENT) end
        end
    end
end

local net_ReadUInt, net_ReadVector, net_ReadAngle, net_ReadString, net_ReadAngle = net.ReadUInt, net.ReadVector, net.ReadAngle, net.ReadString, net.ReadAngle
local Entity = Entity
local METAPHYS = FindMetaTable("PhysObj")

local GetPhysicsObject, PhysicsInitMultiConvex = METAENT.GetPhysicsObject, METAENT.PhysicsInitMultiConvex
local IsMotionEnabled, GetMass, GetVelocity, GetAngleVelocity, GetDamping, PHYS_GetMaterial = METAPHYS.IsMotionEnabled, METAPHYS.GetMass, METAPHYS.GetVelocity, METAPHYS.GetAngleVelocity, METAPHYS.GetDamping, METAPHYS.GetMaterial
local Wake, EnableMotion, SetMass, SetDamping, SetVelocity, SetAngleVelocity, PHYS_SetMaterial = METAPHYS.Wake, METAPHYS.EnableMotion, METAPHYS.SetMass, METAPHYS.SetDamping, METAPHYS.SetVelocity, METAPHYS.SetAngleVelocity, METAPHYS.SetMaterial

local CONSTRAINTS = {}
local unpack, tostring, duplicator_ConstraintType, timer_Simple, constraint_GetTable = unpack, tostring, duplicator.ConstraintType, timer.Simple, constraint.GetTable
net.Receive("VOX_COLLISION", function()
    local ENT = Entity(net_ReadUInt(13))
    local C = net_ReadUInt(16)
    local CNVX = {}
    for i = 1, C do
        CNVX[i] = {
            net_ReadVector(), net_ReadVector(), net_ReadVector(), net_ReadVector(),
            net_ReadVector(), net_ReadVector(), net_ReadVector(), net_ReadVector()
        }
    end

    local PHYS = GetPhysicsObject(ENT)
    local FROZEN, MASS, VEL, ANGVEL, MAT = IsMotionEnabled(PHYS), GetMass(PHYS), GetVelocity(PHYS), GetAngleVelocity(PHYS), PHYS_GetMaterial(PHYS)
    local LINDAMP, ANGDAMP = GetDamping(PHYS)

    local PHYSCONSTRAINTS = constraint_GetTable(ENT)
    PhysicsInitMultiConvex(ENT, CNVX) --LAGLAGLAGLAGLAGLAGLAGLAG 10-30MS

    PHYS = GetPhysicsObject(ENT)
    PHYS_SetMaterial(PHYS, MAT)
    EnableMotion(PHYS, FROZEN)
    SetMass(PHYS, MASS)
    SetDamping(PHYS, LINDAMP, ANGDAMP)
    SetVelocity(PHYS, VEL)
    SetAngleVelocity(PHYS, ANGVEL)

    for i=1, #PHYSCONSTRAINTS do
        local CONST = PHYSCONSTRAINTS[i]
        local TYPE = CONST.Type
        if TYPE == "" then continue end
        local CONST2 = duplicator_ConstraintType[TYPE]
        local ARGS = {}
        local ID = ""

        local CONST2ARGS = CONST2.Args
        for i=1, #CONST2ARGS do
            local ARG = CONST2ARGS[i]
            ARGS[i] = CONST[ARG]
            ID = ID .. tostring(CONST[ARG]) .. "\0"
        end
        
        if not CONSTRAINTS[ID] then
            CONSTRAINTS[ID] = true
            
            timer_Simple(0, function()
                CONST2.Func(unpack(ARGS))
                CONSTRAINTS[ID] = nil
            end)
        end
    end
end)

local ents_Create = ents.Create
net.Receive("VOX_PARTSV", function()
    local MODEL = net_ReadString()
    local POS = net_ReadVector()
    local ANG = net_ReadAngle()
    local DENT = Entity(net_ReadUInt(13))
    local VLEN = net_ReadUInt(32)
    local VLENP = net_ReadUInt(32)

    local ENT = ents_Create("sent_voxelmain")
    ENT:SetNW2Bool("PARTED", true)
    ENT:SetModel(MODEL)
    ENT:SetPos(POS)
    ENT:SetAngles(ANG)
    ENT:SetVoxelSize(DENT:GetVoxelSize())
    ENT:SetFloodFill(DENT:GetFloodFill())
    ENT:SetDmgCoef(DENT:GetDmgCoef())

    ENT.PARENTENT = DENT

    ENT.VLEN, ENT.VLENP = VLEN, VLENP

    DENT.DENTS[#DENT.DENTS + 1] = ENT
    net_Start("VOX_PARTCL")
        net_WriteUInt(EntIndex(ENT), 13)
        net_WriteUInt(EntIndex(DENT), 13)
    net_Broadcast()
end)

local math_max = math.max
net.Receive("VOX_PARTSPAWN", function()
    local ENT = Entity(net_ReadUInt(13))
    ENT_Spawn(ENT)

    local TBL = GetTable(ENT)
    local PENT = TBL.PARENTENT

    local VLEN = TBL.VLEN

    local PHYS = GetPhysicsObject(PENT)
    -- PARENT_MASS * (CHILD_VOXELS_LEN / PARENT_VOXELS_LEN)
    local MASS = math_max(35, GetMass(PHYS) * (VLEN / TBL.VLENP))
    local VEL, ANGVEL, MAT = GetVelocity(PHYS), GetAngleVelocity(PHYS), PHYS_GetMaterial(PHYS)
    local LINDAMP, ANGDAMP = GetDamping(PHYS)
    SetMass(PHYS, GetMass(PHYS) - MASS)

    PHYS = GetPhysicsObject(ENT)
    PHYS_SetMaterial(PHYS, MAT)
    SetMass(PHYS, MASS)
    SetDamping(PHYS, LINDAMP, ANGDAMP)
    SetVelocity(PHYS, VEL)
    SetAngleVelocity(PHYS, ANGVEL)
    
    if VLEN < 125 then
        --constraint.NoCollide(ENT, PENT, 0, 0)
        ENT:SetCollisionGroup(COLLISION_GROUP_BREAKABLE_GLASS)
    end
end)

local OLD_SetMaterial = METAENT.SetMaterial
function METAENT:SetMaterial(a)
    if self.IsTD then
        if a == self.VOXMATSTR then return end
        if a == "" then return end
        net_Start("VOX_DETOURMAT")
            net_WriteUInt(EntIndex(self), 13)
            net_WriteString(a)
        net_Broadcast()
        self.VOXMATSTR = a
    end
    OLD_SetMaterial(self, a)
end