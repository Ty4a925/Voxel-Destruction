DEFINE_BASECLASS( "base_anim" )

ENT.Type = "anim"
ENT.PrintName = "TearDown shit"
ENT.Author = "Ty4a"
ENT.Contact = "@ty4encia discord"
ENT.Instructions = "Do you have any ideas where I can use this?"
ENT.Spawnable = false
ENT.Editable = true

function ENT:SetupDataTables()
    self:NetworkVar( "Float", 0, "VoxelSize" )
    self:NetworkVar( "Float", 1, "DmgCoef", { KeyName = "dmgcoef", Edit = { type = "Float", min = 0.1, max = 100, title = "Destruction radius" } } )
    self:NetworkVar( "Bool", 0, "FloodFill", { KeyName = "floodfill", Edit = { type = "Bool", order = 3, title = "BFS 3D Flood Filling", category = "Others" } } )
    self:NetworkVar( "Bool", 1, "ConvexGen", { KeyName = "fizikavox", Edit = { type = "Bool", order = 4, title = "Simple Collision", category = "Others" } } )
    self:NetworkVar( "Float", 2, "CoefXResize" )
    self:NetworkVar( "Float", 3, "CoefYResize" )
    self:NetworkVar( "Float", 4, "CoefZResize" )

    if SERVER then
        self:SetVoxelSize(1)
        self:SetDmgCoef(5)
        self:SetFloodFill(true)
        self:SetConvexGen(true)

        self:SetCoefXResize(1)
        self:SetCoefYResize(1)
        self:SetCoefZResize(1)
    end
end