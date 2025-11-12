-- KILL Ty4a

include( "shared.lua" )

local Vector = Vector
local FindMetaTable = FindMetaTable
local Angle = Angle
local FrameTime = FrameTime
local CurTime = CurTime
local pcall = pcall

local MESH_Draw = FindMetaTable("IMesh").Draw
local math_random = math.random
local mesh_Position, mesh_TexCoord, mesh_Normal, mesh_AdvanceVertex = mesh.Position, mesh.TexCoord, mesh.Normal, mesh.AdvanceVertex
local mesh_Begin, mesh_End = mesh.Begin, mesh.End
local render_SetMaterial, render_RenderFlashlights = render.SetMaterial, render.RenderFlashlights
local METAENT = FindMetaTable("Entity")
local GetTable, GetWorldTransformMatrix, DrawModel, EnableMatrix, GetPhysicsObject, SetNextClientThink, GetPos, SetPos, GetAngles, SetAngles = METAENT.GetTable, METAENT.GetWorldTransformMatrix, METAENT.DrawModel, METAENT.EnableMatrix, METAENT.GetPhysicsObject, METAENT.SetNextClientThink, METAENT.GetPos, METAENT.SetPos, METAENT.GetAngles, METAENT.SetAngles
local PHYS_ISVALID = FindMetaTable("PhysObj").IsValid
local METAVEC = FindMetaTable("Vector")
local Mul, VEC_Add = METAVEC.Mul, METAVEC.Add

local VEC_SetUnpacked, ANG_SetUnpacked = METAVEC.SetUnpacked, FindMetaTable("Angle").SetUnpacked

local SOLID_BBOX = 2
local MOVETYPE_VPHYSICS = 6

--UV
ENT.VOXU = 0
ENT.VOXV = 0

ENT.VOXSIZE = 1
ENT.VOXMAT = Material("models/debug/debugwhite")

ENT.RENDERMESH = Mesh()

local function QUAD(u, v, x1, y1, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4, nx, ny, nz)
    mesh_Normal(nx, ny, nz)
    mesh_Position(x1, y1, z1)
    mesh_TexCoord(0, u, v)
    mesh_AdvanceVertex()

    mesh_Normal(nx, ny, nz)
    mesh_Position(x2, y2, z2)
    mesh_TexCoord(0, u, v)
    mesh_AdvanceVertex()

    mesh_Normal(nx, ny, nz)
    mesh_Position(x3, y3, z3)
    mesh_TexCoord(0, u, v)
    mesh_AdvanceVertex()

    mesh_Normal(nx, ny, nz)
    mesh_Position(x4, y4, z4)
    mesh_TexCoord(0, u, v)
    mesh_AdvanceVertex()
end

local GRAVITY = GetConVar("sv_gravity"):GetInt()
cvars.AddChangeCallback("sv_gravity", function(_, _, c) GRAVITY = c end)
local VECUP = Vector(0, 0, 50)

local VECRAND = vector_origin

function ENT:Initialize()
    local TBL = GetTable(self)
    VEC_SetUnpacked(VECRAND, math_random(-1, 1), math_random(-1, 1), math_random(-1, 1))
    TBL.VOXVEL = VECRAND * 25 + VECUP
    TBL.VOXANGVEL = VECRAND * 45

    local SIZE = TBL.VOXSIZE
    local HS = SIZE * 0.5
    local U, V = TBL.VOXU, TBL.VOXV
    TBL.GRAVITY = GRAVITY

    /*self:PhysicsInitConvex({
        Vector(-HS, -HS, -HS),
        Vector(-HS, -HS,  HS),
        Vector(-HS,  HS, -HS),
        Vector(-HS,  HS,  HS),
        Vector( HS, -HS, -HS),
        Vector( HS, -HS,  HS),
        Vector( HS,  HS, -HS),
        Vector( HS,  HS,  HS),
    })

    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    local PHYS = GetPhysicsObject(self)
    if PHYS_ISVALID(PHYS) then
        PHYS:Wake()
        PHYS:SetMass(1)
    end*/

    local MESH = Mesh()
    local a, b = pcall(function() -- Без понятия.
    mesh_Begin(MESH, 7, 6)
        QUAD(U, V, -HS, -HS, HS, HS, -HS, HS, HS, HS, HS, -HS, HS, HS, 0, 0, 1)
        QUAD(U, V, HS, -HS, -HS, -HS, -HS, -HS, -HS, HS, -HS, HS, HS, -HS, 0, 0, -1)
        QUAD(U, V, -HS, -HS, -HS, -HS, -HS, HS, -HS, HS, HS, -HS, HS, -HS, -1, 0, 0)
        QUAD(U, V, HS, -HS, HS, HS, -HS, -HS, HS, HS, -HS, HS, HS, HS, 1, 0, 0)
        QUAD(U, V, -HS, HS, HS, HS, HS, HS, HS, HS, -HS, -HS, HS, -HS, 0, 1, 0)
        QUAD(U, V, -HS, -HS, -HS, HS, -HS, -HS, HS, -HS, HS, -HS, -HS, HS, 0, -1, 0)
    mesh_End()
    end)
    if not a then self:Remove() return end
    TBL.RENDERMESH = { Mesh = MESH, Material = TBL.VOXMAT }
end

/*function ENT:Draw()
    local TBL = GetTable(self)
    render_SetMaterial(TBL.VOXMAT)
    MESH_Draw(TBL.RENDERMESH)
end*/

ENT.Draw = METAENT.DrawModel
ENT.GetRenderMesh = function(self) return self.RENDERMESH end

-- NO CLIENT PHYS? :c
function ENT:Think()
    local CURTIME = CurTime()
    local FRAMETIME = FrameTime()
    local TBL = GetTable(self)

    local VEL, ANGVEL = TBL.VOXVEL, TBL.VOXANGVEL
    local ANG = TBL.VOXANGLE or GetAngles(self)

    if VEL then
        local SPOS = GetPos(self)
        VEC_Add(SPOS, VEL * FRAMETIME)
        SetPos(self, SPOS)
        VEL.z = VEL.z - TBL.GRAVITY * FRAMETIME
        Mul(VEL, 1 - 0.5 * FRAMETIME)
    end

    if ANGVEL then
        ANG_SetUnpacked(ANG, ANG.p + ANGVEL.x * FRAMETIME, ANG.y + ANGVEL.y * FRAMETIME, ANG.r + ANGVEL.z * FRAMETIME)
        SetAngles(self, ANG)
        TBL.VOXANGVEL = ANGVEL * (1 - 0.2 * FRAMETIME)
        TBL.VOXANGLE = ANG
    end

    if CURTIME >= TBL.DIETIME then
        --TBL.RENDERMESH:Destroy()
        self:Remove()
        return
    end

    SetNextClientThink(self, CURTIME + 0.02)
    return true
end