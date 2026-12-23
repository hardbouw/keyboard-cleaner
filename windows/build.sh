#!/bin/bash
# Builds and tests the Windows app on the Mac, in Microsoft's .NET SDK container (needs Docker).
#   windows/build.sh              tests, then releases/windows/KeyboardCleaner-<version>-windows-x64.exe
#   windows/build.sh --self-test  build/windows-selftest/KeyboardCleaner.exe, to run on a Windows PC:
#                                 KeyboardCleaner.exe --self-test result.txt
set -euo pipefail
cd "$(dirname "$0")/.."
ARGS="-c Release -nologo -v q"; OUT=build/windows
if [ "${1:-}" = --self-test ]; then ARGS="$ARGS -p:SelfTest=true"; OUT=build/windows-selftest; fi
mkdir -p "$OUT"
# Source is copied inside the container, so no bin/obj folders land in the project.
docker run --rm --memory 2g -v "$PWD/windows:/src:ro" -v "$PWD/$OUT:/out" -v keyboardcleaner-nuget:/root/.nuget \
  -e DOTNET_CLI_TELEMETRY_OPTOUT=1 -e DOTNET_NOLOGO=1 mcr.microsoft.com/dotnet/sdk:10.0 bash -euc "
    cp -r /src /build && cd /build
    dotnet test Tests -nologo -v q
    dotnet publish App $ARGS -o /tmp/pub
    cp /tmp/pub/KeyboardCleaner.exe /out/"
if [ "${1:-}" != --self-test ]; then
  VERSION="$(sed -n 's:.*<Version>\([0-9]*\.[0-9]*\).*:\1:p' windows/App/KeyboardCleaner.csproj)"
  mkdir -p releases/windows; rm -f releases/windows/KeyboardCleaner-*.exe
  cp "$OUT/KeyboardCleaner.exe" "releases/windows/KeyboardCleaner-$VERSION-windows-x64.exe"
  ls -l releases/windows
fi
