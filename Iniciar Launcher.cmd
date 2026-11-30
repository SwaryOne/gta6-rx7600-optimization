@echo off
rem KLBF Launcher - inicia o backend e abre o navegador
cd /d "%~dp0"

rem Se KLBF_DIR nao foi definido, procura uma instalacao do KLBF Lab.
if not defined KLBF_DIR (
  if exist "%~dp0KLBF-Lab-win64\play.ps1" set "KLBF_DIR=%~dp0KLBF-Lab-win64"
)
if not defined KLBF_DIR (
  if exist "%USERPROFILE%\Downloads\GTA 6\KLBF-Lab-win64\play.ps1" set "KLBF_DIR=%USERPROFILE%\Downloads\GTA 6\KLBF-Lab-win64"
)

start "" /min pythonw server.py
timeout /t 2 /nobreak >nul
start "" http://127.0.0.1:8765
