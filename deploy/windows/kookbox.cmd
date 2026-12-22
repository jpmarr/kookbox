@echo off
rem Starts kookbox with its settings, appends its output to kookbox.log in the data folder,
rem and starts it again 10 seconds after it stops.
rem Keep this file next to kookbox.exe and edit the settings below.

set "KOOKBOX_DATA=%LOCALAPPDATA%\kookbox"
set "KOOKBOX_MUSIC=%USERPROFILE%\Music"
rem set "KOOKBOX_SINKS=main=soundcard:"
rem set "SDL_AUDIO_DEVICE_NAME=Speakers (Realtek(R) Audio)"
rem set "KOOKBOX_FFMPEG=C:\ffmpeg\bin\ffmpeg.exe"
rem set "KOOKBOX_FFPROBE=C:\ffmpeg\bin\ffprobe.exe"
rem set "KOOKBOX_FFPLAY=C:\ffmpeg\bin\ffplay.exe"

if not exist "%KOOKBOX_DATA%" mkdir "%KOOKBOX_DATA%"
:run
"%~dp0kookbox.exe" >> "%KOOKBOX_DATA%\kookbox.log" 2>&1
ping -n 11 127.0.0.1 >nul
goto run
