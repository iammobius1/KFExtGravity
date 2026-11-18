// SPDX-License-Identifier: GPL-3.0-only
class LandingRules extends GameRules;

var GravityWaves Host;

function int NetDamage(int OriginalDamage, int Damage, Pawn Injured, Pawn InstigatedBy,
                       vector HitLocation, out vector Momentum, class<DamageType> DamageType)
{
    local FlightPilot Pilot;
    Damage = Super.NetDamage(OriginalDamage,Damage,Injured,InstigatedBy,HitLocation,Momentum,DamageType);
    if (DamageType == class'Fell' && Host != None && KFHumanPawn(Injured) != None)
    {
        Pilot = Host.PilotFor(Injured);
        if (Pilot != None && Pilot.ConsumeFall()) return 0;
    }
    return Damage;
}

defaultproperties
{
    RemoteRole=ROLE_None
    bAlwaysRelevant=False
}
