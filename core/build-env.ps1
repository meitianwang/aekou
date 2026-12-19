# Aekou 本地引擎环境快照构建（Windows x64）— 见 build-env.sh 的说明。
# 在 Windows 10 1803+ 上运行（依赖系统自带 tar.exe / bsdtar）。
#
# 用法:
#   powershell -ExecutionPolicy Bypass -File build-env.ps1 [-Tag 20261219]

param(
    [string]$Tag = (Get-Date -Format "yyyyMMdd")
)

$ErrorActionPreference = "Stop"

$PyVersion = "3.11.15"
$PbsTag = "20260414"
$PbsBase = if ($env:AEKOU_PBS_BASE) { $env:AEKOU_PBS_BASE } else {
    "https://github.com/astral-sh/python-build-standalone/releases/download"
}
$FfmpegBase = if ($env:AEKOU_FFMPEG_BASE) { $env:AEKOU_FFMPEG_BASE } else {
    "https://github.com/zackees/ffmpeg_bins/raw/main/v8.0"
}
$Platform = "windows-x64"
$Archive = "cpython-$PyVersion+$PbsTag-x86_64-pc-windows-msvc-install_only.tar.gz"
$ExpectSha = "8e69ecf1d9fc194e029aafa608d483bf24ccaa8f56d456d7009f20462d62ad23"

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Work = Join-Path $Here "build\env\$Platform"
$Runtime = Join-Path $Work "runtime"
$OutName = "aekou-env-$Platform-$Tag.tar.gz"

if (Test-Path $Work) { Remove-Item -Recurse -Force $Work }
New-Item -ItemType Directory -Force -Path $Work | Out-Null

Write-Host "[build-env] downloading $Archive"
$ArchivePath = Join-Path $Work $Archive
Invoke-WebRequest -Uri "$PbsBase/$PbsTag/$Archive" -OutFile $ArchivePath
$ActualSha = (Get-FileHash -Algorithm SHA256 $ArchivePath).Hash.ToLower()
if ($ActualSha -ne $ExpectSha) {
    Write-Error "sha256 mismatch: expected $ExpectSha, got $ActualSha"
}

tar -xzf $ArchivePath -C $Work
Rename-Item (Join-Path $Work "python") $Runtime
Remove-Item $ArchivePath

$Py = Join-Path $Runtime "python.exe"
Write-Host "[build-env] python: $(& $Py --version)"

$PipArgs = @("-m", "pip", "install", "--no-cache-dir", "--disable-pip-version-check")
if ($env:PIP_INDEX_URL) { $PipArgs += @("--index-url", $env:PIP_INDEX_URL) }

Write-Host "[build-env] pip step 1/3: main deps"
& $Py @PipArgs `
    torch==2.4.0 torchaudio==2.4.0 torchvision==0.19.0 `
    transformers==4.46.3 "huggingface-hub>=0.28.1" accelerate `
    librosa==0.10.2 scipy==1.13.1 numpy==1.26.4 `
    soundfile==0.12.1 pydub==0.25.1 einops==0.8.0 munch==4.0.0 `
    hydra-core==1.3.2 pyyaml descript-audio-codec==1.0.0 `
    "fastapi>=0.110.0" "httpx>=0.27.0" "python-multipart>=0.0.9"
if ($LASTEXITCODE -ne 0) { Write-Error "pip step 1 failed" }

Write-Host "[build-env] pip step 2/3: onnxruntime + audio-separator"
& $Py @PipArgs `
    "onnxruntime>=1.18.0" "protobuf>=3.20,<5" `
    "ml-dtypes<0.5" "onnx<1.17" `
    "audio-separator>=0.19.0,<0.31.0"
if ($LASTEXITCODE -ne 0) { Write-Error "pip step 2 failed" }

Write-Host "[build-env] pip step 3/3: pin torch & numpy"
& $Py @PipArgs "torch==2.4.0" "torchaudio==2.4.0" "torchvision==0.19.0" "numpy==1.26.4"
if ($LASTEXITCODE -ne 0) { Write-Error "pip step 3 failed" }

Write-Host "[build-env] bundling standalone ffmpeg.exe + ffprobe.exe"
$FfZip = Join-Path $Work "win32.zip"
Invoke-WebRequest -Uri "$FfmpegBase/win32.zip" -OutFile $FfZip
Expand-Archive -Path $FfZip -DestinationPath (Join-Path $Work "ff_tmp") -Force
$BinDir = Join-Path $Runtime "bin"
New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
Copy-Item (Join-Path $Work "ff_tmp\win32\ffmpeg.exe") (Join-Path $BinDir "ffmpeg.exe") -Force
Copy-Item (Join-Path $Work "ff_tmp\win32\ffprobe.exe") (Join-Path $BinDir "ffprobe.exe") -Force
Remove-Item -Recurse -Force $FfZip, (Join-Path $Work "ff_tmp")

Write-Host "[build-env] smoke test imports"
$Smoke = @"
import torch, torchaudio, torchvision, transformers, librosa, scipy, numpy
import soundfile, pydub, einops, fastapi, httpx, onnxruntime, onnx, ml_dtypes
from audio_separator.separator import Separator
from transformers import AutoFeatureExtractor, WhisperModel
from fastapi.testclient import TestClient
print(f"torch {torch.__version__}, numpy {numpy.__version__}, onnxruntime {onnxruntime.__version__}")
assert torch.__version__.startswith("2.4.")
assert numpy.__version__.startswith("1.26")
"@
$Smoke | & $Py -
if ($LASTEXITCODE -ne 0) { Write-Error "smoke test failed" }

Write-Host "[build-env] pruning caches"
Get-ChildItem -Path $Runtime -Recurse -Directory -Filter "__pycache__" |
    Remove-Item -Recurse -Force

Write-Host "[build-env] packing $OutName"
$OutPath = Join-Path $Work $OutName
tar -czf $OutPath -C $Work runtime
if ($LASTEXITCODE -ne 0) { Write-Error "tar pack failed" }

$Size = (Get-Item $OutPath).Length
$Sha = (Get-FileHash -Algorithm SHA256 $OutPath).Hash.ToLower()

$Info = [ordered]@{
    path         = "env/$OutName"
    size         = $Size
    sha256       = $Sha
    category     = "env"
    optional     = $false
    platform     = $Platform
    install_root = "aekou"
    extract      = $true
}
$InfoPath = Join-Path $Work "env-info.json"
$Info | ConvertTo-Json | Set-Content -Encoding UTF8 $InfoPath

Write-Host "[build-env] done:"
Write-Host "  tarball: $OutPath ($([math]::Round($Size/1e9, 2)) GB)"
Write-Host "  sha256:  $Sha"
Write-Host "  info:    $InfoPath"
