param(
  [switch]$SkipDataCopy
)

$ErrorActionPreference = 'Stop'
$backend = (Resolve-Path $PSScriptRoot).Path
$envPath = Join-Path $backend '.env'
if (-not (Test-Path -LiteralPath $envPath)) { throw 'backend/.env is missing.' }

function Read-EnvValue([string]$contents, [string]$key) {
  $match = [regex]::Match($contents, "(?m)^$([regex]::Escape($key))=(.*)$")
  if (-not $match.Success) { return $null }
  return $match.Groups[1].Value.Trim().Trim('"').Trim("'")
}

function Set-EnvValue([string]$contents, [string]$key, [string]$value) {
  $replacement = "$key=`"$value`""
  $pattern = "(?m)^$([regex]::Escape($key))=.*$"
  if ([regex]::IsMatch($contents, $pattern)) {
    return [regex]::Replace($contents, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $replacement })
  }
  return $contents.TrimEnd() + [Environment]::NewLine + $replacement + [Environment]::NewLine
}

function Run-Docker([string[]]$arguments) {
  & docker @arguments
  if ($LASTEXITCODE -ne 0) { throw "Docker command failed (exit $LASTEXITCODE)." }
}

function New-LocalPassword {
  $bytes = New-Object byte[] 24
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
  try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
  return [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
}

Push-Location $backend
try {
  $original = Get-Content -LiteralPath $envPath -Raw
  $sourceUrl = Read-EnvValue $original 'DIRECT_URL'
  if (-not $SkipDataCopy -and ($sourceUrl -notmatch '\.neon\.tech(?::\d+)?/')) {
    throw 'DIRECT_URL must point to the Neon direct endpoint for a data copy.'
  }
  if ($SkipDataCopy -and $sourceUrl -match '\.neon\.tech(?::\d+)?/') {
    throw 'SkipDataCopy is only for a previously restored local database; refusing an empty cutover.'
  }
  $password = Read-EnvValue $original 'POSTGRES_PASSWORD'
  $redisPassword = Read-EnvValue $original 'REDIS_PASSWORD'
  if (-not $password) { $password = New-LocalPassword }
  if (-not $redisPassword) { $redisPassword = New-LocalPassword }
  if ($password -notmatch '^[a-f0-9]{32,}$' -or $redisPassword -notmatch '^[a-f0-9]{32,}$') {
    throw 'Local Docker passwords must be hex strings of at least 32 characters.'
  }
  $pgPort = Read-EnvValue $original 'LAMBE_POSTGRES_HOST_PORT'
  $redisPort = Read-EnvValue $original 'LAMBE_REDIS_HOST_PORT'
  if (-not $pgPort) { $pgPort = '55433' }
  if (-not $redisPort) { $redisPort = '56380' }
  $localHostUrl = "postgresql://lambe:$password@127.0.0.1:$pgPort/lambe_booking"
  $localDockerUrl = "postgresql://lambe:$password@postgres:5432/lambe_booking"
  $redisHostUrl = "redis://:$redisPassword@127.0.0.1:$redisPort"

  $prepared = Set-EnvValue $original 'POSTGRES_PASSWORD' $password
  $prepared = Set-EnvValue $prepared 'REDIS_PASSWORD' $redisPassword
  $prepared = Set-EnvValue $prepared 'LAMBE_POSTGRES_HOST_PORT' $pgPort
  $prepared = Set-EnvValue $prepared 'LAMBE_REDIS_HOST_PORT' $redisPort
  $backupPath = Join-Path $backend '.env.neon-backup'
  if (-not (Test-Path -LiteralPath $backupPath)) { Copy-Item -LiteralPath $envPath -Destination $backupPath }
  [IO.File]::WriteAllText($envPath, $prepared, [Text.UTF8Encoding]::new($false))

  Run-Docker @('compose', 'config', '--quiet')
  Run-Docker @('compose', 'up', '-d', '--wait', 'postgres', 'redis')
  if (-not $SkipDataCopy) {
    $serverId = ([string](& docker compose ps -q lambe_server)).Trim()
    $monitorId = ([string](& docker compose ps -q ops_monitor)).Trim()
    Run-Docker @('compose', 'stop', 'lambe_server', 'ops_monitor')
    $switched = $false
    try {
      # Docker receives secrets from the process environment, not command arguments.
      $env:LAMBE_SOURCE_DATABASE_URL = $sourceUrl
      $env:LAMBE_LOCAL_DATABASE_URL = $localDockerUrl
      $tableCount = & docker run --rm --network lambe_default --env LAMBE_LOCAL_DATABASE_URL postgres:18-alpine sh -ec 'psql "$LAMBE_LOCAL_DATABASE_URL" -XAt -v ON_ERROR_STOP=1 -c "SELECT count(*) FROM pg_tables WHERE schemaname = ''public''"'
      if ($LASTEXITCODE -ne 0 -or ($tableCount | Select-Object -Last 1).Trim() -ne '0') {
        throw 'Local database is not empty or its state cannot be verified; no restore was attempted.'
      }
      Run-Docker @('volume', 'create', 'lambe_neon_export')
      Run-Docker @('run', '--rm', '--network', 'lambe_default', '--mount', 'type=volume,source=lambe_neon_export,target=/backup', '--env', 'LAMBE_SOURCE_DATABASE_URL', 'postgres:18-alpine', 'sh', '-ec', 'pg_dump --format=custom --no-owner --no-acl --file=/backup/neon.dump "$LAMBE_SOURCE_DATABASE_URL"')
      Run-Docker @('run', '--rm', '--network', 'lambe_default', '--mount', 'type=volume,source=lambe_neon_export,target=/backup,readonly', '--env', 'LAMBE_LOCAL_DATABASE_URL', 'postgres:18-alpine', 'sh', '-ec', 'pg_restore --exit-on-error --no-owner --no-acl --dbname="$LAMBE_LOCAL_DATABASE_URL" /backup/neon.dump')
      $migrationCount = & docker run --rm --network lambe_default --env LAMBE_LOCAL_DATABASE_URL postgres:18-alpine sh -ec 'psql "$LAMBE_LOCAL_DATABASE_URL" -XAt -v ON_ERROR_STOP=1 -c "SELECT count(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL"'
      if ($LASTEXITCODE -ne 0 -or [int]($migrationCount | Select-Object -Last 1) -lt 1) {
        throw 'Restored database has no completed Prisma migrations.'
      }
      $switched = $true
    } finally {
      Remove-Item Env:\LAMBE_SOURCE_DATABASE_URL -ErrorAction SilentlyContinue
      Remove-Item Env:\LAMBE_LOCAL_DATABASE_URL -ErrorAction SilentlyContinue
      if (-not $switched) {
        if ($serverId) { Run-Docker @('start', $serverId) }
        if ($monitorId) { Run-Docker @('start', $monitorId) }
      }
    }
  } else {
    $env:LAMBE_LOCAL_DATABASE_URL = $localDockerUrl
    try {
      $migrationCount = & docker run --rm --network lambe_default --env LAMBE_LOCAL_DATABASE_URL postgres:18-alpine sh -ec 'psql "$LAMBE_LOCAL_DATABASE_URL" -XAt -v ON_ERROR_STOP=1 -c "SELECT count(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL"'
      if ($LASTEXITCODE -ne 0 -or [int]($migrationCount | Select-Object -Last 1) -lt 1) {
        throw 'The local database has no completed Prisma migrations; refusing a data-free cutover.'
      }
    } finally {
      Remove-Item Env:\LAMBE_LOCAL_DATABASE_URL -ErrorAction SilentlyContinue
    }
  }

  $local = Set-EnvValue $prepared 'DATABASE_URL' $localHostUrl
  $local = Set-EnvValue $local 'DIRECT_URL' $localHostUrl
  $local = Set-EnvValue $local 'REDIS_URL' $redisHostUrl
  $local = Set-EnvValue $local 'REDIS_ENABLED' 'true'
  if ((Read-EnvValue $local 'COMPOSE_FILE') -in @('docker-compose.yml;docker-compose.cloud.yml', 'docker-compose.yml:docker-compose.cloud.yml')) {
    $local = Set-EnvValue $local 'COMPOSE_FILE' 'docker-compose.yml'
  }
  [IO.File]::WriteAllText($envPath, $local, [Text.UTF8Encoding]::new($false))
  Run-Docker @('compose', 'up', '-d', '--build', '--wait', 'lambe_server', 'ops_monitor')
  Write-Output "Local PostgreSQL and Redis are ready; restored Prisma migrations: $migrationCount"
} finally {
  Pop-Location
}
