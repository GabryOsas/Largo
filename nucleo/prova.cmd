@echo off
rem Prove del nucleo sul PC. Uso: nucleo\prova.cmd [filtro]
set "SDKROOT=D:\Swift\Platforms\6.4.4\Windows.platform\Developer\SDKs\Windows.sdk\"
set "PATH=D:\Swift\Toolchains\6.4.4+Asserts\usr\bin;D:\Swift\Runtimes\6.4.4\usr\bin;%PATH%"
set LARGO_PC=1
cd /d "%~dp0"
if "%~1"=="" (swift test 2>&1) else (swift test --filter "%~1" 2>&1)
