# Process-scoped SDK selection. Dot-source from a build entry; never edits PATH.
function Get-PhoneAgentFlutter([string]$Executable = '') {
    if ($Executable) { $candidate = $Executable }
    elseif ($env:FLUTTER) { $candidate = $env:FLUTTER }
    elseif ($env:FLUTTER_ROOT) { $candidate = Join-Path $env:FLUTTER_ROOT 'bin/flutter.bat' }
    else {
        $command = Get-Command flutter -CommandType Application -ErrorAction SilentlyContinue
        if (!$command) { throw 'Flutter SDK not found; set FLUTTER, FLUTTER_ROOT, or PATH explicitly.' }
        $candidate = $command.Source
    }
    if (!(Test-Path -LiteralPath $candidate -PathType Leaf)) {
        throw 'Selected Flutter SDK executable does not exist; no fallback was used.'
    }
    return (Resolve-Path -LiteralPath $candidate).Path
}

function Assert-PhoneAgentFlutterVersion([string]$Flutter, [string]$Repository) {
    $expectedFlutter = (Get-Content -LiteralPath (Join-Path $Repository '.flutter-version') -Raw -Encoding UTF8).Trim()
    $expectedDart = (Get-Content -LiteralPath (Join-Path $Repository '.dart-version') -Raw -Encoding UTF8).Trim()
    if ($expectedFlutter -notmatch '^\d+\.\d+\.\d+$' -or $expectedDart -notmatch '^\d+\.\d+\.\d+$') {
        throw 'Repository Flutter/Dart versions must be exact stable versions.'
    }
    $version = & $Flutter --version --machine | ConvertFrom-Json -ErrorAction Stop
    if ($LASTEXITCODE -ne 0 -or $version.dartSdkVersion -isnot [string] -or
        [string]::IsNullOrWhiteSpace($version.dartSdkVersion) -or
        $version.frameworkVersion -cne $expectedFlutter -or
        $version.dartSdkVersion.Split(' ')[0] -cne $expectedDart) {
        throw "Required Flutter $expectedFlutter / Dart $expectedDart; selected SDK does not match."
    }
}
