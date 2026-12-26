@echo off
set "DIR=%~dp0"
set "EXE=%DIR%Godot_v4.8-stable_win64.exe"
if not exist "%EXE%" set "EXE=%DIR%..\Godot\Godot_v4.8-stable_win64.exe"
if not exist "%EXE%" goto missing
if not exist "%DIR%.godot" mkdir "%DIR%.godot"
(echo res://addons/godotsteam/godotsteam.gdextension
echo res://addons/twovoip/twovoip.gdextension)>"%DIR%.godot\extension_list.cfg"
start "" "%EXE%" --path "%DIR%." %*
exit /b 0
:missing
echo Godot not found. Put Godot_v4.8-stable_win64.exe into this folder.
pause
exit /b 1
