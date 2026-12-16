@echo off
rem Test play: run the current code from the start screen, no editor or export needed (docs/dev-tools.md).
setlocal
set "GODOT_EXE=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT_EXE%" (
  echo Godot 4.7.2 not found: %GODOT_EXE%
  echo See docs/pc-setup.md.
  pause
  exit /b 1
)
rem Window = Galaxy S23 Ultra ratio (1440x3088 -> 448x960 to fit the laptop screen), user default 2026-12-16.
start "" "%GODOT_EXE%" --path "%~dp0." --resolution 448x960 %*
