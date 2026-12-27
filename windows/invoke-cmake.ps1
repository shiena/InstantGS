#requires -Version 7.3
# Run in the build process so the Visual Studio shell does not affect the caller.
param(
    [string]$Root, [string]$Project, [string]$BuildRoot,
    [string]$Python, [string]$Toolkit, [string]$Architectures,
    [ValidateRange(0, 64)][int]$Jobs = 0
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

# nvcc 12.x invokes tools through the system code page. Use temporary drive
# aliases only for paths it cannot reliably pass through. Never copy user data.
$aliases = @{}
function Get-InstantGSCompilerPath([string]$Directory) {
    $directory = (Get-Item -LiteralPath $Directory).FullName
    if ($directory -notmatch '[^\x00-\x7f]') { return $directory }
    if ($aliases.ContainsKey($directory)) { return $aliases[$directory] }
    foreach ($letter in 'Z'..'D') {
        $drive = "${letter}:"
        if ([IO.DriveInfo]::GetDrives().Name -contains "$drive\") { continue }
        & "$env:SystemRoot/System32/subst.exe" $drive $directory
        $aliases[$directory] = "$drive\"
        return $aliases[$directory]
    }
    throw "No drive letter available for the CUDA build in $directory"
}

$oldTemp, $oldTmp, $oldPath = $env:TEMP, $env:TMP, $env:Path
try {
    [IO.Directory]::CreateDirectory($BuildRoot) | Out-Null
    $root = Get-InstantGSCompilerPath $Root
    $build = Get-InstantGSCompilerPath $BuildRoot
    $cuda = Get-InstantGSCompilerPath $Toolkit
    $pythonDir = (Get-Item -LiteralPath $Python).Directory
    if ($pythonDir.Name -eq 'Scripts') {
        $pythonBin = Join-Path (Get-InstantGSCompilerPath $pythonDir.Parent.FullName) 'Scripts'
    } else {
        $pythonBin = Get-InstantGSCompilerPath $pythonDir.FullName
    }
    $exe = Join-Path $pythonBin (Split-Path -Leaf $Python)
    $env:TEMP = $env:TMP = Get-InstantGSCompilerPath ([IO.Path]::GetTempPath())
    $env:PYTHONUTF8 = '1'
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products '*' -version '[17.0,18.0)' `
        -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'Install Visual Studio 2022 with Desktop development with C++.' }
    Import-Module "$vs/Common7/Tools/Microsoft.VisualStudio.DevShell.dll"
    Enter-VsDevShell -VsInstallPath $vs -DevCmdArguments '-arch=x64 -host_arch=x64' -SkipAutomaticLocation | Out-Null
    $env:CUDA_PATH = $env:CUDA_HOME = $cuda
    $env:Path = "$cuda\bin;$(Split-Path $exe);$env:Path"
    $options = @()
    # Ninja cannot use the root of a drive as the build directory.
    if ($build -eq [IO.Path]::GetPathRoot($build)) {
        $options += "-DCMAKE_LIBRARY_OUTPUT_DIRECTORY=$build", "-DCMAKE_RUNTIME_OUTPUT_DIRECTORY=$build"
        $build = Join-Path $build 'cmake'
    }
    if (!$Architectures) {
        $arch = & $exe -B -c "import torch; print('%d%d' % torch.cuda.get_device_capability(0))"
        if ([int]$arch -lt 80) { throw 'InstantGS requires compute capability 8.0 or newer.' }
        $Architectures = "$arch-real"
        $options += "-DPython_EXECUTABLE=$exe"
    }
    # A drive letter can change between invocations. Regenerate cached paths.
    if ($aliases.Count) { $options += '--fresh' }
    Push-Location -LiteralPath $root
    try {
        cmake.exe -G Ninja -S $Project -B $build -DCMAKE_BUILD_TYPE=Release `
            "-DCMAKE_CXX_COMPILER=cl" "-DCMAKE_CUDA_COMPILER=$cuda/bin/nvcc.exe" `
            "-DCMAKE_CUDA_ARCHITECTURES=$Architectures" @options
        $Jobs = & "$PSScriptRoot/build-jobs.ps1" $Jobs
        cmake.exe --build $build --parallel $Jobs
    } finally {
        Pop-Location
    }
} finally {
    $env:TEMP, $env:TMP, $env:Path = $oldTemp, $oldTmp, $oldPath
    foreach ($drive in $aliases.Values) {
        & "$env:SystemRoot/System32/subst.exe" $drive.Substring(0, 2) /d
    }
}
