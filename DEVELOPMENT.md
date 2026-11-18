# Build from source

Use the KF1 SDK's Windows UnrealScript compiler. The resulting package runs on Windows and Linux dedicated servers.

1. Place this repository's `Classes` under `<SDK>/KFExtGravity/Classes`.
2. In `<SDK>/System`, copy `Default.ini` to `GravityBuild.ini`. Append `EditPackages=KFExtGravity` after the stock `EditPackages` entries in `[Editor.EditorEngine]`.
3. Move any previous `System/KFExtGravity.u` out of the build directory. Run `.\UCC.exe make ini=GravityBuild.ini -nohomedir` from `System`.
4. Distribute `KFExtGravity.u`, the matching UCL and sample INI, and this source and license. See the [installation guide](README.md).
