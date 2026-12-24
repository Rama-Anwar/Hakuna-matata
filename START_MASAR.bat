@echo off
cd /d "%~dp0"
if not exist .venv\Scripts\python.exe (
  py -m venv .venv
  if errorlevel 1 goto error
)
.venv\Scripts\python.exe -m pip install -r backend\requirements.txt
if errorlevel 1 goto error
.venv\Scripts\python.exe backend\restore_web.py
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
