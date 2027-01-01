# restore.ps1 - one line on a new Windows notebook, any user name:   irm <address of this file> | iex
# Puts the Claude Code CLI setup back from the owner's private GitHub copy. This file holds no secret.
# Order: 1 Claude Code (official installer)   2 GitHub client (official, no admin) + sign-in in the browser with a code
#        3 the private copy: setup, rules, skills, scripts, memory, then the locked key bundle (passphrase asked once)
#        4 work can continue; the results bundles follow in the background.
# -Store <folder> = an offline copy in place of GitHub (folders repo\ and release\): steps 1 and 2 are left out.
param([string]$Target = $env:USERPROFILE, [string]$Store = '', [string]$PassFile = '', [string]$Work = '', [switch]$NoRaw, [switch]$RawWait)

function Invoke-CliRestore {
    param([string]$Target = $env:USERPROFILE, [string]$Store = '', [string]$PassFile = '', [string]$Work = '', [switch]$NoRaw, [switch]$RawWait)
    $ErrorActionPreference = 'Stop'
    $Repo = 'mrdtrmt-tixko/claude-memory'; $Tag = 'kit'; $gh = ''; $exe = ''   # $gh is set only after the signature check of the client
    trap {   # a stop after the sign-in never leaves it behind
        if ($gh) {
            $null = cmd /c "`"$gh`" auth logout --hostname github.com 2>&1"
            if ($LASTEXITCODE) {   # GitHub did not take the sign-out: the client kept the sign-in, so it is removed on this PC only
                $o = cmd /c "`"$gh`" auth logout --hostname github.com --no-revoke 2>&1"
                if (-not $LASTEXITCODE) { 'GitHub sign-in removed from this PC; GitHub did not confirm the sign-out: remove GitHub CLI on github.com, Settings, Applications' }
                elseif ("$o" -notmatch 'not logged in') { "WARN the GitHub sign-in is still on this PC: $o" }
            }
        } elseif ($exe) { 'The GitHub client did not pass its check and was not started: this run made no GitHub sign-in on this PC' }
        break
    }
    $Target = [IO.Path]::GetFullPath($Target).TrimEnd('\'); $online = -not $Store
    if (-not $Work) { $Work = Join-Path $env:TEMP ('cli-restore-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) }
    if (-not (Test-Path -LiteralPath $Work)) { New-Item -ItemType Directory -Force $Work | Out-Null }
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
    if (@($env:Path -split ';' | ForEach-Object { $_.TrimEnd('\') }) -notcontains $bin) { $env:Path = "$bin;$env:Path" }
    if ($online) {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true); $path = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
        if (@($path -split ';' | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') }) -notcontains $bin) { $key.SetValue('Path', ($path.TrimEnd(';') + ';%USERPROFILE%\.local\bin').TrimStart(';'), 'ExpandString') }
        $key.Close()
    }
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
            $exe = "$Work\gh\bin\gh.exe"
            $sg = Get-AuthenticodeSignature -LiteralPath $exe
            if ($sg.Status -ne 'Valid' -or $sg.SignerCertificate.Subject -notlike '*O="GitHub, Inc."*') { throw 'GitHub client: its signature is not valid' }
            $gh = $exe
            $null = cmd /c "`"$gh`" auth status --hostname github.com 2>&1"
            if ($LASTEXITCODE) {
                'Sign in to GitHub: press Enter, the browser opens; paste the code there with Ctrl+V (it is copied for you) or type it.'
                & $gh auth login --hostname github.com --git-protocol ssh --web --skip-ssh-key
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
Invoke-CliRestore @PSBoundParameters
if ($MyInvocation.MyCommand.Path) { exit $script:CliRestoreRc }
