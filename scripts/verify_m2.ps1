# Run from repository root, Windows PowerShell 5.1 or later.
# Creates two NEW databases; never drops an existing database or pushes Git.
param(
    [string]$PgBin = 'C:\Program Files\PostgreSQL\17\bin',
    [string]$Bash = 'C:\Program Files\Git\bin\bash.exe',
    [string]$PgHost = 'localhost',
    [int]$PgPort = 5433,
    [string]$PgUser = 'postgres'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root
$utf8 = New-Object System.Text.UTF8Encoding($false)
$psql = Join-Path $PgBin 'psql.exe'
$createdb = Join-Path $PgBin 'createdb.exe'
foreach ($p in @($psql,$createdb,$Bash)) { if (!(Test-Path -LiteralPath $p)) { throw "Missing executable: $p" } }
$required = @('sql/00_reset.sql','sql/01_schema.sql','sql/04_views.sql','sql/06_seed.sql','sql/10_queries.sql','sql/20_core_schema_tests.sql','sql/20_seat_uniqueness_tests.sql','sql/20_relational_schema_tests.sql','sql/20_seed_data_tests.sql','sql/20_query09_tests.sql','sql/20_query14_tests.sql','sql/20_view_tests.sql','sql/20_query_result_tests.sql','sql/B2_Verification.sql','sql/B2_Negative_Test.sql','sql/20_specialization_negative_test.sql','build.sh','docs/README_M2_SECTION.md')
foreach ($p in $required) { if (!(Test-Path -LiteralPath $p)) { throw "Missing required project file: $p" } }
# Fail closed if the reset contains any unexpected executable SQL. M2 reset
# needs only the ticket schema; role management is a Final milestone task.
$reset = [IO.File]::ReadAllText((Join-Path $root 'sql/00_reset.sql'))
$reset = [regex]::Replace($reset,'(?s)/\*.*?\*/','')
$reset = [regex]::Replace($reset,'(?m)--[^\r\n]*','')
$reset = [regex]::Replace($reset,'(?m)^\s*\\set\s+ON_ERROR_STOP\s+(?:on|1)\s*$','')
$resetStatements = @($reset -split ';' | ForEach-Object { ($_ -replace '\s+',' ').Trim() } | Where-Object { $_ })
$allowedReset = '^(BEGIN(?: TRANSACTION)?|COMMIT|DROP SCHEMA (?:IF EXISTS )?"?ticket"?(?: CASCADE| RESTRICT)?|CREATE SCHEMA (?:IF NOT EXISTS )?"?ticket"?|SET search_path (?:TO|=) ticket, ?public)$'
foreach ($s in $resetStatements) { if ($s -notmatch $allowedReset) { throw "Unexpected reset statement; inspect before continuing: $s" } }
if (-not ($resetStatements -match '^DROP SCHEMA ') -or -not ($resetStatements -match '^CREATE SCHEMA ')) { throw 'Reset must drop and create only ticket.' }
Write-Host 'PASS: Reset script is limited to the ticket schema.' -ForegroundColor Green

$source = [IO.File]::ReadAllText((Join-Path $root 'sql/10_queries.sql'))
$defs = [regex]::Matches($source,"(?ms)^\\echo[ \t]+'(?<label>Q\d{2}[AB]?) [^']*'[ \t]*\r?\n(?<body>.*?);")
$comments = [regex]::Matches($source,'(?m)^-- Expected rows[^:\r\n]*:\s*(\d+)\s*$')
$labels = @('Q01','Q02','Q03A','Q03B','Q04','Q05','Q06','Q07','Q08','Q09','Q10','Q11','Q12','Q13','Q14','Q15A','Q15B','Q16','Q17','Q18','Q19','Q20')
if ($defs.Count -ne 22 -or $comments.Count -ne 22) { throw 'Expected 22 labeled queries and 22 expected-row comments.' }
$expected = [ordered]@{}
for ($i=0; $i -lt 22; $i++) {
    $label = $defs[$i].Groups['label'].Value
    if ($label -ne $labels[$i]) { throw "Unexpected query order: $label" }
    $expected[$label] = [int]$comments[$i].Groups[1].Value
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$db = "ladin_tickets_m2_$stamp"
$schemaDb = "ladin_m2_schema_$stamp"
$evidence = Join-Path $root 'docs/evidence/m2'
New-Item -ItemType Directory -Force -Path $evidence | Out-Null
$testSummary = New-Object 'System.Collections.Generic.List[string]'
$proof = Join-Path $root 'docs/M2_Integration_Test_Results.md'
$generated = Join-Path ([IO.Path]::GetTempPath()) "ladin_query_content_$stamp.sql"
$previous = @{}
foreach ($n in @('PGHOST','PGPORT','PGUSER','PGPASSWORD','PGOPTIONS','PGCLIENTENCODING','PSQL')) { $previous[$n] = [Environment]::GetEnvironmentVariable($n,'Process') }

function Invoke-Logged {
    param([string]$Name,[string]$Exe,[string[]]$Arguments,[string]$ExpectedError='')
    Write-Host "`n===== $Name =====" -ForegroundColor Cyan
    # Windows PowerShell represents native stderr as ErrorRecord. Capture
    # it as text and use the actual process exit code for pass/fail.
    $oldEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $lines = @(& $Exe @Arguments 2>&1 | ForEach-Object { $_.ToString() }); $code = $LASTEXITCODE }
    finally { $ErrorActionPreference = $oldEap }
    [IO.File]::WriteAllLines((Join-Path $evidence "$Name.log"),[string[]]$lines,$utf8)
    $lines | Where-Object { $_ -match 'PASS:|FAIL:|SUCCESS:|ERROR:|FATAL:|^Q\d{2}|^\(\d+ rows?\)|^ROLLBACK|^COMMIT|^difference|MISSING|UNEXPECTED' } | ForEach-Object { Write-Host $_ }
    Write-Host "Exit code: $code"
    if ($ExpectedError) {
        if ($code -ne 3 -or -not (($lines -join "`n") -match $ExpectedError)) { throw "$Name did not fail with the intended SQL error. Inspect docs/evidence/m2/$Name.log" }
        $testSummary.Add("| $Name | Expected SQL failure, exit $code | PASS |")
    } else {
        if ($code -ne 0) { $lines | Select-Object -Last 30 | ForEach-Object { Write-Host $_ }; throw "$Name failed. Inspect docs/evidence/m2/$Name.log" }
        $testSummary.Add("| $Name | Exit $code | PASS |")
    }
    return [pscustomobject]@{Lines=$lines;ExitCode=$code}
}
function Invoke-Sql {
    param([string]$Name,[string]$Database,[string[]]$Files,[string]$ExpectedError='')
    $a = @('-X','-w','-d',$Database,'-v','ON_ERROR_STOP=1','-P','pager=off','-P','footer=on','-P','format=aligned')
    foreach ($f in $Files) { $a += @('-f',$f) }
    Invoke-Logged -Name $Name -Exe $psql -Arguments $a -ExpectedError $ExpectedError
}

try {
    $env:PGHOST = $PgHost; $env:PGPORT = "$PgPort"; $env:PGUSER = $PgUser
    $env:PGOPTIONS = '-c timezone=Europe/Istanbul'; $env:PGCLIENTENCODING = 'UTF8'
    $env:PSQL = $psql.Replace('\','/')
    # Prompt once, do not save password in a file, history, or Git. libpq
    # reads this temporary process environment variable; restored in finally.
    $secret = Read-Host 'PostgreSQL password (local only)' -AsSecureString
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
    try { $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr); $secret.Dispose() }

    $version = Invoke-Logged -Name '00_server_version' -Exe $psql -Arguments @('-X','-w','-d','postgres','-At','-c','SHOW server_version;')
    $serverVersion = ($version.Lines -join ' ').Trim()
    if ($serverVersion -notmatch '^17\.') { throw "Expected PostgreSQL 17; server reported $serverVersion" }
    $null = Invoke-Logged -Name '01_create_schema_test_db' -Exe $createdb -Arguments @('-w',$schemaDb)
    $null = Invoke-Logged -Name '02_create_fresh_build_db' -Exe $createdb -Arguments @('-w',$db)
    foreach ($t in @('core_schema','seat_uniqueness','relational_schema')) {
        # Recreate scratch schema before each suite; identity-sequence effects
        # from rolled-back fixtures never reach the final seeded database.
        $null = Invoke-Sql -Name "03_$t" -Database $schemaDb -Files @('sql/00_reset.sql','sql/01_schema.sql',"sql/20_${t}_tests.sql")
    }
    $start = [Diagnostics.Stopwatch]::StartNew()
    $null = Invoke-Logged -Name '04_fresh_bash_build' -Exe $Bash -Arguments @('build.sh',$db)
    $start.Stop()
    $seconds = [Math]::Round($start.Elapsed.TotalSeconds,3)
    Write-Host "Actual build duration: $seconds seconds" -ForegroundColor Green
    if ($start.Elapsed.TotalSeconds -ge 120) { throw "Build exceeds the 120-second requirement: $seconds s" }
    $testSummary.Add("| Fresh build timing | $seconds seconds, limit < 120 | PASS |")

    $null = Invoke-Sql -Name '05_b2_negative' -Database $db -Files @('sql/B2_Negative_Test.sql') -ExpectedError 'ERROR:\s+FAIL: Missing rows after reconstruction'
    $null = Invoke-Sql -Name '06_b2_positive' -Database $db -Files @('sql/B2_Verification.sql')
    $null = Invoke-Sql -Name '07_specialization_negative' -Database $db -Files @('sql/20_specialization_negative_test.sql') -ExpectedError 'ERROR:\s+FAIL: Invalid event specialization'
    $seed = Invoke-Sql -Name '08_seed_after_negative' -Database $db -Files @('sql/20_seed_data_tests.sql')
    $seedPass = @($seed.Lines | Where-Object { $_ -match 'NOTICE:\s+PASS:' }).Count
    if ($seedPass -ne 31) { throw "Expected 31 seed checks, observed $seedPass" }
    $null = Invoke-Sql -Name '09_q09' -Database $db -Files @('sql/20_query09_tests.sql')
    $null = Invoke-Sql -Name '10_q14' -Database $db -Files @('sql/20_query14_tests.sql')
    $views = Invoke-Sql -Name '11_views' -Database $db -Files @('sql/20_view_tests.sql')
    $viewPass = @($views.Lines | Where-Object { $_ -match 'NOTICE:\s+PASS:' }).Count
    if ($viewPass -ne 10) { throw "Expected 10 view checks, observed $viewPass" }
    $finalSeed = Invoke-Sql -Name '12_seed_after_rollbacks' -Database $db -Files @('sql/20_seed_data_tests.sql')
    if (@($finalSeed.Lines | Where-Object { $_ -match 'NOTICE:\s+PASS:' }).Count -ne 31) { throw 'Post-rollback seed verification incomplete.' }

    $queries = Invoke-Sql -Name '13_all_queries' -Database $db -Files @('sql/10_queries.sql')
    $actual = [ordered]@{}; $current = ''
    foreach ($line in $queries.Lines) {
        if ($line -match '^(Q\d{2}[AB]?)\s+-') { $current=$Matches[1] }
        elseif ($current -and $line -match '^\((\d+) rows?\)\s*$') { $actual[$current]=[int]$Matches[1]; $current='' }
    }
    if ($actual.Count -ne 22) { throw "Expected 22 result sets, saw $($actual.Count)" }
    $countRows = @()
    foreach ($k in $expected.Keys) {
        if (-not $actual.Contains($k) -or $actual[$k] -ne $expected[$k]) { throw "Row count mismatch $k : expected $($expected[$k]), actual $($actual[$k])" }
        $countRows += "| $k | $($expected[$k]) | $($actual[$k]) | PASS |"
    }
    Write-Host 'PASS: All 22 actual query result counts match comments.' -ForegroundColor Green

    # Materialize the CURRENT query definitions as temporary views, not an
    # old copied version. The assertion file checks their actual contents.
    $tempSql = '\set ON_ERROR_STOP on' + "`nBEGIN;`nSET search_path TO ticket, public;`n"
    foreach ($d in $defs) {
        $n = $d.Groups['label'].Value.ToLowerInvariant() + '_actual'
        $body = $d.Groups['body'].Value.Trim()
        $tempSql += "CREATE TEMP VIEW $n AS`n$body;`n"
    }
    $tempSql += [IO.File]::ReadAllText((Join-Path $root 'sql/20_query_result_tests.sql')) + "`nROLLBACK;`n"
    [IO.File]::WriteAllText($generated,$tempSql,$utf8)
    $null = Invoke-Sql -Name '14_query_content' -Database $db -Files @($generated)

    $catalogSql = @'
DO $$
BEGIN
 IF (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='ticket' AND table_type='BASE TABLE')<>25 THEN RAISE EXCEPTION 'FAIL: Table count'; END IF;
 IF (SELECT COUNT(*) FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE n.nspname='ticket' AND t.typtype='e')<>4 THEN RAISE EXCEPTION 'FAIL: Enum count'; END IF;
 IF EXISTS (SELECT 1 FROM information_schema.tables t WHERE t.table_schema='ticket' AND t.table_type='BASE TABLE' AND NOT EXISTS (SELECT 1 FROM information_schema.table_constraints c WHERE c.table_schema=t.table_schema AND c.table_name=t.table_name AND c.constraint_type='PRIMARY KEY')) THEN RAISE EXCEPTION 'FAIL: Missing primary key'; END IF;
 IF EXISTS (SELECT name FROM (VALUES ('organizer'),('customer'),('venue'),('seat'),('event'),('performance'),('booking'),('booking_line'),('promo_code'),('seat_status_history'),('staff'),('audit_log')) AS required(name) EXCEPT SELECT table_name FROM information_schema.tables WHERE table_schema='ticket' AND table_type='BASE TABLE') THEN RAISE EXCEPTION 'FAIL: Required catalog table missing'; END IF;
 RAISE NOTICE 'PASS: 25 base tables, 4 enums, primary keys and required names';
END;
$$;
SELECT 'v_seat_availability' AS view_name,COUNT(*) AS row_count FROM ticket.v_seat_availability
UNION ALL SELECT 'v_open_bookings',COUNT(*) FROM ticket.v_open_bookings
UNION ALL SELECT 'v_monthly_sales',COUNT(*) FROM ticket.v_monthly_sales
UNION ALL SELECT 'v_booking_balance',COUNT(*) FROM ticket.v_booking_balance
UNION ALL SELECT 'v_organizer_directory',COUNT(*) FROM ticket.v_organizer_directory;
SELECT * FROM ticket.v_seat_availability ORDER BY performance_id LIMIT 3;
SELECT * FROM ticket.v_open_bookings ORDER BY booking_id LIMIT 3;
SELECT * FROM ticket.v_monthly_sales ORDER BY month_start LIMIT 3;
SELECT * FROM ticket.v_booking_balance ORDER BY booking_id LIMIT 3;
SELECT * FROM ticket.v_organizer_directory ORDER BY organizer_id LIMIT 3;
'@
    [IO.File]::WriteAllText($generated,$catalogSql,$utf8)
    $catalog = Invoke-Sql -Name '15_catalog_and_open_views' -Database $db -Files @($generated)
    $catalog.Lines | ForEach-Object { Write-Host $_ }
    $viewRows = @($catalog.Lines | Where-Object { $_ -match '^\s*v_(seat_availability|open_bookings|monthly_sales|booking_balance|organizer_directory)\s*\|' })
    if ($viewRows.Count -ne 5) { throw 'Five view counts not captured.' }

    # Update README only after successful verification; preserve earlier text
    # and the required first-line scenario. Replace the section on reruns.
    $readmePath = Join-Path $root 'README.md'
    $readme = [IO.File]::ReadAllText($readmePath)
    if ($readme -notmatch '^Scenario: S4') { throw 'README first line must identify Scenario: S4.' }
    $section = [IO.File]::ReadAllText((Join-Path $root 'docs/README_M2_SECTION.md')).Trim()
    $readme = [regex]::Replace($readme,'(?s)\s*<!-- BEGIN M2 BUILD GUIDE -->.*?<!-- END M2 BUILD GUIDE -->','')
    foreach ($task in @('Database schema implementation','Sample data generation','SQL queries and views')) { $readme = $readme.Replace("- [ ] $task","- [x] $task") }
    [IO.File]::WriteAllText($readmePath,$readme.TrimEnd()+"`n`n"+$section+"`n",$utf8)
    $attrsPath = Join-Path $root '.gitattributes'
    $attrs = if (Test-Path -LiteralPath $attrsPath) { [IO.File]::ReadAllText($attrsPath) } else { '' }
    if ($attrs -notmatch '(?m)^\*\.sh\s+text\s+eol=lf\s*$') {
        [IO.File]::WriteAllText($attrsPath,$attrs.TrimEnd()+"`n*.sh text eol=lf`n",$utf8)
    }

    $doc = @(
        '# M2 - Fresh-build integration test results','',
        "Executed locally: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')", "PostgreSQL server: $serverVersion", "Fresh database: $db", "Separate schema-test database: $schemaDb", "Actual Bash build duration: $seconds seconds (limit < 120).", '',
        '## Execution evidence','', '| Stage | Observed result | Status |','|---|---|---|'
    ) + $testSummary.ToArray() + @('',"Seed checks before and after controlled tests: $seedPass/31 and 31/31.","View assertions: $viewPass/10.",'Two intentional negative scripts were required to return their specific SQL errors; all other commands returned exit code 0.','', '## Query result count verification','', '| Query | Source comment | Actual | Status |','|---|---:|---:|---|') + $countRows + @('', '## Five view counts (time-dependent open-booking count)','', '```text') + $viewRows + @('```','', '## Reproduction and scope','', 'See README.md and docs/evidence/m2/ for actual captured console logs. The query-content assertions are executed against temporary views generated from the current query file; the views test includes exact-key, threshold, financial fan-out and WITH CHECK OPTION cases. Temporary fixture changes were rolled back, and the repeated seed checks passed. The 300,000-row performance dataset and Final-stage routines, triggers, permissions and concurrency tests are excluded from this M2 build.','')
    [IO.File]::WriteAllLines($proof,[string[]]$doc,$utf8)
    Write-Host "`nSUCCESS: M2 fresh-build verification complete." -ForegroundColor Green
    Write-Host "Build seconds: $seconds; 22/22 query result sets; $seedPass/31 seed checks; $viewPass/10 view assertions."
    Write-Host "Evidence: docs/M2_Integration_Test_Results.md and docs/evidence/m2/"
    Write-Host "Verification databases retained: $db, $schemaDb"
}
finally {
    if (Test-Path -LiteralPath $generated) { Remove-Item -LiteralPath $generated -Force }
    foreach ($n in $previous.Keys) { [Environment]::SetEnvironmentVariable($n,$previous[$n],'Process') }
}
