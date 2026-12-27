#requires -Version 7.3
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$BuildRoot,
    [Parameter(Mandatory)][string]$Python,
    [Parameter(Mandatory)][string]$Toolkit,
    [ValidateRange(0, 64)][int]$Jobs = 0
)
$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products '*' -version '[17.0,18.0)' `
    -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$vs) { throw "Install Visual Studio 2022 or Build Tools with Desktop development with C++." }
Import-Module "$vs\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $vs -DevCmdArguments "-arch=x64 -host_arch=x64" -SkipAutomaticLocation | Out-Null
$env:CUDA_PATH = $Toolkit
$env:CUDA_HOME = $Toolkit
$env:Path = "$Toolkit\bin;$(Split-Path $Python);$env:Path"
$env:PYTHONUTF8 = "1"
$arch = & $Python -B -c "import torch; print('%d%d' % torch.cuda.get_device_capability(0))"
if ([int]$arch -lt 80) { throw "InstantGS requires compute capability 8.0 or newer." }

cmake.exe -G Ninja -S $PSScriptRoot -B $BuildRoot "-DCMAKE_BUILD_TYPE=Release" `
    "-DCMAKE_CXX_COMPILER=cl" "-DCMAKE_CUDA_COMPILER=$Toolkit/bin/nvcc.exe" `
    "-DCMAKE_CUDA_ARCHITECTURES=$arch-real" "-DPython_EXECUTABLE=$Python"
$Jobs = & "$PSScriptRoot/build-jobs.ps1" $Jobs
cmake.exe --build $BuildRoot --parallel $Jobs
& $Python -B "$PSScriptRoot/test_modules.py" $BuildRoot
