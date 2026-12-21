# Prints one line of memory figures for the build; called once a minute by windows-build.sh.
# MSYS' /proc/meminfo reports no available memory, so ask Windows instead.
$o = Get-CimInstance Win32_OperatingSystem
$m = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory
"{0,6:N0} of {1,6:N0} MB free, commit {2,6:N0} of {3,6:N0} MB" -f ($o.FreePhysicalMemory / 1024), ($o.TotalVisibleMemorySize / 1024), ($m.CommittedBytes / 1MB), ($m.CommitLimit / 1MB)
