@echo off
setlocal
cd /d "%~dp0..\.."

set "PY_CMD="
where python >nul 2>nul && set "PY_CMD=python"
if not defined PY_CMD (
    where py >nul 2>nul && set "PY_CMD=py"
)

if not defined PY_CMD (
    echo [ERROR] Python was not found in PATH. Install Python 3 first.
    pause
    exit /b 1
)

echo Checking edge-tts...
%PY_CMD% -c "import edge_tts" >nul 2>nul
if errorlevel 1 (
    echo Installing edge-tts...
    %PY_CMD% -m pip install --quiet edge-tts
    if errorlevel 1 (
        echo [ERROR] Failed to install edge-tts. Check your internet connection.
        pause
        exit /b 1
    )
)

echo Generating Filipino streetball commentary clips...
%PY_CMD% tools\audio\generate_pinoy_commentary.py %*
echo.
echo In Godot: press F2 (Settings) -^> Rescan -^> Commentary Audio -^> Test!
pause
