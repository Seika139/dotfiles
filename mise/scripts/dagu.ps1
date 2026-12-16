param(
  [Parameter(Mandatory = $true)]
  [ValidateSet('status', 'start', 'stop')]
  [string]$Action,

  [string]$TaskName = 'Dagu',
  [string]$HealthUrl = 'http://127.0.0.1:8080/health'
)

$ErrorActionPreference = 'Stop'

function Get-DaguProcesses {
  Get-Process -Name 'dagu' -ErrorAction SilentlyContinue
}

function Test-DaguHealth {
  try {
    $res = Invoke-WebRequest -Uri $HealthUrl -UseBasicParsing -TimeoutSec 2
    return ($res.StatusCode -ge 200 -and $res.StatusCode -lt 300)
  } catch {
    return $false
  }
}

function Show-DaguStatus {
  $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
  $procs = @(Get-DaguProcesses)
  $healthy = Test-DaguHealth

  if ($task) {
    Write-Output "ScheduledTask ($TaskName): $($task.State)"
  } else {
    Write-Output "ScheduledTask ($TaskName): Not registered"
  }

  if ($procs.Count -gt 0) {
    $pids = ($procs | ForEach-Object { $_.Id }) -join ', '
    Write-Output "Process (dagu): Running (PID: $pids)"
  } else {
    Write-Output "Process (dagu): Stopped"
  }

  if ($healthy) {
    Write-Output "Web UI ($HealthUrl): OK"
  } else {
    Write-Output "Web UI ($HealthUrl): Unreachable"
  }
}

switch ($Action) {
  'status' {
    Show-DaguStatus
  }

  'start' {
    $procs = @(Get-DaguProcesses)
    if ($procs.Count -gt 0) {
      Write-Output "Dagu is already running."
      Show-DaguStatus
      exit 0
    }

    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $task) {
      Write-Error "Scheduled task '$TaskName' is not registered. Register it first or run 'dagu start-all' manually."
      exit 1
    }

    Start-ScheduledTask -TaskName $TaskName
    for ($i = 0; $i -lt 15; $i++) {
      Start-Sleep -Milliseconds 500
      if ((@(Get-DaguProcesses).Count -gt 0) -and (Test-DaguHealth)) {
        Write-Output "Dagu started."
        Show-DaguStatus
        exit 0
      }
    }

    Write-Warning "Start requested, but Web UI did not respond within timeout."
    Show-DaguStatus
    exit 1
  }

  'stop' {
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($task -and $task.State -eq 'Running') {
      Stop-ScheduledTask -TaskName $TaskName
      Start-Sleep -Milliseconds 500
    }

    $procs = @(Get-DaguProcesses)
    foreach ($p in $procs) {
      Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
    }

    Start-Sleep -Milliseconds 500
    $remaining = @(Get-DaguProcesses)
    if ($remaining.Count -gt 0) {
      Write-Error "Failed to stop all dagu processes."
      Show-DaguStatus
      exit 1
    }

    Write-Output "Dagu stopped."
    Show-DaguStatus
  }
}
