// SPDX-License-Identifier: GPL-3.0-only
class GravityWaves extends Mutator config(KFExtGravity);

var config string Selection, FixedPreset, PresetPool, VolumeTags, FlightExit;
var config int StandardGravity, MoonGravity, FlightGravity, LandingWarning;
var config bool bStandardFlight, bMoonFlight, bFlightFlight, bNormalTrader, bAnnounce;

struct VolumeSetting
{
    var PhysicsVolume Volume;
    var float OriginalZ;
    var bool Changed;
};
struct PadSetting
{
    var JumpPad Pad;
    var vector OriginalVelocity;
    var bool Changed;
};
var array<VolumeSetting> Volumes;
var array<PadSetting> Pads;
var array<FlightPilot> Pilots;
var KFGameType Game;
var LandingRules Rules;
var float OriginalDefault;
var bool Cached, DefaultChanged, WasCombat, WasBoss, WasEnded, WantFlight;
var int LastWave, MatchChoice;

static function FillPlayInfo(PlayInfo PI)
{
    local string Section, Choices;
    Super.FillPlayInfo(PI);
    Section = "Gravity and flight";
    Choices = "Standard;Standard;Moon;Moon;Flight;Flight";
    PI.AddSetting(Section,"Selection","Choose preset",0,0,"Select","Fixed;Fixed;Match;Random per match;Wave;Random per wave");
    PI.AddSetting(Section,"FixedPreset","Fixed preset",0,1,"Select",Choices);
    PI.AddSetting(Section,"PresetPool","Random preset pool",0,2,"Text","100");
    PI.AddSetting(Section,"bNormalTrader","Use map defaults during trader",0,3,"Check");
    PI.AddSetting(Section,"VolumeTags","Limit gravity to volume tags",0,4,"Text","200");
    PI.AddSetting(Section,"StandardGravity","Standard - gravity (%)",0,5,"Text","3;0:200");
    PI.AddSetting(Section,"bStandardFlight","Standard - players fly",0,6,"Check");
    PI.AddSetting(Section,"MoonGravity","Moon - gravity (%)",0,7,"Text","3;0:200");
    PI.AddSetting(Section,"bMoonFlight","Moon - players fly",0,8,"Check");
    PI.AddSetting(Section,"FlightGravity","Flight - gravity (%)",0,9,"Text","3;0:200");
    PI.AddSetting(Section,"bFlightFlight","Flight - players fly",0,10,"Check");
    PI.AddSetting(Section,"FlightExit","When flight ends",0,11,"Select","Fall;Normal fall;Protect;Protect first landing;Teleport;Teleport to safe ground");
    PI.AddSetting(Section,"LandingWarning","Landing warning (seconds)",0,12,"Text","2;0:30");
    PI.AddSetting(Section,"bAnnounce","Announce combat preset",0,13,"Check");
}

static event string GetDescriptionText(string PropName)
{
    // The stock FName table renders this property as "selection" in WebAdmin.
    if (PropName ~= "Selection") return "Fixed uses one preset. Match draws once at the first combat wave. Wave draws again each wave, including the boss.";
    switch (PropName)
    {
        case "FixedPreset": return "Used in Fixed mode and when the random pool has no valid entries.";
        case "PresetPool": return "Comma-separated Standard, Moon, Flight. Each named preset has equal odds. Duplicates are ignored.";
        case "bNormalTrader": return "Restore map gravity and end player flight when combat ends. Off keeps the combat preset through trader time.";
        case "VolumeTags": return "Empty affects ordinary map gravity. Otherwise list map volume tags separated by commas. Water and hazard volumes retain their settings. Flight applies to players map-wide.";
        case "StandardGravity":
        case "MoonGravity":
        case "FlightGravity": return "Percent of the original volume gravity. 100 is normal, 32 is low, 0 removes downward pull. Changes apply at the next preset boundary.";
        case "bStandardFlight":
        case "bMoonFlight":
        case "bFlightFlight": return "Living players can fly. Look up or down and move forward to climb or descend. Applies at the next preset boundary.";
        case "FlightExit": return "Normal fall allows impact damage. Protect waives the first landing. Teleport checks below, then the last grounded position, then falls with protection.";
        case "LandingWarning": return "Seconds for current flyers to land after the preset ends. Zero ends flight immediately.";
        case "bAnnounce": return "Send the preset, gravity percentage and flight status at the start of each combat wave.";
    }
    return Super.GetDescriptionText(PropName);
}

