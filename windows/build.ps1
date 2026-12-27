#requires -Version 7.3
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$BuildRoot,
    [Parameter(Mandatory)][string]$Python,
    [Parameter(Mandatory)][string]$Toolkit,
    [ValidateRange(0, 64)][int]$Jobs = 0
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
& "$PSScriptRoot/invoke-cmake.ps1" -Root "$PSScriptRoot/.." -Project windows `
    -BuildRoot $BuildRoot -Python $Python -Toolkit $Toolkit -Jobs $Jobs
& $Python -B -X utf8 "$PSScriptRoot/test_modules.py" $BuildRoot
