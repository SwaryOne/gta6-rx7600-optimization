KLBF Lab v26.11.17 (Windows, 64-bit)

1. Extract anywhere.
2. Open the "KLBF Lab" folder and double-click "KLBF Lab" (the icon with the flask). Later, use the desktop shortcut it can create.
   "KLBF Lab.cmd" does the same if the .exe is blocked.
3. Choose your game folder (your own copy).
4. Play.

Windows SmartScreen: KLBF Lab is not signed. If Windows says it protected your PC, click
"More info" then "Run anyway". If it asks whether to open "KLBF Lab", click Open.

If it doesn't start (nothing happens after double-clicking "KLBF Lab"):
1. Right-click the zip, Properties, tick "Unblock", OK, then extract it again.
2. Or right-click play.ps1, "Run with PowerShell".
When the launcher itself fails, a message says why, and the details are in
Saved Games\KLBF Lab\logs\launcher-error.txt (attach it to a bug report).

The first start downloads two official components once, into this folder, each file checked:
Microsoft's DirectX 12 Agility SDK (from Microsoft's NuGet) and AMD FSR (AMD FidelityFX SDK v2.4.0,
from AMD's GitHub), with their licenses beside them. Offline, AMD FSR is skipped and the built-in
upscaler is used; start again online to get it.

Nothing of the game is included: KLBF Lab only runs your own copy. KLBF Lab itself: see LICENSE.
Source and help: https://github.com/PastiiJay/klbf-lab
Prefer to build it yourself? See BUILD.md in the repository.
