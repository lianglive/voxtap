@echo off
setlocal
cd /d "%~dp0"

where zig >nul 2>nul
if %errorlevel%==0 (
  echo Building VoxTap.exe with Zig C++...
  zig rc VoxTap.rc /fo VoxTap.res || exit /b 1
  zig c++ -std=c++17 -Os -s -target x86_64-windows-gnu -DUNICODE -D_UNICODE -mwindows main.cpp VoxTap.res -o VoxTap.exe -luser32 -lgdi32 -lshell32 -lole32 -loleaut32 -luuid -lwinhttp -lwinmm -ldwmapi -lcomctl32 -ladvapi32 || exit /b 1
  del /q VoxTap.res 2>nul
  echo Built VoxTap.exe
  exit /b 0
)

where g++ >nul 2>nul
if %errorlevel%==0 (
  echo Building VoxTap.exe with MinGW g++...
  windres VoxTap.rc -O coff -o VoxTap.res || exit /b 1
  g++ -std=c++17 -Os -s -static -DUNICODE -D_UNICODE -mwindows main.cpp VoxTap.res -o VoxTap.exe -luser32 -lgdi32 -lshell32 -lole32 -loleaut32 -luuid -lwinhttp -lwinmm -ldwmapi -lcomctl32 -ladvapi32 || exit /b 1
  del /q VoxTap.res 2>nul
  echo Built VoxTap.exe
  exit /b 0
)

where cl >nul 2>nul
if %errorlevel%==0 (
  echo Building VoxTap.exe with MSVC...
  rc /nologo VoxTap.rc || exit /b 1
  cl /nologo /std:c++17 /O2 /MT /EHsc /DUNICODE /D_UNICODE /utf-8 main.cpp VoxTap.res /Fe:VoxTap.exe /link /SUBSYSTEM:WINDOWS user32.lib gdi32.lib shell32.lib ole32.lib oleaut32.lib uuid.lib winhttp.lib winmm.lib dwmapi.lib comctl32.lib advapi32.lib || exit /b 1
  del /q main.obj VoxTap.res 2>nul
  echo Built VoxTap.exe
  exit /b 0
)

echo Error: Please install Zig, MinGW-w64 (g++), or Visual Studio Build Tools (cl.exe).
exit /b 1
