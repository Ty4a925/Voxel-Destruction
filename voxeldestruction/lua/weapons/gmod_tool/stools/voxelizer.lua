AddCSLuaFile()

local IsValid = IsValid

TOOL.Category = "Voxelizer"
TOOL.Name = "#tool.voxelizer.name"
TOOL.ClientConVar[ "res" ] = "1"
TOOL.ClientConVar[ "dmgcoef" ] = "15"
TOOL.ClientConVar[ "floodfill" ] = "1"
TOOL.ClientConVar[ "collision" ] = "1"
TOOL.ClientConVar[ "collisionspawn" ] = "1"
TOOL.ClientConVar[ "resize_x" ] = "1"
TOOL.ClientConVar[ "resize_y" ] = "1"
TOOL.ClientConVar[ "resize_z" ] = "1"

TOOL.Information = {
    { name = "left" }
}

if SERVER then
    util.AddNetworkString("COLLISIONSPAWN")
else
    -- спешка
    net.Receive("COLLISIONSPAWN", function()
        local ENT = net.ReadEntity()

        if not ENT.CollisionVOX then return end
        ENT:CollisionVOX(ENT)
    end)
end

local function VOXELIZE(ply, ent, bool, self)
    local dent = ents.Create("sent_voxelmain")

    dent:SetVoxelSize(self:GetClientNumber( "res", 1 ))
    dent:SetDmgCoef(self:GetClientNumber( "dmgcoef", 15 ))
    dent:SetFloodFill(self:GetClientBool( "floodfill", 1 ))
    dent:SetConvexGen(self:GetClientBool( "collision", 1 ))

    local X, Y, Z = self:GetClientNumber( "resize_x", 1 ), self:GetClientNumber( "resize_y", 1 ), self:GetClientNumber( "resize_z", 1 )
    dent:SetCoefXResize(X)
    dent:SetCoefYResize(Y)
    dent:SetCoefZResize(Z)

    dent:SetModel(ent:GetClass() == "prop_effect" and ent.AttachedEntity:GetModel() or ent:GetModel())
    dent:SetPos(ent:GetPos())
    dent:SetAngles(ent:GetAngles())
    dent:SetMaterial(ent:GetMaterial())
    dent:SetSkin(ent:GetSkin())
    dent:SetColor(ent:GetColor())
    for i = 0, ent:GetNumBodyGroups() - 1 do
        dent:SetBodygroup(i, ent:GetBodygroup(i))
    end
    dent:Spawn()

    local phys = ent:GetPhysicsObject()
    local phys1 = dent:GetPhysicsObject()

    if IsValid(phys1) and IsValid(phys) then
        phys1:SetMass(phys:GetMass())
        phys1:SetVelocity(phys:GetVelocity())
        phys1:AddAngleVelocity(phys:GetAngleVelocity())
        phys1:EnableMotion(phys:IsMotionEnabled())
        phys1:SetMaterial(phys:GetMaterial())
    end

    if self:GetClientBool( "collisionspawn", 1 ) then
        timer.Simple(0, function()
            net.Start("COLLISIONSPAWN")
                net.WriteEntity(dent)
            net.Broadcast()
        end)
    end

    undo.Create("prop")
        undo.AddEntity(dent)
        undo.SetPlayer(ply)
    undo.Finish()

    SafeRemoveEntity(ent)

    return dent
end

function TOOL:LeftClick(trace)
    local ent = trace.Entity
    if not IsValid(ent) or ent:IsPlayer() then return false end
    if ( CLIENT ) then return true end

    VOXELIZE(self:GetOwner(), ent, false, self)

    return true
end

function TOOL:Reload(trace)
    return false
end

local ConVarsDefault = TOOL:BuildConVarList()

local RIP = Color(100,0,0)
local HIGH = Color(255,0,0)
local MED = Color(255,155,0)
local LOW = Color(0,155,0)
local COLOR_BLACK = Color(150,150,150,255)
local COLOR_CUBE = Color(255,255,255,255)
local ID = 3438992111
local BUG_REP = "https://steamcommunity.com/workshop/filedetails/discussion/3438992111/603023934642803545/"

local MULTIPL = !game.SinglePlayer

