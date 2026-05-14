@echo off
setlocal

REM ===========================================
REM Generate Linux sysroots on Windows
REM ===========================================

set ROOT=%~dp0\sysroots
mkdir %ROOT% 2>nul

REM ------------------------------
REM x86_64 Linux sysroot
REM ------------------------------
set LINUX64=%ROOT%\linux_x86_64
mkdir %LINUX64% 2>nul

echo Downloading Linux x86_64 sysroot...
curl -L -o ubuntu-x64.tar.gz https://partner-binaries.canonical.com/ubuntu-core/v1/ubuntu-core-20-amd64-root.tar.gz

echo Extracting...
tar -xzf ubuntu-x64.tar.gz -C %LINUX64%

echo Fixing symlinks...
bash -c "cd %LINUX64%/lib && ln -sf x86_64-linux-gnu/* ."

echo Linux x86_64 sysroot READY at %LINUX64%

REM ------------------------------
REM aarch64 Linux sysroot
REM ------------------------------
set LINUXARM=%ROOT%\linux_arm64
mkdir %LINUXARM% 2>nul

echo Downloading Linux arm64 sysroot...
curl -L -o ubuntu-arm64.tar.gz https://partner-binaries.canonical.com/ubuntu-core/v1/ubuntu-core-20-arm64-root.tar.gz

echo Extracting...
tar -xzf ubuntu-arm64.tar.gz -C %LINUXARM%

echo Fixing symlinks...
bash -c "cd %LINUXARM%/lib && ln -sf aarch64-linux-gnu/* ."

echo Linux ARM64 sysroot READY at %LINUXARM%

pause
