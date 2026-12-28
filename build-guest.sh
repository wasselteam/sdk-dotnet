#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 2 || ! -f $1 || ! -d $2 ]]; then
    echo "Usage: $0 <project.csproj> <guest-wit-directory>" >&2
    exit 2
fi
if [[ $(uname -sm) != "Linux x86_64" ]]; then
    echo "The pinned NativeAOT and WASI SDK packages require Linux x86-64." >&2
    exit 1
fi

WasselSdk=$(cd -- "$(dirname -- "$0")" && pwd)
export WasselSdk
here=$(cd -- "$(dirname -- "$1")" && pwd)
project=$(basename -- "$1")
wit=$(cd -- "$2" && pwd)
cd "$here"
cache="$here/.cache"
mkdir -p "$cache/feed"
export DOTNET_CLI_HOME="$cache/home" NUGET_PACKAGES="$cache/packages"
export DOTNET_GENERATE_ASPNET_CERTIFICATE=false DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_NOLOGO=1 DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE=true

fetch() {
    local url=$1 file=$2 digest=$3 check=${4:-sha256sum} attempt
    if [[ ! -f $file ]]; then
        # A fresh request to the original URL renews expiring release redirects.
        for attempt in {1..32}; do
            curl -fsSL -C - --connect-timeout 30 --speed-limit 512 --speed-time 45 \
                "$url" -o "$file.part" && break
            if (( attempt == 32 )); then
                echo "Could not finish downloading $url. Rerun to resume." >&2
                return 1
            fi
        done
        if ! echo "$digest  $file.part" | "$check" -c -; then
            rm -f "$file.part"
            return 1
        fi
        mv "$file.part" "$file"
    else
        echo "$digest  $file" | "$check" -c -
    fi
}

# Keep both SDKs local. The WASI package is only unpacked, never installed.
version=10.0.116
if [[ $(dotnet --version 2>/dev/null || true) != "$version" ]]; then
    export DOTNET_ROOT="$cache/dotnet-$version"
    if [[ ! -f "$DOTNET_ROOT/.ready" ]]; then
        fetch "https://dotnetcli.blob.core.windows.net/dotnet/Sdk/$version/dotnet-sdk-$version-linux-x64.tar.gz" \
            "$DOTNET_ROOT.tar.gz" \
            8b338a75393d4e3d1b0fbd9030dacfe6a4c6701c923f9734b92e8716bd44ca95dcf8c0e9278a4950b4295d51d2d1ce09009e9fbfdc5cbb3236f1e2a76b8f4e12 sha512sum
        mkdir -p "$DOTNET_ROOT"
        tar -xzf "$DOTNET_ROOT.tar.gz" -C "$DOTNET_ROOT"
        touch "$DOTNET_ROOT/.ready"
        rm "$DOTNET_ROOT.tar.gz"
    fi
    export PATH="$DOTNET_ROOT:$PATH"
fi

export WASI_SDK_PATH="$cache/wasi-29/opt/wasi-sdk"
if [[ ! -f "$WASI_SDK_PATH/.ready" ]]; then
    fetch https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-29/wasi-sdk-29.0-x86_64-linux.deb \
        "$cache/wasi.deb" 20a5b880814adc14b93f8b14a2230e75a6174a1b77493c50e8fc00d27dcfdcb2
    mkdir -p "$cache/wasi-29"
    if command -v dpkg-deb >/dev/null; then
        dpkg-deb -x "$cache/wasi.deb" "$cache/wasi-29"
    else
        ar p "$cache/wasi.deb" data.tar.zst | tar --zstd -xf - -C "$cache/wasi-29"
    fi
    touch "$WASI_SDK_PATH/.ready"
    rm "$cache/wasi.deb"
fi

# Use the NativeAOT-LLVM compiler and WASI runtime from Componentize.DotNet.
llvm=$(dotnet msbuild "$project" -getProperty:WasselLlvmVersion)
experimental=https://pkgs.dev.azure.com/dnceng/public/_packaging/dotnet-experimental/nuget/v3/flat2
package() {
    local file="$2.$3.nupkg"
    fetch "$1/$2/$3/$file" "$cache/feed/$file" "$4"
}
package https://api.nuget.org/v3-flatcontainer microsoft.net.illink.tasks 10.0.16 \
    134764dcc75bf66ab8e69ac8326eeb580df4ed6ac149a997db5e94bf38c38e45
package "$experimental" microsoft.dotnet.ilcompiler.llvm "$llvm" \
    bb9ec27f3adfca69c80027537693bb63da1f23fe7b83b740d421b6d35e7274ad
package "$experimental" runtime.linux-x64.microsoft.dotnet.ilcompiler.llvm "$llvm" \
    c5140b04ca00ffb5f15a9e9256426a04edc0f23f670e45fe3e51163163461b3e
package "$experimental" runtime.wasi-wasm.microsoft.dotnet.ilcompiler.llvm "$llvm" \
    9fe5ee2725fbeb0dca2ded665f90da5a02988f4aa004916d3f85d127423daea6

rm -rf obj/wassel
wit-bindgen csharp --world guest --runtime native-aot --with-wit-results \
    --out-dir obj/wassel "$wit"
dotnet publish "$project" -c Release -p:DebugType=none -p:NuGetAudit=false \
    --source "$cache/feed" -o "$here/bin/guest"
