@echo off
cd /d "%~dp0"
if not exist .venv\Scripts\python.exe (
  py -m venv .venv
  if errorlevel 1 goto error
)
.venv\Scripts\python.exe -m pip install -r backend\requirements.txt
if errorlevel 1 goto error
where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter SDK is required to build the latest interface. Install Flutter and add it to PATH.
  goto error
)
echo Rebuilding Masar from the current source code...
call flutter clean
if errorlevel 1 goto error
call flutter pub get
if errorlevel 1 goto error
call flutter build web --release --output dist
if errorlevel 1 goto error
.venv\Scripts\python.exe backend\setup.py
if errorlevel 1 goto error
echo Open http://127.0.0.1:8000/masar-start in your browser after the server starts.
.venv\Scripts\python.exe -m uvicorn backend.server:app --host 127.0.0.1 --port 8000 --no-access-log
goto end
:error
echo Setup failed. See RUN_MASAR.md for instructions.
:end
pause
