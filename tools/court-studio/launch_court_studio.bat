@echo off
title MBBL4K Court Studio Server
cd /d "%~dp0"

echo =====================================================
echo   MBBL4K Court Studio - Custom Court Mod Creator
echo =====================================================
echo.
echo Starting local server on http://localhost:8765 ...
echo Keep this window open while using Court Studio.
echo Press Ctrl+C to stop.
echo.

start "" "http://localhost:8765"

where py >nul 2>nul
if %errorlevel%==0 (
    py -m http.server 8765
    goto :end
)

where python >nul 2>nul
if %errorlevel%==0 (
    python -m http.server 8765
    goto :end
)

where npx >nul 2>nul
if %errorlevel%==0 (
    npx --yes serve -l 8765 .
    goto :end
)

echo [ERROR] Neither Python nor Node.js (npx) was found on PATH.
echo Please install Python 3 or Node.js, or open index.html via any local web server.
pause

:end
