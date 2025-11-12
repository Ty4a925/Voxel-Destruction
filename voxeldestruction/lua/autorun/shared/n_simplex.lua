local math_random = math.random
local math_floor = math.floor
local bit_band = bit.band

local GX = {
    1,-1, 1,-1, 1,-1, 1,-1,
    0, 0, 0, 0, 1,-1, 1,-1
}
local GY = {
    1, 1,-1,-1, 0, 0, 0, 0,
    1,-1, 1,-1, 1, 1,-1,-1
}
local GZ = {
    0, 0, 0, 0, 1, 1,-1,-1,
    1, 1,-1,-1, 0, 0, 0, 0
}

local SEED = 1337
local SS = 1 / 4294967296
SEED = ((1664525 * SEED + 1013904223) % 4294967296) * SS

local PERM = {}
do
    local P = {}
    local s = SEED * 4294967296
    for i = 0, 255 do
        P[i] = math_floor((s % 4294967296) * SS * 256)
        s = (1664525 * s + 1013904223) % 4294967296
    end
    for i = 0, 511 do
        PERM[i] = P[bit_band(i, 255)]
    end
end

local SQRT3 = 1.7320508075688772
local F2 = 0.5 * (SQRT3 - 1)
local G2 = (3 - SQRT3) / 6

local function NSIMPLEX(X, Y)
    local S = (X + Y) * F2
    local I = math_floor(X + S)
    local J = math_floor(Y + S)
    local T = (I + J) * G2
    local X0 = X - (I - T)
    local Y0 = Y - (J - T)
    local I1, J1
    if X0 > Y0 then I1, J1 = 1, 0 else I1, J1 = 0, 1 end
    local X1 = X0 - I1 + G2
    local Y1 = Y0 - J1 + G2
    local X2 = X0 - 1 + 2 * G2
    local Y2 = Y0 - 1 + 2 * G2
    local II = bit_band(I, 255)
    local JJ = bit_band(J, 255)
    local GI0 = PERM[II + PERM[JJ]] % 8 + 1
    local GI1 = PERM[II + I1 + PERM[JJ + J1]] % 8 + 1
    local GI2 = PERM[II + 1 + PERM[JJ + 1]] % 8 + 1
    local N0, N1, N2 = 0, 0, 0
    local T0 = 0.5 - X0*X0 - Y0*Y0
    if T0 >= 0 then T0 = T0*T0 N0 = T0*T0*(GX[GI0]*X0 + GY[GI0]*Y0) end
    local T1 = 0.5 - X1*X1 - Y1*Y1
    if T1 >= 0 then T1 = T1*T1 N1 = T1*T1*(GX[GI1]*X1 + GY[GI1]*Y1) end
    local T2 = 0.5 - X2*X2 - Y2*Y2
    if T2 >= 0 then T2 = T2*T2 N2 = T2*T2*(GX[GI2]*X2 + GY[GI2]*Y2) end
    return 70 * (N0 + N1 + N2)
end

local F3 = 1 / 3
local G3 = 1 / 6

local G32, G33 = G3 * 2, G3 * 3

local function NSIMPLEX3D(X, Y, Z)
    local S = (X + Y + Z) * F3
    local I, J, K = math_floor(X + S), math_floor(Y + S), math_floor(Z + S)
    local T = (I + J + K) * G3
    local X0 = X - (I - T)
    local Y0 = Y - (J - T)
    local Z0 = Z - (K - T)
    local I1, J1, K1, I2, J2, K2
    if X0 >= Y0 then
        if Y0 >= Z0 then I1,J1,K1,I2,J2,K2=1,0,0,1,1,0
        elseif X0 >= Z0 then I1,J1,K1,I2,J2,K2=1,0,0,1,0,1
        else I1,J1,K1,I2,J2,K2=0,0,1,1,0,1 end
    else
        if Y0 < Z0 then I1,J1,K1,I2,J2,K2=0,0,1,0,1,1
        elseif X0 < Z0 then I1,J1,K1,I2,J2,K2=0,1,0,0,1,1
        else I1,J1,K1,I2,J2,K2=0,1,0,1,1,0 end
    end
    local X1, Y1, Z1 = X0 - I1 + G3, Y0 - J1 + G3, Z0 - K1 + G3
    local X2, Y2, Z2 = X0 - I2 + G32, Y0 - J2 + G32, Z0 - K2 + G32
    local X3, Y3, Z3 = X0 - 1 + G33, Y0 - 1 + G33, Z0 - 1 + G33
    local II, JJ, KK = bit_band(I, 255), bit_band(J, 255), bit_band(K, 255)
    local GI0 = PERM[II + PERM[JJ + PERM[KK]]] % 16 + 1
    local GI1 = PERM[II + I1 + PERM[JJ + J1 + PERM[KK + K1]]] % 16 + 1
    local GI2 = PERM[II + I2 + PERM[JJ + J2 + PERM[KK + K2]]] % 16 + 1
    local GI3 = PERM[II + 1 + PERM[JJ + 1 + PERM[KK + 1]]] % 16 + 1
    local N0, N1, N2, N3 = 0, 0, 0, 0
    local T0 = 0.6 - X0*X0 - Y0*Y0 - Z0*Z0
    if T0 >= 0 then T0 = T0*T0 N0 = T0*T0*(GX[GI0]*X0 + GY[GI0]*Y0 + GZ[GI0]*Z0) end
    local T1 = 0.6 - X1*X1 - Y1*Y1 - Z1*Z1
    if T1 >= 0 then T1 = T1*T1 N1 = T1*T1*(GX[GI1]*X1 + GY[GI1]*Y1 + GZ[GI1]*Z1) end
    local T2 = 0.6 - X2*X2 - Y2*Y2 - Z2*Z2
    if T2 >= 0 then T2 = T2*T2 N2 = T2*T2*(GX[GI2]*X2 + GY[GI2]*Y2 + GZ[GI2]*Z2) end
    local T3 = 0.6 - X3*X3 - Y3*Y3 - Z3*Z3
    if T3 >= 0 then T3 = T3*T3 N3 = T3*T3*(GX[GI3]*X3 + GY[GI3]*Y3 + GZ[GI3]*Z3) end
    return 32 * (N0 + N1 + N2 + N3)
end

return { simplex = NSIMPLEX3D }