include( "shared.lua" )
local SIMPLEX = include("autorun/shared/n_simplex.lua")
local NSIMPLEX = SIMPLEX.simplex

-- TODO: BFS/3D Flood Filling + part entity (V)
-- (?) TODO: Black voxels from flame/explosions etc (mesh.Color, $vertexcolor) (X)
-- TODO: Vector usage minimization (V)
-- TODO: Dynamic Collisions (V)
-- (!MUST!HAVE!) TODO: Sparse Voxel Octree (SVO) binary module (X)
-- (?) TODO: Rewrite ?!?!?!?! =D (X)

-- 2.0 - C++

-- + : Потрогал воксели, сделал чтото крутое кроме генерации террейна) - : Зачем мне воксели в будущем?

ENT.IsTD = true
ENT.RenderMode = RENDERMODE_TRANSCOLOR

local FindMetaTable = FindMetaTable
local Mesh = Mesh
local Vector = Vector
local Material = Material

local mesh, util = mesh, util

local bit_lshift, bit_rshift = bit.lshift, bit.rshift
local math_floor, math_ceil, math_min, math_max, math_abs, math_sqrt, math_huge, math_random = math.floor, math.ceil, math.min, math.max, math.abs, math.sqrt, 1/0, math.random
local mesh_Position, mesh_TexCoord, mesh_Normal, mesh_AdvanceVertex = mesh.Position, mesh.TexCoord, mesh.Normal, mesh.AdvanceVertex
local net_ReadUInt, net_ReadVector, net_ReadFloat, net_ReadString = net.ReadUInt, net.ReadVector, net.ReadFloat, net.ReadString
local mesh_Begin, mesh_End, mesh_VertexCount = mesh.Begin, mesh.End, mesh.VertexCount
local MESH_Draw, MESH_IsValid = FindMetaTable("IMesh").Draw, FindMetaTable("IMesh").IsValid
local render_SetMaterial, render_RenderFlashlights = render.SetMaterial, render.RenderFlashlights
local cam_PushModel, cam_PopModel = cam.PushModelMatrix, cam.PopModelMatrix
local ents_CreateClientside = ents.CreateClientside
local coroutine_create, coroutine_resume, coroutine_status, coroutine_yield = coroutine.create, coroutine.resume, coroutine.status, coroutine.yield
local SetUnpacked = FindMetaTable("Vector").SetUnpacked

local METAENT = FindMetaTable("Entity")
local GetTable, GetWorldTransformMatrix, DrawModel, EnableMatrix, ENT_LocalToWorld, PhysicsInitMultiConvex = METAENT.GetTable, METAENT.GetWorldTransformMatrix, METAENT.DrawModel, METAENT.EnableMatrix, METAENT.LocalToWorld, METAENT.PhysicsInitMultiConvex

-- https://wiki.facepunch.com/gmod/mesh.Begin
-- 32768 / 3 = 10922 - TRIANGLE | 32768 / 4 = 8192 - QUAD, НЕ ОТ БАЛДЫ!!!!
local MAX_TR = 8192
 
local CHUNK = 32
local KEYY, KEYZ = 1048576, 1024
local KEYYLOG = math.log(KEYY, 2)
local KEYZLOG = math.log(KEYZ, 2)

-- Я был не уверен, но оно же быстрее получатеся
local SNAP = function(v, SIZE) return math_floor(v / SIZE) * SIZE end
local SNAP2 = function(v, SIZE) return math_ceil(v / SIZE) * SIZE end

local DOT = function(ax, ay, az, bx, by, bz) return ax * bx + ay * by + az * bz end

local CROSS = function(ax, ay, az, bx, by, bz) return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx end

local NORMALIZE = function(x, y, z)
    local LEN = math_sqrt(x * x + y * y + z * z)
    if LEN == 0 then return 0, 0, 0 end
    LEN = 1 / LEN
    return x * LEN, y * LEN, z * LEN
end

-- https://gamedev.stackexchange.com/questions/23743/whats-the-most-efficient-way-to-find-barycentric-coordinates
local BARYUV = function(px, py, pz, ax, ay, az, au, av, bx, by, bz, bu, bv, cx, cy, cz, cu, cv)

    local ABX, ABY, ABZ = bx - ax, by - ay, bz - az
    local ACX, ACY, ACZ = cx - ax, cy - ay, cz - az
    local APX, APY, APZ = px - ax, py - ay, pz - az

    local D00 = ABX * ABX + ABY * ABY + ABZ * ABZ
    local D01 = ABX * ACX + ABY * ACY + ABZ * ACZ
    local D11 = ACX * ACX + ACY * ACY + ACZ * ACZ
    local D20 = APX * ABX + APY * ABY + APZ * ABZ
    local D21 = APX * ACX + APY * ACY + APZ * ACZ

    local DENOM = D00 * D11 - D01 * D01
    if DENOM == 0 then return false end
    DENOM = 1 / DENOM

    local V = (D11 * D20 - D01 * D21) * DENOM
    local W = (D00 * D21 - D01 * D20) * DENOM
    local U = 1 - V - W
    if U < 0 or V < 0 or W < 0 or U > 1 or V > 1 or W > 1 then return false end

    return true, U * au + V * bu + W * cu, U * av + V * bv + W * cv
end

local LR, LG, LB = NORMALIZE(-1, 1, -2) --GetNormalized(Vector(-1, 1, -2))

/*local CCACHE = {}
local function CACHESHADOW(x, y, z)
    local DOT = x * LR + y * LG + z * LB
    local B = math_floor(DOT * 255 + 0.5)
    local C = CCACHE[B]
    if not C then
        C = { B, B, B }
        CCACHE[B] = C
    end
    return C[1], C[2], C[3]
end*/

