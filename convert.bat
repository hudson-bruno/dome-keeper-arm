@echo off
rem Converts your own Dome Keeper on Windows: double-click this file, or drop your domekeeper.pck on it.
rem It only reads the game. The first time it downloads uv (https://github.com/astral-sh/uv), which then
rem downloads Python, numpy and ffmpeg for this program alone. Settings are described in tools\convert.py.
setlocal
set "UV_VERSION=0.14.0"
set "UV_SHA256=4599e5fcab7f4eb1c1524c2ead0a95f825971b5d32015cdc22477193b4b7e27f"
set "UV_DIR=%~dp0build\uv-%UV_VERSION%"
set "UV_ZIP=%~dp0build\uv.zip"
if exist "%UV_DIR%\uv.exe" goto convert

echo Downloading uv %UV_VERSION%, 25 MB ...
if not exist "%UV_DIR%" mkdir "%UV_DIR%"
curl.exe -fL --retry 3 -o "%UV_ZIP%" "https://github.com/astral-sh/uv/releases/download/%UV_VERSION%/uv-x86_64-pc-windows-msvc.zip"
if errorlevel 1 goto nodownload
powershell -NoProfile -Command "if ((Get-FileHash -LiteralPath $env:UV_ZIP -Algorithm SHA256).Hash -ne $env:UV_SHA256) { exit 1 }"
if errorlevel 1 goto wrongfile
"%SystemRoot%\System32\tar.exe" -xf "%UV_ZIP%" -C "%UV_DIR%"
if errorlevel 1 goto wrongfile
del "%UV_ZIP%"

:convert
"%UV_DIR%\uv.exe" run --no-config --script "%~dp0tools\convert.py" %*
set "RESULT=%ERRORLEVEL%"
goto end

:nodownload
echo The download failed. Check your internet connection and try again.
set "RESULT=1"
goto end

:wrongfile
echo The downloaded uv.zip is damaged or not the expected one. Nothing was run.
del "%UV_ZIP%"
set "RESULT=1"

:end
if not defined CI pause
exit /b %RESULT%
