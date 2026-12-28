@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"

set "BLENDER_EXE="
where blender >nul 2>nul
if %errorlevel%==0 (
    set "BLENDER_EXE=blender"
) else (
    for /f "delims=" %%D in ('dir /b /ad /o-n "C:\Program Files\Blender Foundation\Blender*" 2^>nul') do (
        if exist "C:\Program Files\Blender Foundation\%%D\blender.exe" (
            set "BLENDER_EXE=C:\Program Files\Blender Foundation\%%D\blender.exe"
            goto :found
        )
    )
)

:found
if "%BLENDER_EXE%"=="" (
    echo [MBBL4K] Could not auto-detect Blender in PATH or C:\Program Files\Blender Foundation\
    echo Please open Blender manually, go to Scripting tab, open setup_blender_rig.py, and click Run Script!
    echo Or just File ^> Import ^> glTF 2.0 ^> mbbl4k_player14.glb
    pause
    exit /b 1
)

if exist "mbbl4k_player14.blend" (
    echo [MBBL4K] Opening existing mbbl4k_player14.blend...
    start "" "%BLENDER_EXE%" "%~dp0mbbl4k_player14.blend"
) else (
    echo [MBBL4K] Building animator-ready mbbl4k_player14.blend with Foot IK ^& Reference Basketball...
    start "" "%BLENDER_EXE%" --python "%~dp0setup_blender_rig.py"
)
