// SPDX-License-Identifier: GPL-3.0-only
// One authority-only record per living player pawn, discarded across lives.
class FlightPilot extends Info;

var KFHumanPawn Human;
var PlayerController PC;
var bool OwnsFlight, HasGround, ProtectDescent, ExitPending;
var vector LastGround;
var float ExitAt;
var string ExitPolicy;

function bool StillPossessed()
{
    return Human != None && Human.Health > 0 && PC != None && PC.Pawn == Human && Human.Controller == PC;
}

function ForgetGround()
{
    HasGround = false;
}

function bool FloorBelow(vector Start, float Depth, out vector Destination)
{
    local Actor FloorActor;
    local vector Extent, Hit, Normal;
    Extent.X = Human.CollisionRadius;
    Extent.Y = Extent.X;
    Extent.Z = 1;
    FloorActor = Human.Trace(Hit,Normal,Start - vect(0,0,1)*Depth,Start,true,Extent);
    if (FloorActor == None || !FloorActor.bWorldGeometry || Normal.Z < MINFLOORZ) return false;
    Destination = Hit + vect(0,0,1)*(Human.CollisionHeight+2);
    return true;
}

function bool ClearLanding(vector Destination)
{
    local Pawn Other;
    local PhysicsVolume V;
    local vector Bottom, Top, Extent, Hit, Normal;
    // Sample the actual destination's zone as well as its active physics volume.
    if (!SetLocation(Destination) || Region.Zone == None) return false;
    Bottom = Destination - vect(0,0,1)*Human.CollisionHeight;
    if (Bottom.Z <= Region.Zone.KillZ) return false;
    Top = Destination + vect(0,0,1)*Human.CollisionHeight;
    V = Level.GetPhysicsVolume(Bottom);
    if (!SafeVolume(V)) return false;
    V = Level.GetPhysicsVolume(Destination);
    if (!SafeVolume(V)) return false;
    V = Level.GetPhysicsVolume(Top);
    if (!SafeVolume(V)) return false;
    Extent.X = Human.CollisionRadius;
    Extent.Y = Extent.X;
    Extent.Z = 1;
    if (Human.Trace(Hit,Normal,Top,Bottom,true,Extent) != None) return false;
    foreach Human.CollidingActors(class'Pawn',Other,Human.CollisionHeight+Human.CollisionRadius+256,Destination)
        if (Other != Human && Abs(Other.Location.Z-Destination.Z) < Other.CollisionHeight+Human.CollisionHeight
            && VSize((Other.Location-Destination)*vect(1,1,0)) < Other.CollisionRadius+Human.CollisionRadius)
            return false;
    return true;
}

function bool SafeVolume(PhysicsVolume V)
{
    return V != None && !V.bPainCausing && !V.bDestructive && !V.bWaterVolume;
}

function bool LandAt(vector Start, float Depth)
{
    local vector Destination;
    if (!FloorBelow(Start,Depth,Destination) || !ClearLanding(Destination)) return false;
    if (!Human.SetLocation(Destination)) return false;
    Human.Velocity = vect(0,0,0);
    Human.Acceleration = vect(0,0,0);
    PC.ClientSetLocation(Human.Location,PC.Rotation);
    return true;
}

function EndFlight(string Policy)
{
    local vector Ground;
    local bool Supported, Moved;
    OwnsFlight = false;
    ExitPending = false;
    if (!PC.IsInState('PlayerFlying')) return;
    Supported = FloorBelow(Human.Location,Human.CollisionHeight+5,Ground);
    if (!Supported && (Policy ~= "Teleport"))
    {
        Moved = LandAt(Human.Location,65536);
        if (!Moved && HasGround)
            Moved = LandAt(LastGround + vect(0,0,8),Human.CollisionHeight+20);
    }
    ProtectDescent = !Supported && !Moved && !(Policy ~= "Fall");
    if (Human.PhysicsVolume.bWaterVolume)
    {
        ProtectDescent = false;
        Human.SetPhysics(PHYS_Swimming);
        PC.GotoState(Human.WaterMovementState);
        PC.ClientGotoState(Human.WaterMovementState,'Begin');
    }
    else
    {
        Human.SetPhysics(PHYS_Falling);
        PC.GotoState(Human.LandMovementState);
        PC.ClientGotoState(Human.LandMovementState,'Begin');
    }
    if (ProtectDescent) Enable('Tick');
}

function UpdateFlight(bool Wanted, string Policy, int Warning)
{
    local vector Ground;
    if (!OwnsFlight && Human.Physics == PHYS_Walking && Human.Base != None
        && Human.Base.bWorldGeometry && SafeVolume(Human.PhysicsVolume))
    {
        HasGround = true;
        LastGround = Human.Location;
    }
    else if (OwnsFlight && Abs(Human.Velocity.Z) < 10 && SafeVolume(Human.PhysicsVolume)
             && FloorBelow(Human.Location,Human.CollisionHeight+5,Ground))
    {
        HasGround = true;
        LastGround = Ground;
    }
    if (Wanted)
    {
        ExitPending = false;
        if (OwnsFlight && !PC.IsInState('PlayerFlying')) OwnsFlight = false;
        if (!OwnsFlight && PC.IsInState(Human.LandMovementState)
            && (Human.Physics == PHYS_Walking || Human.Physics == PHYS_Falling))
        {
            if (!HasGround && FloorBelow(Human.Location,Human.CollisionHeight+5,Ground))
            {
                HasGround = true;
                LastGround = Ground;
            }
            ProtectDescent = false;
            Disable('Tick');
            PC.GotoState('PlayerFlying');
            PC.ClientGotoState('PlayerFlying','Begin');
            OwnsFlight = true;
        }
    }
    else if (OwnsFlight)
    {
        if (!ExitPending)
        {
            ExitPending = true;
            ExitAt = Level.TimeSeconds + Warning;
            ExitPolicy = Policy;
            if (Warning > 0) PC.ClientMessage("Flight ends in " $ Warning $ " seconds.");
        }
        if (Warning == 0 || Level.TimeSeconds >= ExitAt) EndFlight(ExitPolicy);
    }
}

function bool ConsumeFall()
{
    if (!ProtectDescent || !StillPossessed()) return false;
    ProtectDescent = false;
    Disable('Tick');
    return true;
}

event PostBeginPlay()
{
    Super.PostBeginPlay();
    Disable('Tick');
}

event Tick(float Delta)
{
    // Fall damage is delivered during Landed. A harmless touchdown must also
    // consume protection before a later fall, even between policy timer polls.
    if (!StillPossessed() || Human.Physics != PHYS_Falling || Human.Base != None)
    {
        ProtectDescent = false;
        Disable('Tick');
    }
}

defaultproperties
{
    RemoteRole=ROLE_None
    bAlwaysRelevant=False
}
