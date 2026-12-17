$ErrorActionPreference = 'Stop'

$partitions = Get-Partition | Where-Object DriveLetter | Group-Object DiskNumber -AsHashTable -AsString

Get-PhysicalDisk |
  Sort-Object { [int]$_.DeviceId } |
  Select-Object DeviceId, FriendlyName, MediaType, BusType,
    @{ Name = 'SizeGB'; Expression = { [math]::Round($_.Size / 1GB, 1) } },
    @{ Name = 'Drives'; Expression = { if ($partitions -and $partitions[$_.DeviceId]) { ($partitions[$_.DeviceId].DriveLetter | Sort-Object) -join ', ' } } } |
  Format-Table -AutoSize |
  Out-String -Width 200
Write-Output 'Note: MediaType may be Unspecified for USB or RAID devices. Check the product model in that case.'
