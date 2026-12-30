<#
.SYNOPSIS
    Publishes the newest version of every game in the Builds folder that doesn't have a release yet, and the
    newest build of the launcher.

.DESCRIPTION
    The folder names say what everything is:

        Builds\Space Racer\0.0.1\...      the exported game
        Builds\Space Racer\0.0.2\...
        Builds\Space Racer\0.0.2.txt      optional: what's new in that version
        Builds\Space Racer\cover.png      optional, or cover.jpg; ideally 1600x900

    No game is public. Those in Builds go to the private repository for friends. Those in the folder Builds-Private
    next to it work the same way, but go to another private repository. Each has its own key, and a launcher shows the
    games that it has the key for. Only the launcher itself is public.

    Copies of template.cmd publish a single game, by setting GAME to its name and VERSIONS to the folder that
    holds its versions.

    Needs the GitHub command line tool (https://cli.github.com), signed in with: gh auth login
#>
[CmdletBinding()]
param(
    # The Builds folder next to publish.cmd, unless you say otherwise.
    [string] $Folder,
    [string] $Repo = 'kookooyama/popiregames-builds',
    [string] $FriendsRepo = 'kookooyama/popiregames-friends',
    [string] $PrivateRepo = 'kookooyama/popiregames-private',
    [string] $LauncherRepo = 'kookooyama/popiregameslauncher'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# Not a default value above, because Windows PowerShell doesn't know $PSScriptRoot there yet.
if (-not $Folder) { $Folder = Join-Path $PSScriptRoot '../Builds' }

# Runs gh and returns its output. gh reports failure through its exit code, which PowerShell doesn't check by itself.
function Invoke-Gh([string[]] $Arguments, [switch] $AllowNotFound) {
    $errors = [IO.Path]::GetTempFileName()
    try {
        # Windows PowerShell turns anything a program writes to stderr into an exception under 'Stop'.
        $ErrorActionPreference = 'Continue'
        $output = & gh @Arguments 2> $errors
        $code = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        if ($code -eq 0) { return ($output -join "`n") }

        $message = [IO.File]::ReadAllText($errors).Trim()
        if ($AllowNotFound -and $message -match 'HTTP 404') { return $null }
        throw "GitHub's tool said: $message"
    }
    finally { Remove-Item -LiteralPath $errors }
}

# "Space Racer 2" becomes "space-racer-2"; accents are dropped. The same rule as make_id in update_list.py.
function ConvertTo-Id([string] $Name) {
    $plain = $Name.Normalize([Text.NormalizationForm]::FormKD) -replace '[^\x00-\x7F]', ''
    return ($plain.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
}

# Compares by number, so 0.0.10 is newer than 0.0.9. Null when the text isn't a version.
function ConvertTo-Version([string] $Text) {
    if ($Text -notmatch '^[0-9]{1,9}(\.[0-9]{1,9}){1,3}$') { return $null }
    $parts = @($Text.Split('.')) + @('0', '0')
    return [version] ($parts[0..3] -join '.')
}

# Finds mistakes before uploading, by the same rules as find_exe in update_list.py.
function Assert-HasGame([IO.DirectoryInfo] $Build, [string] $Id) {
    $helpers = '^(UnityCrashHandler|CrashReport|vc_?redist|UEPrereq|unins)|\.console\.exe$'
    $levels = @(Get-ChildItem -LiteralPath $Build.FullName -Recurse -File |
        Where-Object { $_.Extension -eq '.exe' -and $_.Name -notmatch $helpers } |
        Group-Object { $_.FullName.Split([char[]] '\/').Count } | Sort-Object { [int] $_.Name })
    if ($levels.Count -eq 0) { throw "there is no .exe in $($Build.FullName)" }
    $exes = @($levels[0].Group)
    if ($exes.Count -gt 1) { $exes = @($exes | Where-Object { (ConvertTo-Id $_.BaseName) -eq $Id }) }
    if ($exes.Count -ne 1) { throw 'it has more than one .exe, so give the one that starts the game the same name as the game' }
}

function Publish-Newest([string] $Name, [string] $Versions, [string] $Repo) {
    $audience = if ($Repo -eq $FriendsRepo) { 'for friends' } else { 'privately' }
    if (-not (Test-Path -LiteralPath $Versions -PathType Container)) {
        throw "there is no folder $Versions. Make it, and put the exported game in a folder in it, such as 0.0.1"
    }
    $newest = Get-ChildItem -LiteralPath $Versions -Directory |
        Where-Object { ConvertTo-Version $_.Name } |
        Sort-Object { ConvertTo-Version $_.Name } | Select-Object -Last 1
    if (-not $newest) { throw 'there is no version folder in it, such as 0.0.1' }
    $version = $newest.Name

    $id = ConvertTo-Id $Name
    if (-not $id -or $id.Length -gt 64) { throw 'the name needs a letter from a to z or a digit, and at most 64 characters' }
    $tag = "$id-$version"
    if (Invoke-Gh @('api', "repos/$Repo/releases/tags/$tag") -AllowNotFound) {
        Write-Host "${Name}: $version is already published $audience"
        return
    }
    Assert-HasGame $newest $id

    $work = Join-Path ([IO.Path]::GetTempPath()) ('popire-publish-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory $work | Out-Null
    try {
        Write-Host "${Name}: zipping $version"
        $zip = Join-Path $work "$tag.zip"
        # Windows PowerShell would write folders as "data\file", which only Windows understands, instead of "data/file".
        [AppContext]::SetSwitch('Switch.System.IO.Compression.ZipFile.UseBackslash', $false)
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::CreateFromDirectory($newest.FullName, $zip)
        $size = (Get-Item -LiteralPath $zip).Length
        if ($size -ge 2GB) { throw 'the zipped game is 2 GB or more, which GitHub does not accept' }

        $notes = Join-Path $work 'notes.txt'
        $written = Join-Path $Versions "$version.txt"
        if (Test-Path -LiteralPath $written) { Copy-Item -LiteralPath $written $notes }
        else { New-Item -ItemType File $notes | Out-Null }

        $files = @($zip)
        $files += @(Get-ChildItem -LiteralPath $Versions -File |
            Where-Object { $_.Name -match '^cover\.(png|jpe?g)$' } | Select-Object -First 1 | ForEach-Object { $_.FullName })

        Write-Host ("${Name}: uploading {0:N1} MB" -f ($size / 1MB))
        $arguments = @('release', 'create', $tag) + $files +
            @('--repo', $Repo, '--title', "$Name $version", '--notes-file', $notes, '--latest=false')
        Invoke-Gh $arguments | Out-Null
        Write-Host "${Name}: published $version $audience" -ForegroundColor Green
    }
    finally { Remove-Item -LiteralPath $work -Recurse -Force }
}

# A wrong setting on GitHub must not make games public.
function Assert-Private([string] $Repo) {
    $found = Invoke-Gh @('api', "repos/$Repo") -AllowNotFound
    if (-not $found) { throw "the private repository $Repo does not exist yet" }
    if (-not ($found | ConvertFrom-Json).private) { throw "$Repo is public, so everyone could download it. Make it private first" }
}

# Copies the newest PopireGames.exe that the launcher's repository built to one release here. The release is
# always the same one, so its download link never changes, and it is the one GitHub shows as "Latest".
function Publish-Launcher {
    $branch = (Invoke-Gh @('api', "repos/$LauncherRepo") | ConvertFrom-Json).default_branch
    $builds = @((Invoke-Gh @('api', '--method', 'GET', "repos/$LauncherRepo/actions/workflows/build.yml/runs",
        '-f', "branch=$branch", '-f', 'status=success', '-f', 'per_page=1') | ConvertFrom-Json).workflow_runs)
    if ($builds.Count -eq 0) { throw 'it has not been built yet' }
    $build = "Build $($builds[0].run_number)"

    $release = Invoke-Gh @('api', "repos/$Repo/releases/tags/launcher") -AllowNotFound
    if ($release -and ($release | ConvertFrom-Json).body -match "\b$build\b") {
        Write-Host "Launcher: $build is already published"
        return
    }

    $work = Join-Path ([IO.Path]::GetTempPath()) ('popire-launcher-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory $work | Out-Null
    try {
        Write-Host "Launcher: publishing $build"
        Invoke-Gh @('run', 'download', "$($builds[0].id)", '--repo', $LauncherRepo, '--name', 'PopireGames', '--dir', $work) | Out-Null
        $exe = Join-Path $work 'PopireGames.exe'
        $notes = Join-Path $work 'notes.txt'
        Set-Content -LiteralPath $notes -Encoding ASCII -Value @(
            'Installs the games from this page and keeps them up to date. Download **PopireGames.exe** and double-click it.'
            ''
            'Windows may warn about an unknown publisher. Choose **More info**, then **Run anyway**.'
            ''
            $build)
        $details = @('--repo', $Repo, '--title', 'Popire Games launcher', '--notes-file', $notes, '--latest')
        if ($release) {
            # The notes go last: they say which build this is, so a failed upload is tried again next time.
            Invoke-Gh @('release', 'upload', 'launcher', $exe, '--repo', $Repo, '--clobber') | Out-Null
            Invoke-Gh (@('release', 'edit', 'launcher') + $details) | Out-Null
        } else {
            Invoke-Gh (@('release', 'create', 'launcher', $exe) + $details) | Out-Null
        }
        Write-Host "Launcher: published $build" -ForegroundColor Green
    }
    finally { Remove-Item -LiteralPath $work -Recurse -Force }
}

function Get-Games([string] $Path, [string] $Repo) {
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -ItemType Directory $Path | Out-Null }
    Get-ChildItem -LiteralPath $Path -Directory |
        ForEach-Object { [pscustomobject] @{ Name = $_.Name; FullName = $_.FullName; Repo = $Repo } }
}

if ($env:GAME) {
    $games = @([pscustomobject] @{ Name = $env:GAME; FullName = $env:VERSIONS; Repo = $FriendsRepo })
} else {
    $Folder = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Folder).TrimEnd('\', '/')
    $games = @(Get-Games $Folder $FriendsRepo) + @(Get-Games "$Folder-Private" $PrivateRepo)
}
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-Host "GitHub's tool is missing. Install it from https://cli.github.com, then run: gh auth login" -ForegroundColor Red
    exit 1
}

$failed = 0
if (-not $env:GAME) {
    try { Publish-Launcher }
    catch {
        $failed++
        Write-Host "Launcher: not published, $($_.Exception.Message)" -ForegroundColor Red
    }
}
foreach ($game in $games) {
    try {
        Assert-Private $game.Repo
        Publish-Newest $game.Name $game.FullName $game.Repo
    }
    catch {
        $failed++
        Write-Host "$($game.Name): not published, $($_.Exception.Message)" -ForegroundColor Red
    }
}
if ($games.Count -eq 0) {
    Write-Host "There are no games in $Folder yet."
    Write-Host 'Make a folder with the name of your game, and in it a folder for each version, such as 0.0.1.'
}
if ($failed) { exit 1 }
Write-Host 'Done. The launcher shows new versions within a few minutes.'
exit 0