function PostBeginPlay()
{
    Super.PostBeginPlay();
    Game = KFGameType(Level.Game);
    if (Game == None) return;
    Rules = Spawn(class'LandingRules');
    if (Rules != None)
    {
        Rules.Host = self;
        if (Game.GameRulesModifiers == None) Game.GameRulesModifiers = Rules;
        else Game.GameRulesModifiers.AddGameRules(Rules);
    }
    SetTimer(0.20, true);
}

function CacheMap()
{
    local PhysicsVolume V;
    local JumpPad J;
    local VolumeSetting VS;
    local PadSetting JS;
    // Force creation of the map's default volume before enumerating volumes.
    V = Level.GetPhysicsVolume(Location);
    OriginalDefault = Level.DefaultGravity;
    foreach AllActors(class'PhysicsVolume', V)
    {
        if (V.bWaterVolume || V.bPainCausing || V.bDestructive) continue;
        VS.Volume = V;
        VS.OriginalZ = V.Gravity.Z;
        Volumes[Volumes.Length] = VS;
    }
    foreach AllActors(class'JumpPad', J)
    {
        JS.Pad = J;
        JS.OriginalVelocity = J.JumpVelocity;
        Pads[Pads.Length] = JS;
    }
    Cached = true;
}

function bool IncludesVolume(PhysicsVolume V)
{
    local string Tags;
    Tags = Caps(Repl(default.VolumeTags," ",""));
    return Tags == "" || InStr("," $ Tags $ ",", "," $ Caps(string(V.Tag)) $ ",") >= 0;
}

function SetGravityPercent(int Percent)
{
    local int I, J;
    local float Multiplier, Z;
    local bool Apply, ChangeDefault;
    local PhysicsVolume V;
    Multiplier = Clamp(Percent,0,200) / 100.0;
    for (I=0; I<Volumes.Length; I++)
    {
        V = Volumes[I].Volume;
        if (V == None) continue;
        Apply = Percent != 100 && IncludesVolume(V);
        if (!Apply && !Volumes[I].Changed) continue;
        Z = Volumes[I].OriginalZ;
        if (Apply) Z *= Multiplier;
        V.Gravity.Z = Z;
        V.bAlwaysRelevant = true;
        V.RemoteRole = ROLE_DumbProxy;
        V.NetUpdateTime = Level.TimeSeconds - 1;
        Volumes[I].Changed = Apply;
        if (DefaultPhysicsVolume(V) != None) ChangeDefault = Apply;
    }
    if (ChangeDefault) Level.DefaultGravity = OriginalDefault * Multiplier;
    else if (DefaultChanged) Level.DefaultGravity = OriginalDefault;
    DefaultChanged = ChangeDefault;
    for (I=0; I<Pads.Length; I++)
    {
        if (Pads[I].Pad == None) continue;
        Apply = false;
        for (J=0; J<Volumes.Length; J++)
            if (Volumes[J].Changed && Volumes[J].Volume == Pads[I].Pad.PhysicsVolume) Apply = true;
        if (Apply && Multiplier > 0)
            Pads[I].Pad.JumpVelocity = Pads[I].OriginalVelocity * Sqrt(Multiplier);
        else if (Pads[I].Changed)
            Pads[I].Pad.JumpVelocity = Pads[I].OriginalVelocity;
        Pads[I].Changed = Apply;
    }
}

function int DrawPreset()
{
    local string Pool;
    local int Choices[3], Count;
    Pool = "," $ Caps(Repl(default.PresetPool," ","")) $ ",";
    if (default.Selection ~= "Match" || default.Selection ~= "Wave")
    {
        if (InStr(Pool,",STANDARD,") >= 0) { Choices[Count] = 0; Count++; }
        if (InStr(Pool,",MOON,") >= 0) { Choices[Count] = 1; Count++; }
        if (InStr(Pool,",FLIGHT,") >= 0) { Choices[Count] = 2; Count++; }
        if (Count > 0) return Choices[Rand(Count)];
    }
    if (default.FixedPreset ~= "Flight") return 2;
    if (default.FixedPreset ~= "Moon") return 1;
    return 0;
}

