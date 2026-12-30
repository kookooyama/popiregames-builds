# Publishes pretend games through a stand-in for gh and checks what the launcher's list would say.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$work = Join-Path ([IO.Path]::GetTempPath()) ('publish-test-' + [Guid]::NewGuid().ToString('N'))
$builds = Join-Path $work 'My Builds'
$bin = Join-Path $work 'bin'
$env:FAKE_GH = Join-Path $work 'releases'
$fake = Join-Path $PSScriptRoot 'fake_gh.py'
$python = if ([IO.Path]::DirectorySeparatorChar -eq '\') { 'python' } else { 'python3' }

function Assert-Equal($Expected, $Actual, [string] $What) {
    if ($Expected -cne $Actual) { throw "${What}: expected '$Expected' but got '$Actual'" }
}
function Add-Build([string] $Path, [string[]] $Files) {
    foreach ($file in $Files) { New-Item -ItemType File -Force (Join-Path $builds "$Path/$file") | Out-Null }
}
function Publish([int] $ExpectedExitCode) {
    & (Join-Path $PSScriptRoot 'publish.ps1') -Folder $builds
    Assert-Equal $ExpectedExitCode $LASTEXITCODE 'exit code'
    Assert-Equal 0 (Get-List 'builds').games.Count 'public games'
    return ,@((Get-List 'friends').games)
}
function Get-List([string] $Repo) {
    $list = & $python $fake list "popiregames-$Repo" | ConvertFrom-Json
    Assert-Equal 0 @($list.problems).Count 'problems in the list'
    return $list
}

$public = Join-Path $env:FAKE_GH 'popiregames-builds'
$friends = Join-Path $env:FAKE_GH 'popiregames-friends'
$secret = Join-Path $env:FAKE_GH 'popiregames-private'
New-Item -ItemType Directory $bin, $public, $friends | Out-Null
$oldPath = $env:PATH
try {
    if ($python -eq 'python') { Set-Content (Join-Path $bin 'gh.cmd') "@python `"$fake`" %*" }
    else {
        Set-Content (Join-Path $bin 'gh') "#!/bin/sh`nexec python3 '$fake' `"`$@`""
        chmod +x (Join-Path $bin 'gh')
    }
    $env:PATH = $bin + [IO.Path]::PathSeparator + $env:PATH
    # Built from a code point so the test doesn't depend on how PowerShell guesses this file's encoding.
    $cafe = 'Caf' + [char] 0xE9 + ' Runner 2'

    # The launcher: not built yet, then a first build, nothing new, and a newer build at the same address.
    $launcher = Join-Path $public 'launcher/PopireGames.exe'
    Assert-Equal 0 (Publish 1).Count 'games before there are any'
    foreach ($build in 8, 8, 12) {
        Set-Content (Join-Path $env:FAKE_GH 'build.txt') $build
        Assert-Equal 0 (Publish 0).Count 'the launcher is not a game'
        Assert-Equal "launcher from run $(1000 + $build)" (Get-Content $launcher) 'launcher'
        $offered = (Get-List 'builds').launcher
        Assert-Equal $build $offered.build 'the build that older launchers update to'
        Assert-Equal (Get-FileHash $launcher).Hash $offered.sha256.ToUpperInvariant() 'checksum of the launcher'
    }
    $release = Get-Content (Join-Path $public '00.json') | ConvertFrom-Json
    Assert-Equal 1 @($release.assets).Count 'launcher files'
    Assert-Equal $true $release.latest 'the launcher is the latest release'

    # Two Godot games, one of them with a cover, notes and an older version.
    Add-Build 'Space Racer/0.0.1' 'SpaceRacer.exe', 'SpaceRacer.console.exe', 'SpaceRacer.pck', 'data_SpaceRacer/tool.exe'
    Add-Build "$cafe/0.0.9" 'old.exe'
    Add-Build "$cafe/0.0.10" 'game.exe', 'game.pck'
    Add-Build "$cafe/backup" 'other.exe'
    Set-Content (Join-Path $builds "$cafe/0.0.10.txt") 'Ten "levels"'
    Set-Content (Join-Path $builds "$cafe/cover.png") 'picture'
    $games = Publish 0
    Assert-Equal $false (Get-Content (Join-Path $friends '00.json') | ConvertFrom-Json).latest 'a game is the latest release'
    Assert-Equal "$cafe 0.0.10|Space Racer 0.0.1" (($games | ForEach-Object { "$($_.name) $($_.version)" }) -join '|') 'games'
    Assert-Equal 'game.exe|SpaceRacer.exe' ($games.exe -join '|') 'programs'
    Assert-Equal 'Ten "levels"' $games[0].notes 'notes'
    if ($games[0].cover -notlike '*cover.png') { throw "Unexpected cover $($games[0].cover)" }

    # Again with nothing new, which must not try to publish anything twice.
    Assert-Equal 2 (Publish 0).Count 'games after publishing twice'

    # Mistakes are caught before uploading and don't hold up the other games.
    Add-Build 'Broken/0.0.1' 'readme.txt'
    Add-Build 'Empty' 'readme.txt'
    Add-Build 'Tools/0.0.1' 'a.exe', 'b.exe'
    Add-Build 'Space Racer/0.1.0' 'nested/Space Racer.exe', 'nested/editor.exe'
    $games = Publish 1
    Assert-Equal 2 $games.Count 'games after the mistakes'
    Assert-Equal '0.1.0 nested/Space Racer.exe' "$($games[1].version) $($games[1].exe)" 'updated game'

    # The other private repository: missing, public by mistake, and right.
    Add-Build '../My Builds-Private/Secret Boat/0.0.1' 'boat.exe'
    Remove-Item -Recurse (Join-Path $builds 'Broken'), (Join-Path $builds 'Empty'), (Join-Path $builds 'Tools')
    Assert-Equal 2 (Publish 1).Count 'games for friends without the other repository'
    New-Item -ItemType File -Force (Join-Path $secret 'public') | Out-Null
    Publish 1 | Out-Null
    Assert-Equal 1 @(Get-ChildItem $secret).Count 'files in a private repository that is public'
    Remove-Item (Join-Path $secret 'public')
    Assert-Equal 2 (Publish 0).Count 'games for friends next to a private one'
    Assert-Equal 'Secret Boat 0.0.1' (((Get-List 'private').games | ForEach-Object { "$($_.name) $($_.version)" }) -join '|') 'private games'
    Assert-Equal 0 @(Get-ChildItem $public, $friends -Filter '*.json' | Select-String 'Secret').Count 'traces of the private game elsewhere'
    Assert-Equal 1 @(Get-ChildItem $public -Filter '*.json').Count 'public releases'

    # The friends' repository must be private too.
    New-Item -ItemType File (Join-Path $friends 'public') | Out-Null
    Add-Build 'Space Racer/0.2.0' 'game.exe'
    Assert-Equal '0.1.0' (Publish 1)[1].version 'version in a repository for friends that is public'
    Remove-Item (Join-Path $friends 'public')
    Assert-Equal '0.2.0' (Publish 0)[1].version 'version after making it private again'

    # One game, wherever its versions are.
    $env:GAME = 'Boat'
    $env:VERSIONS = Join-Path $work 'elsewhere/boat exports/'
    Publish 1 | Out-Null
    New-Item -ItemType File -Force (Join-Path $env:VERSIONS '0.0.1/game.exe') | Out-Null
    Assert-Equal 'Boat 0.0.1' "$((Publish 0)[0].name) $((Publish 0)[0].version)" 'single game'
    $env:GAME = $env:VERSIONS = $null

    # The files people double-click, in a folder with a space like on a real PC.
    if ($python -eq 'python') {
        $root = Join-Path $work 'my copy'
        New-Item -ItemType Directory (Join-Path $root 'tools') | Out-Null
        Copy-Item (Join-Path $PSScriptRoot '../publish.cmd') $root
        Copy-Item (Join-Path $PSScriptRoot 'publish.ps1') (Join-Path $root 'tools')
        Copy-Item (Join-Path $PSScriptRoot '../template.cmd') (Join-Path $root "$cafe B.cmd")
        New-Item -ItemType File -Force (Join-Path $root "Builds/$cafe B/0.0.1/game.exe"), (Join-Path $root 'Builds/Other/0.0.1/game.exe') | Out-Null
        '' | & (Join-Path $root "$cafe B.cmd")
        Assert-Equal 0 $LASTEXITCODE 'exit code of the copied template'
        $names = @((Get-List 'friends').games.name)
        Assert-Equal $true ($names -ccontains "$cafe B") 'the game was published under the name of the file'
        Assert-Equal $false ($names -ccontains 'Other') 'other games were published too'
        '' | & (Join-Path $root 'publish.cmd')
        Assert-Equal 0 $LASTEXITCODE 'exit code of publish.cmd'
        Assert-Equal $true (@((Get-List 'friends').games.name) -ccontains 'Other') 'publish.cmd published the rest'
    }

    Write-Host "Publishing works in PowerShell $($PSVersionTable.PSVersion)"
}
finally {
    $env:PATH = $oldPath
    $env:GAME = $env:VERSIONS = $null
    Remove-Item -LiteralPath $work -Recurse -Force
}
exit 0