local V86400 = 1 / 86400
function TOOL.BuildCPanel( CPanel )
    local vgui_Create = vgui.Create

    if MULTIPL then
        local HELPLABEL = vgui_Create( "DLabel", CPanel )
        HELPLABEL:SetText( "NO MULTIPLAYER SUPPORT :v" )
        HELPLABEL:SetTextColor(HIGH)
        HELPLABEL:DockMargin(0, 5, 0, 0)
        CPanel:AddItem(HELPLABEL)
    end

    CPanel:AddControl( "Header", { Description = "#tool.voxelizer.help" } )
    CPanel:ToolPresets( "voxelizer", ConVarsDefault )

	local SLIDER = CPanel:NumSlider( "#tool.voxelizer.res", "voxelizer_res", 0.1, 20, 1 )

    local HELPLABEL = vgui_Create( "DLabel", CPanel )
    HELPLABEL:SetText( "#tool.voxelizer.res_h" )
    HELPLABEL:SetHeight(35)
    HELPLABEL:DockMargin(0, -10, 0, 0)
    HELPLABEL:SetTextColor(COLOR_BLACK)
    CPanel:AddItem(HELPLABEL)

    local HELPLABEL = vgui_Create( "DLabel", CPanel )
    HELPLABEL:SetText( "Perfomance Impact: " )
    HELPLABEL:SetTextColor(HIGH)
    HELPLABEL:DockMargin(0, -10, 0, 0)
    CPanel:AddItem(HELPLABEL)

    local LASTVAL = SLIDER:GetValue()
    SLIDER.OnValueChanged = function(_, val)
        if val <= 0.1 then
            HELPLABEL:SetText("Performance Impact: EXTREME")
            HELPLABEL:SetTextColor(RIP)
        elseif val < 1 then
            HELPLABEL:SetText("Performance Impact: HIGH")
            HELPLABEL:SetTextColor(HIGH)
        elseif val <= 6 then
            HELPLABEL:SetText("Performance Impact: MEDIUM")
            HELPLABEL:SetTextColor(MED)
        else
            HELPLABEL:SetText("Performance Impact: LOW")
            HELPLABEL:SetTextColor(LOW)
        end
    end

    CPanel:NumSlider( "#tool.voxelizer.dmgcoef", "voxelizer_dmgcoef", 0.1, 100, 1 )

    local HELPLABEL = vgui_Create( "DLabel", CPanel )
    HELPLABEL:SetText( "#tool.voxelizer.dmgcoef_h" )
    HELPLABEL:SetHeight(15)
    HELPLABEL:DockMargin(0, -10, 0, 0)
    HELPLABEL:SetTextColor(COLOR_BLACK)
    CPanel:AddItem(HELPLABEL)

    local HELPLABEL = vgui_Create( "DLabel", CPanel )
    HELPLABEL:SetText( "Perfomance Impact: LOW" )
    HELPLABEL:SetTextColor(LOW)
    HELPLABEL:DockMargin(0, -10, 0, 0)
    CPanel:AddItem(HELPLABEL)

    CPanel:CheckBox( "#tool.voxelizer.floodfill", "voxelizer_floodfill" )

    local HELPLABEL = vgui_Create( "DLabel", CPanel )
    HELPLABEL:SetText( "#tool.voxelizer.floodfill_h" )
    HELPLABEL:SetHeight(15)
    HELPLABEL:DockMargin(0, -10, 0, 0)
    HELPLABEL:SetTextColor(COLOR_BLACK)
    CPanel:AddItem(HELPLABEL)

	local HELPLABEL = vgui_Create( "DLabel", CPanel )
    HELPLABEL:SetText( "Perfomance Impact: MEDIUM" )
    HELPLABEL:SetTextColor(MED)
    HELPLABEL:DockMargin(0, -10, 0, 0)
    CPanel:AddItem(HELPLABEL)

    local INFOBTN = vgui_Create("DButton", HELPLABEL)
    INFOBTN:Dock(RIGHT)
    INFOBTN:SetWide(18)
    INFOBTN:SetImage("icon16/help.png")
    INFOBTN.Paint = function() end
    CPanel:AddItem(HELPLABEL)

    local INFOPANEL = vgui_Create("DPanel", CPanel)
    INFOPANEL:SetTall(0)
    INFOPANEL:DockPadding(0,0,0,0)
    INFOPANEL.Paint = function() end

    local INFOIMG = vgui_Create("DImageButton", INFOPANEL)
    INFOIMG:Dock(FILL)
    INFOIMG:SetKeepAspect(true)
    INFOIMG:SetImage("vox/vox_bfs_demo")
    CPanel:AddItem(INFOPANEL)

    INFOIMG.DoClick = function()
        surface.PlaySound("npc/turret_floor/ping.wav")
    end

    local OPEN = false
    local TH = 256
    INFOBTN.DoClick = function()
        OPEN = !OPEN
        INFOPANEL:SizeTo(INFOPANEL:GetWide(), OPEN and TH or 0, 0.45, 0, nil)
        
        surface.PlaySound(OPEN and "vehicles/tank_turret_start1.wav" or "vehicles/tank_turret_stop1.wav")
    end

    CPanel:CheckBox( "#tool.voxelizer.collision", "voxelizer_collision" )

    local HELPLABEL = vgui_Create("DLabel", CPanel)
    HELPLABEL:SetText("#tool.voxelizer.collision_h")
    HELPLABEL:SetHeight(55)
    HELPLABEL:DockMargin(0, -10, 0, 0)
    HELPLABEL:SetTextColor(COLOR_BLACK)
    CPanel:AddItem(HELPLABEL)

	local HELPLABEL = vgui_Create("DLabel", CPanel)
    HELPLABEL:SetText("Perfomance Impact: HIGH")
    HELPLABEL:SetTextColor(HIGH)
    HELPLABEL:DockMargin(0, -10, 0, 0)
    CPanel:AddItem(HELPLABEL)

    CPanel:NumSlider( "Resize X", "voxelizer_resize_x", -50, 50, 1 )
    CPanel:NumSlider( "Resize Y", "voxelizer_resize_y", -50, 50, 1 )
    CPanel:NumSlider( "Resize Z", "voxelizer_resize_z", -50, 50, 1 )

    if ID then
        local COLLAPSE = vgui_Create("DCollapsibleCategory", CPanel)
        COLLAPSE:SetLabel("Addon Info")
        COLLAPSE:SetExpanded(false)
        CPanel:AddItem(COLLAPSE)

        local INFO = vgui_Create("DPanelList", COLLAPSE)
        INFO:SetAutoSize(true)
        INFO:EnableVerticalScrollbar(false)
        INFO:SetPadding(4)
        INFO:SetSpacing(4)
        COLLAPSE:SetContents(INFO)

        steamworks.FileInfo(ID, function(result)
            if not result or not IsValid(INFO) then return end

            local A = vgui_Create("DLabel")
            A:SetText("Addon by "..result.ownername)
            A:SetWrap(true)
            A:SetTextColor(COLOR_BLACK)
            INFO:AddItem(A)

            local A = vgui_Create("DLabel")
            A:SetText("Discord: @ty4encia")
            A:SetWrap(true)
            A:SetTextColor(COLOR_BLACK)
            INFO:AddItem(A)

            local A = vgui_Create("DLabel")
            A:SetText("Uploaded: "..os.date("%d.%m.%Y %H:%M", result.created))
            A:SetWrap(true)
            A:SetTextColor(COLOR_BLACK)
            INFO:AddItem(A)

            local UPDATED = result.updated
            local D = math.floor(os.difftime(os.time(), UPDATED) * V86400)
            local A = vgui_Create("DLabel")
            A:SetText("Updated: "..os.date("%d.%m.%Y %H:%M", UPDATED).." ("..D.." Days ago)")
            A:SetWrap(true)
            A:SetTextColor(COLOR_BLACK)
            INFO:AddItem(A)

            local A = vgui_Create("DLabel")
            A:SetText("Rating: "..math.Round(result.score*100).."% ("..result.up.."⯅ / "..result.down.."⯆)")
            A:SetWrap(true)
            A:SetTextColor(COLOR_BLACK)
            INFO:AddItem(A)

            local A = vgui_Create("DButton")
            A:SetText("Open Workshop")
            INFO:AddItem(A)
            A.DoClick = function(_)
                steamworks.ViewFile(ID)
            end

            local A = vgui_Create("DButton")
            A:SetText("Bug Report")
            INFO:AddItem(A)
            A.DoClick = function(_)
                gui.OpenURL(BUG_REP)
            end
        end)
    end

end