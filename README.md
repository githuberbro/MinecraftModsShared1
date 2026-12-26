# Shared Minecraft mods

Minecraft 26.4.1, Fabric.

## Install or update the mods
1. In CurseForge, make a profile for Minecraft 26.4.1 with Fabric and add the mod **Fabric API**.
2. On this page: **Code > Download ZIP**, then unpack it somewhere you can find it. This is only needed once.
3. Close Minecraft and double-click **Update mods.bat**. Pick your profile the first time.

Run it again whenever there is a new version. Everybody who plays together needs the same versions.
The two most recent old versions of each mod are kept in `old-mods` in the profile. To pick another profile, delete `my-profile.txt`.

## Uploading a new version
- Each mod has its own folder: `mods/copper-army`, `mods/cyber`. Only change the folder of your own mod.
- Keep exactly one jar in it: add the new one and remove the old one in the same commit.
- Pull before pushing. Never force-push.
