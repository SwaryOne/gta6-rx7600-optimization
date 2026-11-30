@echo off
rem KLBF Lab: starts play.ps1 of this folder (double-click this file, or the desktop shortcut).
start "" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0play.ps1" -Victory "%~dp0victory.exe" -Setup
