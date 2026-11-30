@echo off
rem KLBF Launcher - setup automatico + backend + navegador
cd /d "%~dp0"

rem 1. Baixa o runtime KLBF Lab se nao existir (o jogo NAO vem no repo).
if not exist "%~dp0KLBF-Lab-win64\play.ps1" (
  echo Primeira execucao: baixando o runtime...
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1"
)

rem 2. Define KLBF_DIR para o backend.
if not defined KLBF_DIR (
  if exist "%~dp0KLBF-Lab-win64\play.ps1" set "KLBF_DIR=%~dp0KLBF-Lab-win64"
)
if not defined KLBF_DIR (
  if exist "%USERPROFILE%\Downloads\GTA 6\KLBF-Lab-win64\play.ps1" set "KLBF_DIR=%USERPROFILE%\Downloads\GTA 6\KLBF-Lab-win64"
)

rem 3. Sobe o backend e abre o navegador.
start "" /min pythonw server.py
timeout /t 2 /nobreak >nul
start "" http://127.0.0.1:8765
