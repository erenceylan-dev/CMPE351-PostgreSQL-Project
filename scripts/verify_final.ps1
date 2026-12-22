# Windows PowerShell 5.1, run from the repository. Creates a NEW database.
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
$psql = 'C:\Program Files\PostgreSQL\17\bin\psql.exe'
$createdb = 'C:\Program Files\PostgreSQL\17\bin\createdb.exe'
$bash = 'C:\Program Files\Git\bin\bash.exe'
foreach ($exe in @($psql,$createdb,$bash)) { if (!(Test-Path -LiteralPath $exe)) { throw "Missing: $exe" } }
$db = 'ladin_final_' + (Get-Date -Format 'yyyyMMdd_HHmmss')
$evidence = Join-Path (Get-Location) 'docs/evidence/final'
New-Item -ItemType Directory -Force -Path $evidence | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding($false)
$summary = New-Object 'System.Collections.Generic.List[string]'
$previous = @{}
foreach ($n in @('PGHOST','PGPORT','PGUSER','PGPASSWORD','PGOPTIONS','PGCLIENTENCODING','PSQL')) { $previous[$n] = [Environment]::GetEnvironmentVariable($n,'Process') }
function Invoke-Logged {
    param([string]$Name,[string]$Exe,[string[]]$Arguments)
    Write-Host "`n===== $Name =====" -ForegroundColor Cyan
    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $lines = @(& $Exe @Arguments 2>&1 | ForEach-Object { $_.ToString() }); $code=$LASTEXITCODE }
    finally { $ErrorActionPreference=$oldEap }
    [IO.File]::WriteAllLines((Join-Path $evidence "$Name.log"),[string[]]$lines,$utf8)
    $lines | Where-Object { $_ -match 'PASS|FAIL|SUCCESS|ERROR|FATAL|^Q\d{2}|^\(\d+ rows?\)|^ROLLBACK|^COMMIT' } | ForEach-Object { Write-Host $_ }
    if ($code -ne 0) { $lines | Select-Object -Last 30 | ForEach-Object { Write-Host $_ }; throw "$Name failed: $code" }
    $summary.Add("PASS: $Name (exit 0)")
}
try {
    $env:PGHOST='localhost'; $env:PGPORT='5433'; $env:PGUSER='postgres'
    $env:PGOPTIONS='-c timezone=Europe/Istanbul'; $env:PGCLIENTENCODING='UTF8'
    $env:PSQL=$psql.Replace('\','/')
    $secret=Read-Host 'PostgreSQL password (local only)' -AsSecureString
    $ptr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
    try { $env:PGPASSWORD=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr); $secret.Dispose() }
    Invoke-Logged '00_create_db' $createdb @('-w',$db)
    $timer=[Diagnostics.Stopwatch]::StartNew()
    Invoke-Logged '01_build' $bash @('build.sh',$db)
    $timer.Stop()
    $seconds=[Math]::Round($timer.Elapsed.TotalSeconds,2)
    $summary.Add("Build seconds: $seconds")
    Write-Host "Build seconds: $seconds"
    if ($seconds -ge 120) { throw 'Build exceeded 120 seconds.' }
    foreach ($script in @('20_seed_data_tests','20_function_tests','20_tests','20_query09_tests','20_query14_tests','20_query_result_tests','20_view_tests','21_security_tests','10_queries')) {
        if ($script -eq '20_query_result_tests') {

            $source = [IO.File]::ReadAllText(
                (Join-Path (Get-Location).Path 'sql/10_queries.sql')
            )

            $defs = [regex]::Matches(
                $source,
                "(?ms)^\\echo[ \t]+'(?<label>Q\d{2}[AB]?) [^']*'[ \t]*\r?\n(?<body>.*?);"
            )

            if ($defs.Count -ne 22) {
                throw "Expected 22 query definitions."
            }

            $tempSql = '\set ON_ERROR_STOP on' +
                "`nBEGIN;`nSET search_path TO ticket, public;`n"

            foreach ($d in $defs) {
                $name = $d.Groups['label'].Value.ToLowerInvariant() + '_actual'
                $body = $d.Groups['body'].Value.Trim()

                $tempSql += "CREATE TEMP VIEW $name AS`n$body;`n"
            }

            $tempSql += [IO.File]::ReadAllText(
                (Join-Path (Get-Location).Path 'sql/20_query_result_tests.sql')
            )

            $tempSql += "`nROLLBACK;`n"

            $generated = Join-Path $env:TEMP "ladin_final_query_tests.sql"

            [IO.File]::WriteAllText($generated,$tempSql,$utf8)

            try {
                Invoke-Logged $script $psql @(
                    '-X','-w','-d',$db,
                    '-P','pager=off',
                    '-v','ON_ERROR_STOP=1',
                    '-f',$generated
                )
            }
            finally {
                Remove-Item -LiteralPath $generated -ErrorAction SilentlyContinue
            }
        }
        else {
            Invoke-Logged $script $psql @('-X','-w','-d',$db,'-P','pager=off','-v','ON_ERROR_STOP=1','-f',"sql/$script.sql")
        }
    }
    Invoke-Logged '99_final_seed_regression' $psql @('-X','-w','-d',$db,'-P','pager=off','-v','ON_ERROR_STOP=1','-f','sql/20_seed_data_tests.sql')
    $summary.Add("Database: $db")
    $summary.Add('SUCCESS: Final integration tests completed.')
} finally {
    [IO.File]::WriteAllLines((Join-Path $evidence 'summary.txt'),$summary.ToArray(),$utf8)
    foreach ($n in $previous.Keys) { [Environment]::SetEnvironmentVariable($n,$previous[$n],'Process') }
}
Get-Content (Join-Path $evidence 'summary.txt')
