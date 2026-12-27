# Use at most one compiler per logical CPU and leave memory for the linker.
param([ValidateRange(0, 64)][int]$Jobs = 0)
if ($Jobs) { return $Jobs }
try {
    $freeKiB = (Get-CimInstance Win32_OperatingSystem -Property FreePhysicalMemory -ErrorAction Stop).FreePhysicalMemory
    $available = [int][Math]::Floor($freeKiB / 1MB) - 1
    return [Math]::Max(1, [Math]::Min([Environment]::ProcessorCount, $available))
} catch {
    return 1
}
