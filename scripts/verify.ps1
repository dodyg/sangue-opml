#requires -Version 7
<#
Runs the full local verification for sangue-opml.

  pwsh -File scripts/verify.ps1
  pwsh -File scripts/verify.ps1 -BenchFile C:\path\to\big.opml
  pwsh -File scripts/verify.ps1 -SkipBench

Steps: blood check, blood lint, blood test, build the CLI and examples, smoke-test
the CLI (check, idempotent format, subscriptions), and run a short benchmark when a
reference file is given.
#>
param(
    [string]$Exe = ".\sangue-opml.exe",
    [string]$ExamplesExe = ".\sangue-opml-examples.exe",
    [string]$BenchFile = "",
    [switch]$SkipBench
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    function Invoke-Gate {
        param([string]$Label, [string[]]$BloodArgs)
        Write-Host "== $Label"
        & blood @BloodArgs
        if ($LASTEXITCODE -ne 0) {
            throw "$Label failed (exit $LASTEXITCODE)"
        }
    }

    Invoke-Gate "check" @("check")
    Invoke-Gate "lint" @("lint")
    Invoke-Gate "test" @("test")
    Invoke-Gate "build cli" @("build", "sangue.opml.cli.main", "-o", $Exe)
    Invoke-Gate "build examples" @("build", "sangue.opml.examples.main", "-o", $ExamplesExe)

    Write-Host "== CLI smoke test"
    $temp = [System.IO.Path]::GetTempPath()
    $sample = Join-Path $temp "sangue-opml-smoke.opml"
    $formatted = Join-Path $temp "sangue-opml-smoke-formatted.opml"
    $xml = @'
<?xml version="1.0" encoding="UTF-8"?>
<opml version="2.0">
	<head>
		<title>Smoke</title>
		<expansionState>1, 2</expansionState>
	</head>
	<body>
		<outline text="Group">
			<outline text="Feed" type="rss" xmlUrl="https://example.com/feed.xml"/>
		</outline>
	</body>
</opml>
'@
    Set-Content -LiteralPath $sample -Value $xml -Encoding utf8
    try {
        $check = (& $Exe check $sample) -join ""
        if ($LASTEXITCODE -ne 0 -or $check -ne "ok version=2.0 outlines=2") {
            throw "CLI check smoke failed: $check"
        }
        $first = (& $Exe format $sample) -join "`n"
        if ($LASTEXITCODE -ne 0) {
            throw "CLI format smoke failed"
        }
        Set-Content -LiteralPath $formatted -Value $first -NoNewline -Encoding utf8
        $second = (& $Exe format $formatted) -join "`n"
        if ($second -ne $first) {
            throw "CLI format output is not idempotent"
        }
        $subs = (& $Exe subscriptions $sample) -join "`n"
        if ($subs -ne "https://example.com/feed.xml") {
            throw "CLI subscriptions smoke failed: $subs"
        }
        $exampleOut = & $ExamplesExe
        if ($LASTEXITCODE -ne 0 -or $exampleOut -notcontains "https://example.com/feed.xml") {
            throw "example smoke failed"
        }
    } finally {
        Remove-Item -LiteralPath $sample, $formatted -ErrorAction SilentlyContinue
    }

    if (-not $SkipBench) {
        if ($BenchFile) {
            if (-not (Test-Path -LiteralPath $BenchFile)) {
                throw "benchmark file not found: $BenchFile"
            }
            Write-Host "== benchmark ($BenchFile, 5 iterations)"
            & $Exe bench $BenchFile 5
            if ($LASTEXITCODE -ne 0) {
                throw "benchmark failed (exit $LASTEXITCODE)"
            }
        } else {
            Write-Host "== benchmark skipped (pass -BenchFile to run one)"
        }
    }

    Write-Host "all verification steps passed"
} finally {
    Pop-Location
}
