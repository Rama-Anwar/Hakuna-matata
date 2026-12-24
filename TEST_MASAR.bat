@echo off
cd /d "%~dp0"
if not exist .venv\Scripts\python.exe (
  echo Run START_MASAR.bat once to install requirements and configure your private key.
  pause
  exit /b 1
)
.venv\Scripts\python.exe backend\restore_web.py
if errorlevel 1 exit /b 1
.venv\Scripts\python.exe -m backend.live_smoke
pause