local LU, LV = 0, 0 -- Скорее всего, меня захейтят за это, но если подумать почему бы и нет
-- У вокселей 6 сторон, значит 6 нормалей, гениально :3
local function MESHFACE(x1, y1, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4, nx, ny, nz)
    --local NORMAL = GetNormalized(Cross(v2.pos - v1.pos, v3.pos - v1.pos))

    --local NX, NY, NZ = NORMAL[1], NORMAL[2], NORMAL[3] --local NX, NY, NZ = NORMALIZE(CROSS(v2.x - v1.x, v2.y - v1.y, v2.z - v1.z, v3.x - v1.x, v3.y - v1.y, v3.z - v1.z))

    --local R, G, B = math_abs(NX) * 255, math_abs(NY) * 255, math_abs(NZ) * 255
    --local R, G, B = CACHESHADOW(NX, NY, NZ)

    mesh_Normal(nx, ny, nz)
    mesh_Position(x1, y1, z1)
    mesh_TexCoord(0, LU, LV)
    mesh_AdvanceVertex()

    mesh_Normal(nx, ny, nz)
    mesh_Position(x2, y2, z2)
    mesh_TexCoord(0, LU, LV)
    mesh_AdvanceVertex()

    mesh_Normal(nx, ny, nz)
    mesh_Position(x3, y3, z3)
    mesh_TexCoord(0, LU, LV)
    mesh_AdvanceVertex()

    mesh_Normal(nx, ny, nz)
    mesh_Position(x4, y4, z4)
    mesh_TexCoord(0, LU, LV)
    mesh_AdvanceVertex()
end

local CULLING = function(VOXELS, x, y, z)
    return not VOXELS[x * KEYY + y * KEYZ + z]
end -- not -> ! :< быстротень требует жертв

local ADDVOX = function(VOXELS, IS, SIZE, SSIZE, x, y, z)
    local XA, XB = x - SSIZE, x + SSIZE
    local YA, YB = y - SSIZE, y + SSIZE
    local ZA, ZB = z - SSIZE, z + SSIZE

    local IXYZ = bit_lshift(math_floor(x * IS + 0.5), KEYYLOG) + bit_lshift(math_floor(y * IS + 0.5), KEYZLOG) + math_floor(z * IS + 0.5)

    local ADD = 0
    if not VOXELS[IXYZ + 1] then MESHFACE(XA, YB, ZB, XB, YB, ZB, XB, YA, ZB, XA, YA, ZB, 0, 0, 1) ADD = ADD + 4 end
    if not VOXELS[IXYZ - 1] then MESHFACE(XA, YA, ZA, XB, YA, ZA, XB, YB, ZA, XA, YB, ZA, 0, 0, -1) ADD = ADD + 4 end
    if not VOXELS[IXYZ + KEYZ] then MESHFACE(XA, YB, ZA, XB, YB, ZA, XB, YB, ZB, XA, YB, ZB, 0, 1, 0) ADD = ADD + 4 end
    if not VOXELS[IXYZ - KEYZ] then MESHFACE(XA, YA, ZA, XA, YA, ZB, XB, YA, ZB, XB, YA, ZA, 0, -1, 0) ADD = ADD + 4 end
    if not VOXELS[IXYZ + KEYY] then MESHFACE(XB, YA, ZA, XB, YA, ZB, XB, YB, ZB, XB, YB, ZA, 1, 0, 0) ADD = ADD + 4 end
    if not VOXELS[IXYZ - KEYY] then MESHFACE(XA, YA, ZA, XA, YB, ZA, XA, YB, ZB, XA, YA, ZB, -1, 0, 0) ADD = ADD + 4 end
    return ADD
end

