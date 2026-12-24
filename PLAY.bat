@echo off
rem Starts VOLTLINE from the prebuilt pack, so Godot never needs to write inside this folder.
cd /d "%~dp0"
start "" "tools\godot\Godot_v4.8-stable_win64.exe" --main-pack "voltline.pck" %*
