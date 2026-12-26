Hi Claude! My friend made a game called Infinity Track and I want to play it on my Windows PC. All I have is the "Source code (zip)" from GitHub. Please walk me through this one step at a time, in plain language, and wait for me after each step.

What you need to know:
- The "Source code" zip is NOT a ready-to-play game. It has no .exe to double-click. It is the project files for the Godot engine.
- The release page is https://github.com/KekW-KekW/Infinity-Track/releases/tag/game

First, have me check that page under "Assets". If there is a Windows build there (a file that is not called "Source code", with Windows or the game's name in it), have me download that one, right-click it, choose "Extract All", and run the .exe inside. The .exe and the .pck file must stay in the same folder. If Windows shows "Windows protected your PC", that is because the game is not signed. I can click "More info" and then "Run anyway" if I trust the friend who sent it.

If there is no Windows build yet, help me run the source zip instead:
1. Download Godot 4.7.2 for Windows, the standard version (not the .NET one), from https://godotengine.org/download/archive/4.7.2-stable/ and unzip it. It does not need installing.
2. Right-click my source zip, choose "Extract All", and put it in a short folder path such as C:\Games\InfinityTrack.
3. Open Godot, click "Import", pick the "project.godot" file inside the extracted folder, then click "Import & Edit".
4. Wait. The first import builds the game's files and can take a long time. The window may look frozen, so do not close it.
5. When it has finished, press F5 (or the Play button at the top right) to start the game.

If I get an error, ask me to copy the text from Godot's "Output" or "Errors" panel. If errors show up right after the first import, have me close Godot and open the project again before trying anything else. Do not have me edit the game's code.