function ENT:Initialize()

    local TBL = GetTable(self)
    local PARTED = self:GetNW2Bool("PARTED")
    TBL.ENTINDEX = self:EntIndex()

    local SIZE = self:GetVoxelSize() or 1
    local HS = bit_rshift(SIZE, 1)

    local MASK = 0

    if not PARTED then
        for i = 0, self:GetNumBodyGroups() - 1 do
            MASK = MASK + bit_lshift(self:GetBodygroup(i), i * 4)
        end
    end

    local MODELMESH = util.GetModelMeshes(self:GetModel(), 0, MASK)
    if not MODELMESH then return end

    local COORDS, COORDSUV, VOXELS = {}, {}, {}
    local CLEN, UVLEN = 0, 0

    if not PARTED then
        local MAT = self:GetMaterial()
        local SKIN = self:GetSkin()
        local MATS = self:GetMaterials()
        TBL.VOXMAT = MAT ~= "" and Material(MAT) or Material(MATS[SKIN + 1] or MATS[1])
    end

    local IS = 1 / SIZE
    TBL.IS = IS

    if not PARTED then
        --local START = SysTime()
        local COEFX, COEFY, COEFZ = self:GetCoefXResize(), self:GetCoefYResize(), self:GetCoefZResize()
        local MINOBB, MAXOBB = self:GetRenderBounds()
        self:SetRenderBounds(MINOBB, Vector(MAXOBB.x * COEFX, MAXOBB.y * COEFY, MAXOBB.z * COEFZ))

        local MINX, MAXX, MINY, MAXY, MINZ, MAXZ
        for i = 1, #MODELMESH do
            local TRI = MODELMESH[i].triangles
            local TRILEN = #TRI
            for j = 1, TRILEN, 3 do
                local V1, V2, V3 = TRI[j], TRI[j + 1], TRI[j + 2]
                local V1P, V2P, V3P = V1.pos, V2.pos, V3.pos -- V1.pos * self:GetBlaBlaPropSize ... V2.pos *

                local V1V, V2V, V3V = V1.v, V2.v, V3.v
                local V1U, V2U, V3U = V1.u, V2.u, V3.u

                local V1x, V1y, V1z = V1P.x * COEFX, V1P.y * COEFY, V1P.z * COEFZ
                local V2x, V2y, V2z = V2P.x * COEFX, V2P.y * COEFY, V2P.z * COEFZ
                local V3x, V3y, V3z = V3P.x * COEFX, V3P.y * COEFY, V3P.z * COEFZ

                MINX, MAXX = SNAP(math_min(V1x, V2x, V3x), SIZE), SNAP2(math_max(V1x, V2x, V3x), SIZE)
                MINY, MAXY = SNAP(math_min(V1y, V2y, V3y), SIZE), SNAP2(math_max(V1y, V2y, V3y), SIZE)
                MINZ, MAXZ = SNAP(math_min(V1z, V2z, V3z), SIZE), SNAP2(math_max(V1z, V2z, V3z), SIZE)

                local NX, NY, NZ = CROSS(
                    V2x - V1x, V2y - V1y, V2z - V1z,
                    V3x - V1x, V3y - V1y, V3z - V1z
                )
                NX, NY, NZ = NORMALIZE(NX, NY, NZ)

                for x = MINX, MAXX, SIZE do
                    local IX = math_floor(x * IS + 0.5)
                    local KEYYL = bit_lshift(IX, KEYYLOG)
                    local V_1 = (x - V1x) * NX
                    for y = MINY, MAXY, SIZE do
                        local IY = math_floor(y * IS + 0.5)
                        local KEYZL = bit_lshift(IY, KEYZLOG)
                        local V_2 = (y - V1y) * NY
                        for z = MINZ, MAXZ, SIZE do
                            local IZ = math_floor(z * IS + 0.5)
                            local K = KEYYL + KEYZL + IZ
                            if VOXELS[K] then continue end

                            local DIST = V_1 + V_2 + (z - V1z) * NZ
                            if math_abs(DIST) > SIZE then continue end

                            local PX, PY, PZ = x - NX * DIST, y - NY * DIST, z - NZ * DIST
                            local B, U, V = BARYUV(PX, PY, PZ, V1x, V1y, V1z, V1U, V1V, V2x, V2y, V2z, V2U, V2V, V3x, V3y, V3z, V3U, V3V)
                            if not B then continue end

                            VOXELS[K] = true

                            CLEN = CLEN + 3
                            UVLEN = UVLEN + 2
                            COORDS[CLEN - 2], COORDS[CLEN - 1], COORDS[CLEN], COORDSUV[UVLEN - 1], COORDSUV[UVLEN] = x, y, z, U, V
                        end
                    end
                end
            end
        end
        TBL.COORDS, TBL.COORDSUV = COORDS, COORDSUV
        TBL.VOXELS = VOXELS
    end

    if PARTED then return end

    local SC = SIZE * CHUNK
    SC = 1/SC

    local CHUNKS, CHUNKIDX = {}, {}
    if not TBL.PARTED then
        local j = 1
        for i = 1, CLEN, 3 do
            local X, Y, Z, U, V = COORDS[i], COORDS[i + 1], COORDS[i + 2], COORDSUV[j], COORDSUV[j + 1]
            j = j + 2
            local CX, CY, CZ = math_floor(X * SC), math_floor(Y * SC), math_floor(Z * SC)
            local KEY = bit_lshift(CX, KEYYLOG) + bit_lshift(CY, KEYZLOG) + CZ

            local INDEX = CHUNKIDX[KEY]
            if not INDEX then
                INDEX = #CHUNKS + 1
                CHUNKS[INDEX] = { coords = {}, uvs = {} }
                CHUNKIDX[KEY] = INDEX
            end

            local CINDEX = CHUNKS[INDEX]
            local COORDS2, COORDSUV2 = CINDEX.coords, CINDEX.uvs
            local CI, UI = #COORDS2 + 1, #COORDSUV2 + 1
            COORDS2[CI], COORDS2[CI + 1], COORDS2[CI + 2], COORDSUV2[UI], COORDSUV2[UI + 1] = X, Y, Z, U, V
        end
        TBL.CHUNKS = CHUNKS
        TBL.CHUNKIDX = CHUNKIDX
    end

    local ALLMESHES, LALLMESHES = {}, 0

    local CHUNKD = {}
    local SSIZE = 0.5 * SIZE
    TBL.CORO = coroutine_create(function()
        for i = 1, #CHUNKS do
            local CHUNK = CHUNKS[i]
            local START = LALLMESHES + 1
            local MAIN = Mesh()
            mesh_Begin(MAIN, 7, MAX_TR)
                local COORDS, COORDSUV = CHUNK.coords, CHUNK.uvs
                local COORDSLEN = #COORDS
                local j = 1
                local VCOUNT = 0
                for k = 1, COORDSLEN, 3 do
                    LU, LV = COORDSUV[j], COORDSUV[j+1]
                    j = j + 2
                    local X, Y, Z = COORDS[k], COORDS[k+1], COORDS[k+2]
                    local VADD = ADDVOX(VOXELS, IS, SIZE, SSIZE, X, Y, Z)
                    if VCOUNT + VADD >= MAX_TR then
                        mesh_End()
                        LALLMESHES = LALLMESHES + 1
                        ALLMESHES[LALLMESHES] = MAIN
                        MAIN = Mesh()
                        mesh_Begin(MAIN, 7, MAX_TR)
                        VCOUNT = 0
                    end
                    VCOUNT = VCOUNT + VADD
                end
            mesh_End()
            LALLMESHES = LALLMESHES + 1
            ALLMESHES[LALLMESHES] = MAIN
            CHUNKD[i] = {start = START, count = LALLMESHES - START + 1}
            if i % 8 == 0 then coroutine_yield() end
        end
    end)

    TBL.ALLMESHES = ALLMESHES
    TBL.CHUNKD = CHUNKD
end

local CACHEMAT = {}
function ENT:OnRemove()
    local TBL = GetTable(self)

    local ALLMESHES = TBL.ALLMESHES
    if ALLMESHES then
        for i = 1, #ALLMESHES do
            local MESH = ALLMESHES[i]
            if MESH then MESH:Destroy() end
        end
    end

    local MATSTR = TBL.VOXMATSTR
    if MATSTR then CACHEMAT[MATSTR] = nil end
end

local NULLMAT = Matrix()
NULLMAT:SetScale(Vector(0,0,0))

local DRAWMESHES = function(a, b, c)
    cam_PushModel(a)
        for i = 1, b do
            local MESH = c[i]
            if MESH then MESH_Draw(MESH) end
        end
    cam_PopModel()
end

function ENT:Draw()
    local self = self
    local TBL = GetTable(self)
    local MESHES = TBL.ALLMESHES

    if not MESHES then return end

    local MESHESL = #MESHES

    -- SHITTY HACK TODO: CHANGEHACK https://wiki.facepunch.com/gmod/IMesh:Draw
    EnableMatrix(self, "RenderMultiply", NULLMAT)
    DrawModel(self)

    render_SetMaterial(TBL.VOXMAT)

    local MATRIX = GetWorldTransformMatrix(self)

    DRAWMESHES(MATRIX, MESHESL, MESHES)
    render_RenderFlashlights(function() DRAWMESHES(MATRIX, MESHESL, MESHES) end)
