$ErrorActionPreference = 'Stop'

Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)

$psql = "C:\Program Files\PostgreSQL\17\bin\psql.exe"
$createdb = "C:\Program Files\PostgreSQL\17\bin\createdb.exe"
$bash = "C:\Program Files\Git\bin\bash.exe"

$env:PGHOST = "localhost"
$env:PGPORT = "5433"
$env:PGUSER = "postgres"
$env:PGCLIENTENCODING = "UTF8"
$env:PGOPTIONS = "-c timezone=Europe/Istanbul"
$env:PSQL = $psql.Replace('\','/')

$evidence = Join-Path (Get-Location).Path "docs/evidence/promo_repeat"

New-Item -ItemType Directory -Force -Path $evidence | Out-Null

$utf8 = New-Object System.Text.UTF8Encoding($false)

$secret = Read-Host "PostgreSQL password" -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
$previousPassword = $env:PGPASSWORD

$baselines = @()
$summary = @()

try {
    $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)

    foreach ($run in 1..2) {

        $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $db = "ladin_tickets_promo_feedback_${stamp}_$run"

        Write-Host "`n===== RUN $run =====" -ForegroundColor Cyan

        & $createdb -w $db

        if ($LASTEXITCODE -ne 0) {
            throw "Database creation failed."
        }

        & $bash build.sh $db

        if ($LASTEXITCODE -ne 0) {
            throw "Build failed."
        }

        & $psql -X -w -d $db -P pager=off `
            -v ON_ERROR_STOP=1 `
            -f concurrency/05_promo_feedback_setup.sql

        if ($LASTEXITCODE -ne 0) {
            throw "Setup failed."
        }

        $baselineQuery = "SELECT b.initial_usage,b.initial_remaining,b.maximum_uses,b.initial_bookings,(SELECT string_agg(format('%s:%s:%s',performance_id,seat_id,initial_history_count),',' ORDER BY slot) FROM promo_feedback_lab.fixture) FROM promo_feedback_lab.baseline b;"

        $initial = (& $psql -X -w -d $db -At -v ON_ERROR_STOP=1 -c $baselineQuery) -join "`n"

        if ($LASTEXITCODE -ne 0 -or $initial -notmatch '^0\|1\|1\|0\|') {
            throw "Invalid initial state."
        }

        $baselines += $initial

        [IO.File]::WriteAllText(
            (Join-Path $evidence "Run_${run}_Initial_State.txt"),
            $initial,
            $utf8
        )

        Write-Host "Initial state: $initial"

        $a = Start-Process `
            -FilePath $psql `
            -ArgumentList @(
                '-X','-w','-d',$db,
                '-P','pager=off',
                '-f','concurrency/05_promo_feedback_A.sql'
            ) `
            -RedirectStandardOutput (Join-Path $evidence "Run_${run}_A.txt") `
            -RedirectStandardError (Join-Path $evidence "Run_${run}_A_Errors.txt") `
            -NoNewWindow -PassThru

        $null = $a.Handle

        $aReady = $false

        for ($i = 0; $i -lt 40; $i++) {

            $ready = & $psql -X -w -d $db -At -c "SELECT COUNT(*) FROM pg_stat_activity WHERE datname=current_database() AND application_name='cmpe351_feedback_A' AND wait_event='PgSleep';"

            if ("$ready".Trim() -eq "1") {
                $aReady = $true
                break
            }

            Start-Sleep -Milliseconds 200
        }

        if (-not $aReady) {
            throw "Session A did not reach the promotion lock window."
        }

        $b = Start-Process `
            -FilePath $psql `
            -ArgumentList @(
                '-X','-w','-d',$db,
                '-P','pager=off',
                '-f','concurrency/05_promo_feedback_B.sql'
            ) `
            -RedirectStandardOutput (Join-Path $evidence "Run_${run}_B.txt") `
            -RedirectStandardError (Join-Path $evidence "Run_${run}_B_Errors.txt") `
            -NoNewWindow -PassThru

        $null = $b.Handle

        $blocked = $false

        $lockQuery = "SELECT b.application_name,b.wait_event_type,b.wait_event,a.application_name FROM pg_stat_activity b JOIN pg_stat_activity a ON a.pid=ANY(pg_blocking_pids(b.pid)) WHERE b.datname=current_database() AND b.application_name='cmpe351_feedback_B' AND a.application_name='cmpe351_feedback_A';"

        for ($i = 0; $i -lt 40; $i++) {

            $lock = & $psql -X -w -d $db -At -c $lockQuery

            if ($lock -match 'cmpe351_feedback_B\|Lock\|') {

                [IO.File]::WriteAllText(
                    (Join-Path $evidence "Run_${run}_Lock.txt"),
                    ($lock -join "`n"),
                    $utf8
                )

                $blocked = $true
                break
            }

            Start-Sleep -Milliseconds 200
        }

        foreach ($process in @($a,$b)) {

            if (-not $process.WaitForExit(60000)) {
                $process.Kill()
                throw "Session timeout."
            }

            if ($process.ExitCode -ne 0) {
                throw "Unexpected session exit."
            }
        }

        if (-not $blocked) {
            throw "Actual lock contention was not observed."
        }

        $aLog = Get-Content (Join-Path $evidence "Run_${run}_A.txt") -Raw
        $bLog = Get-Content (Join-Path $evidence "Run_${run}_B.txt") -Raw
        $bError = Get-Content (Join-Path $evidence "Run_${run}_B_Errors.txt") -Raw

        if ($aLog -notmatch 'OBSERVED_REMAINING 1' -or
            $aLog -notmatch 'COMMIT_SQLSTATE 00000' -or
            $bLog -notmatch 'OBSERVED_REMAINING 1' -or
            $bLog -notmatch 'RESULT_SQLSTATE 23514' -or
            $bError -notmatch 'promo_redemption_limit') {

            throw "Unexpected concurrent transaction result."
        }

        $ErrorActionPreference = 'Continue'

        $result = @(
            & $psql -X -w -d $db -P pager=off `
                -v ON_ERROR_STOP=1 `
                -f concurrency/05_promo_feedback_verify.sql 2>&1 |
                ForEach-Object { $_.ToString() }
        )

        $code = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'

        [IO.File]::WriteAllLines(
            (Join-Path $evidence "Run_${run}_Final_Verification.txt"),
            [string[]]$result,
            $utf8
        )

        $result

        if ($code -ne 0) {
            throw "Final verification failed."
        }

        $summary += "PASS: Run $run - joint booking and promotion verification"
    }

    if ($baselines[0] -ne $baselines[1]) {
        throw "FAIL: The two initial states differ."
    }

    $summary += "PASS: Both runs used identical initial usage, quota, booking counts and fixture keys"
    $summary += "SUCCESS: Both repeated promotion concurrency experiments passed."

    [IO.File]::WriteAllLines(
        (Join-Path $evidence "summary.txt"),
        [string[]]$summary,
        $utf8
    )

    $summary

}
finally {
    $env:PGPASSWORD = $previousPassword
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
}