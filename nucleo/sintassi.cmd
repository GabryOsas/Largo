@echo off
rem Controlla solo la sintassi dei file dell'app sul PC, in attesa di un Mac. Uso: nucleo\sintassi.cmd elenco.txt
set "SDKROOT=D:\Swift\Platforms\6.4.4\Windows.platform\Developer\SDKs\Windows.sdk\"
set "PATH=D:\Swift\Toolchains\6.4.4+Asserts\usr\bin;D:\Swift\Runtimes\6.4.4\usr\bin;%PATH%"
swiftc -frontend -parse -swift-version 5 -parse-as-library @%1