end

function ENT:Think()
    local TBL = GetTable(self)

    local CORO = TBL.CORO
    if CORO then
        if coroutine_status(CORO) ~= "dead" then
            local ok = coroutine_resume(CORO)
            if not ok then TBL.CORO = nil end
        else
            TBL.CORO = nil
        end
    end

    local FFCORO = TBL.FFCORO
    if FFCORO then
        if coroutine_status(FFCORO) ~= "dead" then
            local ok = coroutine_resume(FFCORO)
            if not ok then TBL.FFCORO = nil end
        else
            TBL.FFCORO = nil
        end
    end
end

-- Greedy meshing but.. convexes, 100~ Convexeees boxsss > 20~ idk :P
local HUGENUMNOTINF = 32767 --1e9
local net_Start, net_WriteUInt, net_WriteVector, net_WriteString, net_SendToServer = net.Start, net.WriteUInt, net.WriteVector, net.WriteString, net.SendToServer
local function VOXTOCONVEX(ent)
    local TBL = GetTable(ent)
    local VECCVX = TBL.VECCVX or {}
    local SIZE = ent:GetVoxelSize()
    local IS = 1/SIZE
    local CHUNKS = TBL.CHUNKS
    local CNVX, CCNVX = {}, 0
    local IDX = 0

    local PLUSMINUS = SIZE * 0.45

    local GROUPK, GROUPKLEN = {}, 0
    local GROUPL = {}

    for i = 1, #CHUNKS do
        local CH = CHUNKS[i]
        local CO = CH and CH.coords
        if CO then
            local CLEN = #CO
            if CLEN > 0 then
                local MINX, MINY, MINZ = CO[1], CO[2], CO[3]
                local MAXX, MAXY, MAXZ = MINX, MINY, MINZ
                do
                    for j = 4, CLEN, 3 do
                        local X, Y, Z = CO[j], CO[j+1], CO[j+2]
                        if X < MINX then MINX = X elseif X > MAXX then MAXX = X end
                        if Y < MINY then MINY = Y elseif Y > MAXY then MAXY = Y end
                        if Z < MINZ then MINZ = Z elseif Z > MAXZ then MAXZ = Z end
                    end
                end

                local W, H, D = bit_rshift(math_floor((MAXX - MINX) * IS + 0.5) + 1, 0), bit_rshift(math_floor((MAXY - MINY) * IS + 0.5) + 1, 0), bit_rshift(math_floor((MAXZ - MINZ) * IS + 0.5) + 1, 0)
                local SX, SY, SZ = bit_rshift(math_floor((MINX + PLUSMINUS) * IS + 0.5), 0), bit_rshift(math_floor((MINY + PLUSMINUS) * IS + 0.5), 0), bit_rshift(math_floor((MINZ + PLUSMINUS) * IS + 0.5), 0)

                local FOUND = 0
                do
                    for j = 1, GROUPKLEN do
                        local G = GROUPK[j]
                        if G[1] == W and G[2] == H and G[3] == D then FOUND = j break end
                    end
                end
                if FOUND == 0 then
                    GROUPKLEN = GROUPKLEN + 1
                    GROUPK[GROUPKLEN] = {W, H, D}
                    GROUPL[GROUPKLEN] = {}
                    FOUND = GROUPKLEN
                end

                local L = GROUPL[FOUND]
                L[#L + 1] = {sx=SX, sy=SY, sz=SZ}
            end
        end
    end

    local VOXCOLLS, VOXCOLLSLEN = {}, 0
    for i = 1, GROUPKLEN do
        local KEY = GROUPK[i]
        local W, H, D = KEY[1], KEY[2], KEY[3]
        local LIST = GROUPL[i]
        if #LIST == 0 then continue end

        local MINX, MINY, MINZ = HUGENUMNOTINF, HUGENUMNOTINF, HUGENUMNOTINF
        local MAXX, MAXY, MAXZ = -HUGENUMNOTINF, -HUGENUMNOTINF, -HUGENUMNOTINF
        do
            for j = 1, #LIST do
                local E = LIST[j]
                local SX, SY, SZ = E.sx, E.sy, E.sz
                if SX < MINX then MINX = SX end
                if SY < MINY then MINY = SY end
                if SZ < MINZ then MINZ = SZ end
                if SX > MAXX then MAXX = SX end
                if SY > MAXY then MAXY = SY end
                if SZ > MAXZ then MAXZ = SZ end
            end
        end

        local NX, NY, NZ = MAXX - MINX + 1, MAXY - MINY + 1, MAXZ - MINZ + 1
        if NX <= 0 or NY <= 0 or NZ <= 0 then continue end

        local GRID = {}
        do
            for j = 1, #LIST do
                local E = LIST[j]
                local ox, oy, oz = E.sx - MINX, E.sy - MINY, E.sz - MINZ
                GRID[ox + oy * NX + oz * NX * NY + 1] = true
            end
        end

        local Z = 0
        while Z < NZ do
            local Y = 0
            while Y < NY do
                local X = 0
                while X < NX do
                    local IDXG = X + Y * NX + Z * NX * NY + 1
                    if GRID[IDXG] then
                        local NXNY = NX * NY
                        local ZO = Z * NXNY
                        local YO = Y * NX + ZO

                        local MX = X
                        while MX + 1 < NX and GRID[(MX+1) + YO + 1] do MX = MX + 1 end

                        local MY = Y
                        local OK = true
                        while OK and MY + 1 < NY do
                            local YOM = (MY + 1) * NX + ZO
                            for SX = X, MX do
                                if not GRID[SX + YOM + 1] then OK = false break end
                            end
                            if OK then MY = MY + 1 end
                        end

                        local MZ = Z
                        OK = true
                        while OK and MZ + 1 < NZ do
                            local ZOM = (MZ + 1) * NXNY
                            for SY = Y, MY do
                                local YOM = SY * NX + ZOM
                                for SX = X, MX do
                                    if not GRID[SX + YOM + 1] then OK = false break end
                                end
                                if not OK then break end
                            end
                            if OK then MZ = MZ + 1 end
                        end

                        for ZZ = Z, MZ do
                            local ZO = ZZ * NXNY
                            for YY = Y, MY do
                                local YO = YY * NX + ZO
                                for XX = X, MX do
                                    GRID[XX + YO + 1] = true
                                end
                            end
                        end

                        VOXCOLLSLEN = VOXCOLLSLEN + 1
                        VOXCOLLS[VOXCOLLSLEN] = {
                            minx = (X + MINX) * SIZE, miny = (Y + MINY) * SIZE, minz = (Z + MINZ) * SIZE, 
                            maxx = (MX + MINX + W) * SIZE, maxy = (MY + MINY + H) * SIZE, maxz = (MZ + MINZ + D) * SIZE
                        }
                        X = MX + 1
                    else
                        X = X + 1
                    end
                end
                Y = Y + 1
            end
            Z = Z + 1
        end
    end

    if VOXCOLLSLEN == 0 then return {} end

    local TOL = SIZE * 2
    local MERGED = true
    while MERGED do
        MERGED = false
        local I = 1
        while I <= VOXCOLLSLEN do
            local A = VOXCOLLS[I]
            if not A then break end
            local J = I + 1
            local AAX, AAY, AAZ, ABX, ABY, ABZ = A.minx, A.miny, A.minz, A.maxx, A.maxy, A.maxz
            while J <= VOXCOLLSLEN do
                local B = VOXCOLLS[J]
                local BAX, BAY, BAZ, BBX, BBY, BBZ = B.minx, B.miny, B.minz, B.maxx, B.maxy, B.maxz
                local FMERGED = false
                if math_abs(AAY - BAY) <= TOL and math_abs(ABY - BBY) <= TOL and math_abs(AAZ - BAZ) <= TOL and math_abs(ABZ - BBZ) <= TOL then
                    if BAX <= ABX + TOL and BAX >= ABX - TOL or BAX <= BBX + TOL and BAX >= BBX - TOL then
                        A.minx = math_min(AAX,BAX)
                        A.maxx = math_max(ABX,BBX)
                        FMERGED = true
                    end
                elseif math_abs(BAX - BBX) <= TOL and math_abs(ABX - BBX) <= TOL and math_abs(AAZ - BAZ) <= TOL and math_abs(ABZ - BBZ) <= TOL then
                    if BAY <= ABY + TOL and BAY >= ABY - TOL or AAY <= BBY + TOL and AAY >= BBY - TOL then
                        A.miny = math_min(AAY,BAY)
                        A.maxy = math_max(ABY,BBY)
                        FMERGED = true
                    end
                elseif math_abs(BAX - BBX) <= TOL and math_abs(ABX - BBX) <= TOL and math_abs(AAY - BAY) <= TOL and math_abs(ABY - BBY) <= TOL then
                    if BAZ <= ABZ + TOL and BAZ >= ABZ - TOL or AAZ <= BBZ + TOL and AAZ >= BBZ - TOL then
                        A.minz = math_min(AAZ,BAZ)
                        A.maxz = math_max(ABZ,BBZ)
                        FMERGED = true
                    end
                end
                if FMERGED then
                    VOXCOLLS[J] = VOXCOLLS[VOXCOLLSLEN]
                    VOXCOLLS[VOXCOLLSLEN] = nil
                    VOXCOLLSLEN = VOXCOLLSLEN - 1
                    MERGED = true
                else
                    J = J + 1
                end
            end
            I = I + 1
        end
    end

    for i = 1, VOXCOLLSLEN do
        local B = VOXCOLLS[i]
        local AX, AY, AZ = B.minx, B.miny, B.minz
        local BX, BY, BZ = B.maxx, B.maxy, B.maxz
        local PTS = {}
        for j = 1, 8 do
            IDX = IDX + 1
            local v = VECCVX[IDX]
            if not v then
                v = Vector()
                VECCVX[IDX] = v
            end
            PTS[j] = v
        end
        SetUnpacked(PTS[1], AX, AY, AZ)
        SetUnpacked(PTS[2], BX, AY, AZ)
        SetUnpacked(PTS[3], BX, BY, AZ)
        SetUnpacked(PTS[4], AX, BY, AZ)
        SetUnpacked(PTS[5], AX, AY, BZ)
        SetUnpacked(PTS[6], BX, AY, BZ)
        SetUnpacked(PTS[7], BX, BY, BZ)
        SetUnpacked(PTS[8], AX, BY, BZ)
        CCNVX = CCNVX + 1
        CNVX[CCNVX] = PTS
    end

    if CCNVX == 0 then return {} end
    net_Start("VOX_COLLISION")
    net_WriteUInt(TBL.ENTINDEX, 13)
    net_WriteUInt(CCNVX, 16)
    for i = 1, CCNVX do
        local CNVXI = CNVX[i]
        for j = 1, 8 do net_WriteVector(CNVXI[j]) end
    end
    net_SendToServer()

    PhysicsInitMultiConvex(ent, CNVX)

    TBL.VECCVX = VECCVX
end

local function FLOODFILLBFS(ENT)
    local TBL = GetTable(ENT)
    local VOXELS, CHUNKS = TBL.VOXELS, TBL.CHUNKS

    local SIZE = ENT:GetVoxelSize()
    local SSIZE = 0.5 * SIZE
    local IS = 1 / SIZE

    local VIS, GEN = TBL.VIS or {}, (TBL.VISGEN or 0) + 1
    TBL.VIS, TBL.VISGEN = VIS, GEN

    local SX, SY, SZ, SMIN
    for i = 1, #CHUNKS do
        local C = CHUNKS[i].coords
        if C then
            for j = 1, #C, 3 do
                local Z = C[j + 2]
                if not SMIN or Z < SMIN then SMIN, SX, SY, SZ = Z, C[j], C[j + 1], Z end
            end
        end
    end

    if not SX then return end

    local SXI, SYI, SZI = math_floor(SX * IS + 0.5), math_floor(SY * IS + 0.5), math_floor(SZ * IS + 0.5)

    local QX, QY, QZ, HEAD, TAIL = {SXI}, {SYI}, {SZI}, 1, 1

    while HEAD <= TAIL do
        local IX, IY, IZ = QX[HEAD], QY[HEAD], QZ[HEAD]
        HEAD = HEAD + 1
        local KEY = bit_lshift(IX, KEYYLOG) + bit_lshift(IY, KEYZLOG) + IZ
        
        if VOXELS[KEY] and VIS[KEY] ~= GEN then
            VIS[KEY] = GEN
            QX[TAIL + 1], QY[TAIL + 1], QZ[TAIL + 1] = IX + 1, IY, IZ
            QX[TAIL + 2], QY[TAIL + 2], QZ[TAIL + 2] = IX - 1, IY, IZ
            QX[TAIL + 3], QY[TAIL + 3], QZ[TAIL + 3] = IX, IY + 1, IZ
            QX[TAIL + 4], QY[TAIL + 4], QZ[TAIL + 4] = IX, IY - 1, IZ
            QX[TAIL + 5], QY[TAIL + 5], QZ[TAIL + 5] = IX, IY, IZ + 1
            QX[TAIL + 6], QY[TAIL + 6], QZ[TAIL + 6] = IX, IY, IZ - 1
            TAIL = TAIL + 6
        end
        if HEAD % 25000 == 0 then coroutine_yield() end
    end

    local PARTS, PARTSI = {}, 0
    local CLEN, VLEN, ULEN, VLENP = 0, 0, 0, 0
    local FFV, FFC, FFUV = {}, {}, {}
    for i = 1, #CHUNKS do
        local CH, C, U, CHANGED = CHUNKS[i], CHUNKS[i].coords, CHUNKS[i].uvs, false
        if C then
            local WC, WU = 1, 1
            local j = 1
            do
                for i = 1, #C, 3 do
                    local X, Y, Z = C[i], C[i + 1], C[i + 2]
                    local UU, VV = U[j], U[j + 1]
                    j = j + 2
                    
                    local IX, IY, IZ = math_floor(X * IS + 0.5), math_floor(Y * IS + 0.5), math_floor(Z * IS + 0.5)
                    local KEY = bit_lshift(IX, KEYYLOG) + bit_lshift(IY, KEYZLOG) + IZ

                    VLENP = VLENP + 1

                    if VIS[KEY] == GEN then
                        if WC ~= i then C[WC], C[WC + 1], C[WC + 2] = X, Y, Z end
                        U[WU], U[WU + 1] = UU, VV
                        WC = WC + 3
                        WU = WU + 2
                    else
                        CHANGED = true
                        VLEN = VLEN + 1
                        FFV[VLEN] = KEY

                        CLEN = CLEN + 3
                        FFC[CLEN - 2], FFC[CLEN - 1], FFC[CLEN] = X, Y, Z

                        ULEN = ULEN + 2
                        FFUV[ULEN - 1], FFUV[ULEN] = UU, VV
                    end
                end
            end

            for k = WC, #C do C[k] = nil end
            for k = WU, #U do U[k] = nil end

            if CHANGED then
                PARTSI = PARTSI + 1
                PARTS[PARTSI] = i
            end
        end
    end
    TBL.FF_VOXELS = FFV
    TBL.FF_COORDS, TBL.FF_COORDSUV = FFC, FFUV

    if PARTSI == 0 then return end

    local D, ALLMESHES = TBL.CHUNKD, TBL.ALLMESHES
    
    local DLEN = #D
    local MESHES = {}
    for i = 1, PARTSI do
        local CHUNKI = PARTS[i]
        local CHUNK = CHUNKS[CHUNKI]
        local COORDS, COORDSUV = CHUNK.coords, CHUNK.uvs

        local INFO = D[CHUNKI]
        local START, COUNT = INFO.start, INFO.count

        local LALLMESHES = 0
        
        local MESH = Mesh()
        mesh_Begin(MESH, 7, MAX_TR)

        local j = 1
        local VCOUNT = 0
        for i = 1, #COORDS, 3 do
            LU, LV = COORDSUV[j], COORDSUV[j + 1]
            j = j + 2
            local VADD = ADDVOX(VOXELS, IS, SIZE, SSIZE, COORDS[i], COORDS[i + 1], COORDS[i + 2])
            if VCOUNT + VADD >= MAX_TR then
                mesh_End()
                LALLMESHES = LALLMESHES + 1
                MESHES[LALLMESHES] = MESH
                MESH = Mesh()
                mesh_Begin(MESH, 7, MAX_TR)
                VCOUNT = 0
            end
            VCOUNT = VCOUNT + VADD
        end

        mesh_End()
        LALLMESHES = LALLMESHES + 1
        MESHES[LALLMESHES] = MESH

        local MINUS = LALLMESHES - COUNT
        if MINUS ~= 0 then
            local LAST = #ALLMESHES
            if MINUS > 0 then
                for i = LAST, START + COUNT, -1 do
                    ALLMESHES[i + MINUS] = ALLMESHES[i]
                end
            else
                for i = START + COUNT, LAST do
                    ALLMESHES[i + MINUS] = ALLMESHES[i]
                end
                for i = LAST + MINUS + 1, LAST do
                    ALLMESHES[i] = nil
                end
            end

            for i = CHUNKI + 1, DLEN do
                local DD = D[i]
                DD.start = DD.start + MINUS
            end
        end

        for i = 1, LALLMESHES do
            ALLMESHES[START + i - 1] = MESHES[i]
        end

        INFO.start, INFO.count = START, LALLMESHES
    end
    TBL.ALLMESHES = ALLMESHES

    if VLEN < 12 then return end
    net_Start("VOX_PARTSV")
        net_WriteString(ENT:GetModel())
        net_WriteVector(ENT:GetPos())
        net.WriteAngle(ENT:GetAngles())
        net_WriteUInt(TBL.ENTINDEX, 13)
        net_WriteUInt(VLEN, 32)
        net_WriteUInt(VLENP, 32)
    net_SendToServer()

    if not ENT:GetConvexGen() then return end
    VOXTOCONVEX(ENT)
end

-- LAZYTOWN! REWRITE SHIT REWRITE SHIT REWRITE SHIT
--Понадеюсь что нетворкинг жесткий НЕНУЖЕН, все таки шум, все таки один сид, одна и та же дырочка ДЛЯ ВСЕХ КЛИЕНТОВ!!!!!!!!!!!!!!!!!!
local MAXENTS = 75
local function DESTROYVOX(ent, pos, radius, normal)
    local TBL = GetTable(ent)
    if TBL.CORO then return end
    --if TBL.FFCORO then return end

    local SIZE = ent:GetVoxelSize()
    local IS = 1/SIZE
    local SSIZE = 0.5 * SIZE
    local VOXELS, CHUNKS, VOXMAT, D, ALLMESHES, CHUNKIDX = TBL.VOXELS, TBL.CHUNKS, TBL.VOXMAT, TBL.CHUNKD, TBL.ALLMESHES, TBL.CHUNKIDX
    local SIMPLEXC = TBL.SIMPLEXFAST
    local ENTCOUNT = 0
    local ENTVEC, ENTVEL = vector_origin, -ent:GetVelocity() * 0.1
    local CURTIME = CurTime()

    if radius > 25 then util.ScreenShake(ENT_LocalToWorld(ent, pos), radius * 0.1, 5, 1, 50, true) end

    local SC = SIZE * CHUNK
    SC = 1 / SC

    local X, Y, Z = pos.x, pos.y, pos.z
    local MINX, MAXX = math_floor((X - radius) * SC), math_floor((X + radius) * SC)
    local MINY, MAXY = math_floor((Y - radius) * SC), math_floor((Y + radius) * SC)
    local MINZ, MAXZ = math_floor((Z - radius) * SC), math_floor((Z + radius) * SC)

    local SIMPLEXS = 1 / math_max(radius, SIZE)
    local PARTS, PARTSI = {}, 0
    local RR = radius * radius
    for x = MINX, MAXX do
        local BX = bit_lshift(x, KEYYLOG)
        for y = MINY, MAXY do
            local BXY = BX + bit_lshift(y, KEYZLOG)
            for z = MINZ, MAXZ do
                local INDEX = CHUNKIDX[BXY + z]
                if not INDEX then continue end

                local CHUNK = CHUNKS[INDEX]
                local COORDS, COORDSUV = CHUNK.coords, CHUNK.uvs
                local CLEN = #COORDS
                if CLEN == 0 then continue end

                local C, CU = 1, 1
                local j = 1
                local CHANGED = false
                for i = 1, CLEN, 3 do
                    local CX, CY, CZ = COORDS[i], COORDS[i + 1], COORDS[i + 2]
                    local U, V = COORDSUV[j], COORDSUV[j + 1]
                    j = j + 2
                    
                    local DX, DY, DZ = CX - X, CY - Y, CZ - Z
                    local DXYZ = DX * DX + DY * DY + DZ * DZ
                    if DXYZ > RR then
                        COORDS[C], COORDS[C + 1], COORDS[C + 2] = CX, CY, CZ
                        COORDSUV[CU], COORDSUV[CU+1] = U, V
                        C = C + 3
                        CU = CU + 2
                    else
                        local NCOEF = 0.5 + (NSIMPLEX(CX * SIMPLEXS, CY * SIMPLEXS, CZ * SIMPLEXS) + 1) * 0.25
                        if DXYZ > RR * NCOEF then
                            COORDS[C], COORDS[C + 1], COORDS[C + 2] = CX, CY, CZ
                            COORDSUV[CU], COORDSUV[CU+1] = U, V
                            C = C + 3
                            CU = CU + 2
                        else
                            VOXELS[bit_lshift(math_floor(CX * IS + 0.5), KEYYLOG) + bit_lshift(math_floor(CY * IS + 0.5), KEYZLOG) + math_floor(CZ * IS + 0.5)] = nil
                            CHANGED = true
                        end
                    end
                end

                for k = C, CLEN do COORDS[k] = nil end
                for k = CU, #COORDSUV do COORDSUV[k] = nil end

                if CHANGED then
                    PARTSI = PARTSI + 1
                    PARTS[PARTSI] = INDEX
                end
            end
        end
    end

    TBL.CORO = coroutine_create(function()
        local DLEN = #D
        local AMESHESLEN = #ALLMESHES
        for i = 1, PARTSI do
            local CHUNKI = PARTS[i]
            local CHUNK = CHUNKS[CHUNKI]
            local COORDS, COORDSUV = CHUNK.coords, CHUNK.uvs

            local INFO = D[CHUNKI]
            local START, COUNT = INFO.start, INFO.count

            local MESHES = {}
            local LALLMESHES = 0

            local MESH = Mesh()
            mesh_Begin(MESH, 7, MAX_TR)

            local j = 1
            local VCOUNT = 0
            for i = 1, #COORDS, 3 do
                LU, LV = COORDSUV[j], COORDSUV[j + 1]
                j = j + 2
                local VADD = ADDVOX(VOXELS, IS, SIZE, SSIZE, COORDS[i], COORDS[i + 1], COORDS[i + 2])
                if VCOUNT + VADD >= MAX_TR then
                    mesh_End()
                    LALLMESHES = LALLMESHES + 1
                    MESHES[LALLMESHES] = MESH
                    MESH = Mesh()
                    mesh_Begin(MESH, 7, MAX_TR)
                    VCOUNT = 0
                end
                VCOUNT = VCOUNT + VADD
            end
            mesh_End()
            LALLMESHES = LALLMESHES + 1
            MESHES[LALLMESHES] = MESH

            local MINUS = LALLMESHES - COUNT
            if MINUS ~= 0 then
                local LAST = #ALLMESHES
                if MINUS > 0 then
                    for i = LAST, START + COUNT, -1 do
                        ALLMESHES[i + MINUS] = ALLMESHES[i]
                    end
                else
                    for i = START + COUNT, LAST do
                        ALLMESHES[i + MINUS] = ALLMESHES[i]
                    end
                    for i = LAST + MINUS + 1, LAST do
                        ALLMESHES[i] = nil
                    end
                end

                for j = CHUNKI + 1, DLEN do
                    local DD = D[j]
                    DD.start = DD.start + MINUS
                end
            end

            for i = 1, LALLMESHES do
                ALLMESHES[START + i - 1] = MESHES[i]
            end

            INFO.start, INFO.count = START, LALLMESHES
            if i % 1000 then coroutine_yield() end
        end

        TBL.ALLMESHES = ALLMESHES
        TBL.CHUNKD = D

        if ent:GetFloodFill() then
            local FFCORO = TBL.FFCORO
            if not FFCORO or coroutine_status(FFCORO) == "dead" then
                TBL.FFCORO = coroutine_create(function()
                    FLOODFILLBFS(ent)
                end)
            end
        end

        if not ent:GetConvexGen() then return end
        VOXTOCONVEX(ent)
        TBL.CORO = nil
    end)
end

local Entity = Entity
net.Receive("VOX_DESTRUCTION",function()
    local ENT = Entity(net_ReadUInt(13))
    local PPOS = net_ReadVector()
    local POS = ENT:WorldToLocal(PPOS)
    local NORMAL = net_ReadVector()
    local TBL = GetTable(ENT)
    local DMG = net_ReadFloat() or ENT:GetDmgCoef()

    /*local HITPOSES = TBL.HITPOSES
    HITPOSES[#HITPOSES+1]=POS*/

    DESTROYVOX(ENT, POS - NORMAL, DMG, NORMAL)

    local ED = EffectData()
    ED:SetOrigin(PPOS)
    ED:SetNormal(NORMAL * 5)
    ED:SetScale(DMG)
    util.Effect("teardown_dust", ED)
end)

net.Receive("VOX_DETOURMAT", function()
    local ENT = Entity(net_ReadUInt(13))
    local STR = net_ReadString()
    local TBL = GetTable(ENT)
    if TBL.IsTD then
        local M = CACHEMAT[STR]
        if not M then
            M = Material(STR)
            CACHEMAT[STR] = M
        end
        TBL.VOXMAT, TBL.VOXMATSTR = M, STR
    end
end)

net.Receive("VOX_PARTCL", function()
    local ENT, PENT = Entity(net_ReadUInt(13)), Entity(net_ReadUInt(13))
    local TBL, PTBL = GetTable(ENT), GetTable(PENT)
    if not TBL then return end

    local SIZE = PENT:GetVoxelSize() or 1
    local SC = SIZE * CHUNK
    SC = 1/SC

    local COORDS, COORDSUV = PTBL.FF_COORDS, PTBL.FF_COORDSUV
    TBL.COORDS, TBL.COORDSUV = COORDS, COORDSUV
    local FFVOXELS = PTBL.FF_VOXELS
    local VOXELS = {}
    for i = 1, #FFVOXELS do
        VOXELS[FFVOXELS[i]] = true
    end
    TBL.VOXELS = VOXELS

    local IS = PTBL.IS
    TBL.IS = IS
    TBL.VOXMAT = PTBL.VOXMAT

    local CHUNKS, CHUNKIDX = {}, {}
    local j = 1
    for i = 1, #COORDS, 3 do
        local X, Y, Z, U, V = COORDS[i], COORDS[i + 1], COORDS[i + 2], COORDSUV[j], COORDSUV[j + 1]
        j = j + 2
        local CX, CY, CZ = math_floor(X * SC), math_floor(Y * SC), math_floor(Z * SC)
        local KEY = CX * KEYY + CY * KEYZ + CZ

        local INDEX = CHUNKIDX[KEY]
        if not INDEX then
            INDEX = #CHUNKS + 1
            CHUNKS[INDEX] = { coords = {}, uvs = {} }
            CHUNKIDX[KEY] = INDEX
        end

        local CINDEX = CHUNKS[INDEX]
        local COORDS2, COORDSUV2 = CINDEX.coords, CINDEX.uvs
        local CI, UI = #COORDS2 + 1, #COORDSUV2 + 1
        COORDS2[CI], COORDS2[CI + 1], COORDS2[CI + 2], COORDSUV2[UI], COORDSUV2[UI + 1] = X, Y, Z, U, V
    end
    TBL.CHUNKS = CHUNKS
    TBL.CHUNKIDX = CHUNKIDX

    local ALLMESHES = {}
    local LALLMESHES = 0

    local CHUNKD = {}
    local SSIZE = 0.5 * SIZE
    -- BLYAT, PTBL.FF_ALLMESHES MUSTHAVE !!!!
    TBL.CORO = coroutine_create(function()
        for i = 1, #CHUNKS do
            local CHUNK = CHUNKS[i]
            local START = LALLMESHES + 1
            local MAIN = Mesh()
            mesh_Begin(MAIN, 7, MAX_TR)
                local COORDS, COORDSUV = CHUNK.coords, CHUNK.uvs
                local COORDSLEN = #COORDS
                local j = 1
                local VCOUNT = 0
                for k = 1, COORDSLEN, 3 do
                    LU, LV = COORDSUV[j], COORDSUV[j+1]
                    j = j + 2
                    local VADD = ADDVOX(VOXELS, IS, SIZE, SSIZE, COORDS[k], COORDS[k+1], COORDS[k+2])
                    if VCOUNT + VADD >= MAX_TR then
                        mesh_End()
                        LALLMESHES = LALLMESHES + 1
                        ALLMESHES[LALLMESHES] = MAIN
                        MAIN = Mesh()
                        mesh_Begin(MAIN, 7, MAX_TR)
                        VCOUNT = 0
                    end
                    VCOUNT = VCOUNT + VADD
                end
            mesh_End()
            LALLMESHES = LALLMESHES + 1
            ALLMESHES[LALLMESHES] = MAIN
            CHUNKD[i] = {start = START, count = LALLMESHES - START + 1}
            if i % 8 == 0 then coroutine_yield() end
        end
    end)

    TBL.ALLMESHES = ALLMESHES
    TBL.CHUNKD = CHUNKD

    net_Start("VOX_PARTSPAWN")
        net_WriteUInt(ENT:EntIndex(), 13)
    net_SendToServer()

    VOXTOCONVEX(ENT)
    TBL.FFCORO = coroutine_create(function()
        FLOODFILLBFS(ENT)
    end)
end)

ENT.ImpactTrace = function() return true end
ENT.DestroyVOX = DESTROYVOX
ENT.CollisionVOX = VOXTOCONVEX
ENT.BFS = FLOODFILLBFS