function BeginCombat()
{
    local int Choice, Percent;
    local string Label, Movement;
    if (default.Selection ~= "Match" && MatchChoice >= 0) Choice = MatchChoice;
    else Choice = DrawPreset();
    if (default.Selection ~= "Match") MatchChoice = Choice;
    else MatchChoice = -1;
    switch (Choice)
    {
        case 1: Label="Moon"; Percent=default.MoonGravity; WantFlight=default.bMoonFlight; break;
        case 2: Label="Flight"; Percent=default.FlightGravity; WantFlight=default.bFlightFlight; break;
        default: Label="Standard"; Percent=default.StandardGravity; WantFlight=default.bStandardFlight;
    }
    Percent = Clamp(Percent,0,200);
    SetGravityPercent(Percent);
    if (WantFlight) Movement = ", player flight on";
    if (default.bAnnounce) Game.Broadcast(self, Label $ " preset: " $ Percent $ "% gravity" $ Movement);
}

function FlightPilot PilotFor(Pawn P)
{
    local int I;
    for (I=0; I<Pilots.Length; I++)
        if (Pilots[I] != None && Pilots[I].Human == P) return Pilots[I];
    return None;
}

function Timer()
{
    local Controller C;
    local KFHumanPawn Human;
    local FlightPilot Pilot;
    local int I;
    local bool Combat;
    if (!Cached) CacheMap();
    Combat = !Game.bGameEnded && (Game.bWaveInProgress || Game.bWaveBossInProgress);
    if (Combat && (!WasCombat || LastWave != Game.WaveNum || WasBoss != Game.bWaveBossInProgress))
        BeginCombat();
    else if (!Combat && ((WasCombat && default.bNormalTrader) || (Game.bGameEnded && !WasEnded)))
    {
        SetGravityPercent(100);
        WantFlight = false;
    }
    LastWave = Game.WaveNum;
    WasCombat = Combat;
    WasBoss = Game.bWaveBossInProgress;
    WasEnded = Game.bGameEnded;
    for (I=Pilots.Length-1; I>=0; I--)
        if (Pilots[I] == None || !Pilots[I].StillPossessed())
        {
            if (Pilots[I] != None) Pilots[I].Destroy();
            Pilots.Remove(I,1);
        }
    if (Game.bGameEnded)
    {
        for (I=0; I<Pilots.Length; I++)
            if (Pilots[I].OwnsFlight) Pilots[I].EndFlight("Protect");
        return;
    }
    for (C=Level.ControllerList; C!=None; C=C.NextController)
    {
        Human = KFHumanPawn(C.Pawn);
        if (PlayerController(C) == None || Human == None || Human.Health <= 0) continue;
        Pilot = PilotFor(Human);
        if (Pilot == None)
        {
            Pilot = Spawn(class'FlightPilot');
            if (Pilot == None) continue;
            Pilot.Human = Human;
            Pilot.PC = PlayerController(C);
            Pilots[Pilots.Length] = Pilot;
        }
        Pilot.UpdateFlight(WantFlight,default.FlightExit,Clamp(default.LandingWarning,0,30));
    }
}

function Reset()
{
    local int I;
    Super.Reset();
    if (Cached) SetGravityPercent(100);
    for (I=0; I<Pilots.Length; I++)
        if (Pilots[I] != None)
        {
            if (Pilots[I].StillPossessed()) Pilots[I].UpdateFlight(false,"Protect",0);
            Pilots[I].ForgetGround();
        }
    MatchChoice = -1;
    WasCombat = false;
    WasEnded = false;
    WantFlight = false;
}

defaultproperties
{
    RemoteRole=ROLE_None
    bAlwaysRelevant=False
    FriendlyName="Gravity and flight"
    Description="Choose gravity and player flight per match or wave."
    GroupName="Gravity"
    Selection="Wave"
    FixedPreset="Standard"
    PresetPool="Standard,Moon,Flight"
    StandardGravity=100
    MoonGravity=32
    FlightGravity=100
    bFlightFlight=True
    bNormalTrader=True
    FlightExit="Protect"
    LandingWarning=3
    bAnnounce=True
    MatchChoice=-1
}
