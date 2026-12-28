param(
  [string]$Port = 'COM8',
  [int]$Baud = 9600,
  [int]$IntervalSec = 30,
  [string]$TestEnv = 'S:\Dev\SmartHatch\.env.test',
  [string]$SecretEnv = "$env:USERPROFILE\.smarthatch\device-secret.env"
)

function Read-Env([string]$path) { $c=@{}; Get-Content $path | ForEach-Object { if ($_ -match '^([A-Z0-9_]+)=(.*)$') { $c[$matches[1]]=$matches[2].Trim() } }; return $c }
$test = Read-Env $TestEnv
$sec  = Read-Env $SecretEnv
$url  = $test['SUPABASE_URL'].TrimEnd('/') + '/functions/v1/sensor-ingest'
$anon = $test['SUPABASE_ANON_KEY']
$dev  = $sec['DEVICE_ID']
$key  = $sec['DEVICE_KEY']
$batch = '13'

$sp = New-Object System.IO.Ports.SerialPort($Port, $Baud, [System.IO.Ports.Parity]::None, 8, [System.IO.Ports.StopBits]::One)
$sp.ReadTimeout = 1200
$sp.DtrEnable = $false
$sp.RtsEnable = $false
try { $sp.Open() } catch { Write-Output "OPEN FAILED: $($_.Exception.Message)"; exit 1 }

Write-Output "[bridge] forwarding $Port @ $Baud to TEST batch $batch every $IntervalSec s"
$temp = $null
$hum = $null
$lastSeen = [datetime]::MinValue
$lastPost = [datetime]::MinValue

while ($true) {
  try {
    $line = $sp.ReadLine()
    if ($line) {
      if ($line -match 'Temperature:\s*([-0-9.]+)') { $temp = [double]$matches[1]; $lastSeen = Get-Date }
      elseif ($line -match 'Humidity:\s*([-0-9.]+)') { $hum = [double]$matches[1]; $lastSeen = Get-Date }
    }
  } catch [System.TimeoutException] {
  } catch {
    Write-Output "[bridge] serial error: $($_.Exception.Message)"
  }

  $now = Get-Date
  if ($null -ne $temp -and $null -ne $hum -and ($now - $lastSeen).TotalSeconds -lt 20 -and ($now - $lastPost).TotalSeconds -ge $IntervalSec) {
    $lastPost = $now
    $sample = 'bridge-' + $now.ToString('yyyyMMddHHmmss')
    $iso = $now.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
    $nonceBytes = New-Object byte[] 16
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($nonceBytes)
    $nonce = -join ($nonceBytes | ForEach-Object { $_.ToString('x2') })
    $body = @{
      schema_version = 2
      batch_id = $batch
      sample_id = $sample
      temperature_c = $temp
      humidity_percent = $hum
      temperature_status = 'valid'
      humidity_status = 'valid'
      measured_at = $iso
      clock_status = 'synced'
      firmware_version = 'bench-bridge-v20'
    } | ConvertTo-Json -Compress
    $h = @{
      Authorization = "Bearer $anon"
      'X-Device-Id' = $dev
      'X-Device-Key' = $key
      'X-Request-Nonce' = $nonce
      'X-Request-Timestamp' = $iso
      'Content-Type' = 'application/json'
    }
    try {
      $r = Invoke-WebRequest -Uri $url -Method POST -Headers $h -Body $body -UseBasicParsing -TimeoutSec 30
      Write-Output "[bridge] http=$($r.StatusCode) sample=$sample t=$temp h=$hum"
    } catch {
      $resp = $_.Exception.Response
      if ($resp) { Write-Output "[bridge] http=$([int]$resp.StatusCode) sample=$sample" } else { Write-Output "[bridge] error=$($_.Exception.Message)" }
    }
  }
  Start-Sleep -Milliseconds 250
}
