# restore.ps1 - on a new Windows notebook, any user name, in PowerShell:   irm <address of this file> | iex   It sets up the command
#        recovery claude
# and starts it at once: the Claude Code CLI setup comes back from the owner's private GitHub copy, then a Claude sign-in (any account), then claude.
# This file holds no secret.
# Order: 1 Claude Code (official installer)   2 GitHub client (official, no admin) + sign-in in the browser with a code
#        3 the private copy: setup, rules, skills, scripts, memory, then the locked key bundle (passphrase asked once)
#        4 Claude sign-in when there is none, claude starts in the work folder; the results bundles follow in the background.
# -Go = what the command passes. Any other parameter alone = the restore without the Claude sign-in and start.
# -Store <folder> = an offline copy in place of GitHub (folders repo\ and release\): steps 1 and 2 are left out.
param([string]$Target = $env:USERPROFILE, [string]$Store = '', [string]$PassFile = '', [string]$Work = '', [switch]$NoRaw, [switch]$RawWait, [switch]$Go)

function Add-BinPath([string]$Bin, [switch]$Save) {   # this window; -Save = the PATH of the user too
    if (@($env:Path -split ';' | ForEach-Object { $_.TrimEnd('\') }) -notcontains $Bin) { $env:Path = "$Bin;$env:Path" }
    if (-not $Save) { return }
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true); $path = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    if (@($path -split ';' | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') }) -notcontains $Bin) {
        $key.SetValue('Path', ($path.TrimEnd(';') + ';%USERPROFILE%\.local\bin').TrimStart(';'), 'ExpandString')
        [Environment]::SetEnvironmentVariable('CLI_RESTORE_SET', $null, 'User')   # sets nothing: tells Windows that new windows need the new PATH
    }
    $key.Close()
}

function Install-RecoveryCommand([string]$Target) {   # the command reads this file again at every run: always the newest one
    $ErrorActionPreference = 'Stop'
    $bin = "$([IO.Path]::GetFullPath($Target).TrimEnd('\'))\.local\bin"; [void][IO.Directory]::CreateDirectory($bin)
    $line = @(
        '@echo off'
        'if /i not "%~1"=="claude" echo Type: recovery claude& exit /b 1'
        'powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create((irm ''https://raw.githubusercontent.com/mrdtrmt-tixko/cli-restore/main/restore.ps1'' -TimeoutSec 60))) -Go"'
        'exit /b %errorlevel%'
    )
    $text = ($line -join "`r`n") + "`r`n"; $cmd = "$bin\recovery.cmd"
    if (-not (Test-Path -LiteralPath $cmd) -or [IO.File]::ReadAllText($cmd) -cne $text) { [IO.File]::WriteAllText($cmd, $text) }
    Add-BinPath $bin -Save
    'The command recovery claude is set up and starts now. Later runs: type it.'
}

function Start-CliWork([string]$Target) {   # after the restore: sign in when no Claude login is there, then claude in the work folder
    if ($script:CliRestoreRc -notin 0, 1) { return }
    $exe = "$Target\.local\bin\claude.exe"
    if (-not (Test-Path -LiteralPath $exe)) { 'STOP: Claude Code is not installed. Type recovery claude again.'; return }
    $v = [Environment]::GetEnvironmentVariables('User')   # what the restore has just set; this window is older
    foreach ($k in $v.Keys) { if ($k -notin 'Path', 'TEMP', 'TMP') { [Environment]::SetEnvironmentVariable($k, $v[$k], 'Process') } }
    $null = cmd /c "`"$exe`" auth status 2>&1"
    if ($LASTEXITCODE) {
        'Sign in to Claude: the browser opens. Any Claude account works.'
        $p = Start-Process $exe -ArgumentList 'auth login' -NoNewWindow -PassThru; $p.WaitForExit()   # -Wait would also wait for the browser
    }
    $say = 'director status'
    if ($script:CliRestoreRc -and (Test-Path -LiteralPath $script:CliRestoreLog)) { $say ="First read $($script:CliRestoreLog): its lines FAILED, KEPT and TODO are what the recovery left open; finish what you can. Then: director status" }
    $p = Start-Process $exe -ArgumentList "`"$say`"" -WorkingDirectory "$Target\work" -NoNewWindow -PassThru; $p.WaitForExit()
}

function Invoke-CliRestore {
    param([string]$Target = $env:USERPROFILE, [string]$Store = '', [string]$PassFile = '', [string]$Work = '', [switch]$NoRaw, [switch]$RawWait)
    $ErrorActionPreference = 'Stop'
    $Repo = 'mrdtrmt-tixko/claude-memory'; $Tag = 'kit'; $gh = ''
    trap { if ($gh) { $null = cmd /c "`"$gh`" auth logout --hostname github.com 2>&1" }; break }   # a stop after the sign-in never leaves it behind
    $Target = [IO.Path]::GetFullPath($Target).TrimEnd('\'); $online = -not $Store
    if (-not $Work) { $Work = Join-Path $env:TEMP ('cli-restore-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) }
    if (-not (Test-Path -LiteralPath $Work)) { New-Item -ItemType Directory -Force $Work | Out-Null }
    $script:CliRestoreLog = "$Work\restore.log"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    function Expand-Zip([string]$Zip, [string]$Dest) {   # long paths; no script module needed (a new Windows blocks those)
        $za = [IO.Compression.ZipFile]::OpenRead($Zip)
        try {
            foreach ($e in $za.Entries) {
                if (-not $e.Name) { continue }
                $rel = $e.FullName.Replace('/', '\'); if ($rel -match '(^|\\)\.\.(\\|$)' -or $rel.Contains(':')) { continue }
                $p = "\\?\$Dest\$rel"; [void][IO.Directory]::CreateDirectory($p.Substring(0, $p.LastIndexOf('\')))
                $i = $e.Open(); $o = [IO.File]::Create($p); try { $i.CopyTo($o) } finally { $o.Dispose(); $i.Dispose() }
            }
        } finally { $za.Dispose() }
    }

    # ---- 1. Claude Code first
    $bin = "$Target\.local\bin"
    if ($online -and -not (Test-Path -LiteralPath "$bin\claude.exe")) {
        'Step 1: Claude Code (official installer)'
        powershell.exe -NoProfile -ExecutionPolicy Bypass -Command 'irm https://claude.ai/install.ps1 | iex'
    }
    # its folder goes into PATH before the version is asked: the installer does not add it
    Add-BinPath $bin -Save:$online
    $ver = $null; try { $ver = @(& claude --version)[0] } catch { }
    if ($ver) { "Claude Code: $ver" } else { 'WARN Claude Code is not installed yet (irm https://claude.ai/install.ps1 | iex); the restore goes on' }

    # ---- 2. GitHub client + sign-in, 3. the private copy
    if ($online) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $pp = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
        try {
            'Step 2: GitHub client (official)'
            $rel = Invoke-RestMethod 'https://api.github.com/repos/cli/cli/releases/latest' -Headers @{ 'User-Agent' = 'cli-restore' } -TimeoutSec 60
            $as = @($rel.assets | Where-Object { $_.name -like '*_windows_amd64.zip' })[0]; if (-not $as) { throw 'GitHub client: no Windows zip in the latest release' }
            Invoke-WebRequest $as.browser_download_url -OutFile "$Work\gh.zip" -UseBasicParsing -TimeoutSec 600
            $fs = [IO.File]::OpenRead("$Work\gh.zip"); $sha = [Security.Cryptography.SHA256]::Create()
            try { $have = 'sha256:' + [BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-', '').ToLower() } finally { $fs.Dispose(); $sha.Dispose() }
            if ($as.digest -and $as.digest -ne $have) { throw 'GitHub client: the download does not match the published SHA256' }
            Expand-Zip "$Work\gh.zip" "$Work\gh"
            $gh = "$Work\gh\bin\gh.exe"
            $sg = Get-AuthenticodeSignature -LiteralPath $gh
            if ($sg.Status -ne 'Valid' -or $sg.SignerCertificate.Subject -notlike '*O="GitHub, Inc."*') { throw 'GitHub client: its signature is not valid' }
            $null = cmd /c "`"$gh`" auth status --hostname github.com 2>&1"
            if ($LASTEXITCODE) {
                'Sign in to GitHub: the browser opens; paste the code on that page (Ctrl+V; it is shown here too).'
                $env:GH_PROMPT_DISABLED = '1'   # no Enter and no question of the client; so the page is opened here
                Start-Process 'https://github.com/login/device'
                & $gh auth login --hostname github.com --git-protocol https --web --clipboard --skip-ssh-key
                if ($LASTEXITCODE) { throw 'the GitHub sign-in was not finished' }
            }
            'Step 3: the private copy'
            $t = [string](& $gh auth token --hostname github.com)
            try { Invoke-WebRequest "https://api.github.com/repos/$Repo/zipball/main" -Headers @{ Authorization = "Bearer $t"; 'User-Agent' = 'cli-restore' } -OutFile "$Work\tree.zip" -UseBasicParsing -TimeoutSec 900 } finally { $t = $null }
            Expand-Zip "$Work\tree.zip" "$Work\t"
            $tree = @(Get-ChildItem -LiteralPath "$Work\t" -Directory)[0].FullName
            $assets = "$Work\assets"; New-Item -ItemType Directory -Force $assets | Out-Null
            & $gh release download $Tag -R $Repo -p 'keys-*' -p 'rest-*' -D $assets
            if ($LASTEXITCODE) { throw "the locked bundles could not be fetched (Release $Tag of $Repo)" }
        } finally { $ProgressPreference = $pp }
    } else { $tree = "$Store\repo"; $assets = "$Store\release"; $gh = '' }

    $rg = "$tree\cli-kit\Scripts\cli-kit\restore-github.ps1"
    if (-not (Test-Path -LiteralPath $rg)) { throw "the private copy holds no restore kit ($rg)" }
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $rg, '-Tree', $tree, '-Assets', $assets, '-Target', $Target, '-Work', $Work, '-Repo', $Repo, '-Tag', $Tag)
    if ($PassFile) { $a += '-PassFile', $PassFile }; if ($gh) { $a += '-Gh', $gh }; if ($NoRaw) { $a += '-NoRaw' }; if ($RawWait) { $a += '-RawWait' }
    & powershell.exe @a
    $script:CliRestoreRc = $LASTEXITCODE
    "RESTORE-RESULT exit $LASTEXITCODE (0 = all in place, 1 = finished with a list or stopped by an error (STOP line above), 2 = nothing done, 3 = passphrase refused, 4 = bundle missing)"
}
if (-not $PSBoundParameters.Count) { Install-RecoveryCommand $Target; & "$Target\.local\bin\recovery.cmd" claude; return }
$null = $PSBoundParameters.Remove('Go')
Invoke-CliRestore @PSBoundParameters
if ($Go) { Start-CliWork $Target }
if ($Go -or $MyInvocation.MyCommand.Path) { exit $script:CliRestoreRc }
