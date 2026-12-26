# Puts the newest shared mods from GitHub into a CurseForge profile.
# The two most recent old versions of each mod are kept in "old-mods" inside the profile. Other mods are not touched.
param([string]$Repo = 'githuberbro/MinecraftModsShared1', [string]$ProfileFolder, [string]$Api = 'https://api.github.com', [string]$Raw = 'https://raw.githubusercontent.com')
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Get-ModId([string]$Jar) {
	$zip = [IO.Compression.ZipFile]::OpenRead($Jar)
	try {
		$entry = $zip.GetEntry('fabric.mod.json')
		if (-not $entry) { return $null }
		$reader = New-Object IO.StreamReader($entry.Open())
		try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
		return ($text | ConvertFrom-Json).id
	} catch { return $null } finally { $zip.Dispose() }
}

# The checksum GitHub lists for a file.
function Get-BlobHash([string]$File) {
	$bytes = [IO.File]::ReadAllBytes($File)
	$head = [Text.Encoding]::ASCII.GetBytes("blob $($bytes.Length)`0")
	$sha = [Security.Cryptography.SHA1]::Create()
	try { return (-join ($sha.ComputeHash([byte[]]($head + $bytes)) | ForEach-Object { $_.ToString('x2') })) } finally { $sha.Dispose() }
}

function Select-Profile {
	$memory = Join-Path $PSScriptRoot 'my-profile.txt'
	if (Test-Path -LiteralPath $memory) {
		$saved = (Get-Content -LiteralPath $memory -Raw -Encoding UTF8).Trim()
		if ($saved -and (Test-Path -LiteralPath $saved)) { return $saved }
	}
	$root = Join-Path $env:USERPROFILE 'curseforge\minecraft\Instances'
	while (-not (Test-Path -LiteralPath $root)) { $root = (Read-Host 'Paste the path of your CurseForge "Instances" folder').Trim('"') }
	$all = @(Get-ChildItem -LiteralPath $root -Directory)
	if (-not $all) { throw 'There is no CurseForge profile yet. Create one first.' }
	Write-Host 'Which profile should get the mods?'
	for ($i = 0; $i -lt $all.Count; $i++) { Write-Host ("  {0}. {1}" -f ($i + 1), $all[$i].Name) }
	do { $n = 0; $ok = [int]::TryParse((Read-Host 'Number'), [ref]$n) } until ($ok -and $n -ge 1 -and $n -le $all.Count)
	$all[$n - 1].FullName | Out-File -LiteralPath $memory -Encoding utf8
	return $all[$n - 1].FullName
}

$temp = $null
try {
	if (-not $ProfileFolder) { $ProfileFolder = Select-Profile }
	if (-not (Test-Path -LiteralPath $ProfileFolder)) { throw "The profile folder does not exist: $ProfileFolder" }
	Write-Host "Profile: $(Split-Path $ProfileFolder -Leaf)"
	$mods = Join-Path $ProfileFolder 'mods'
	[void](New-Item -ItemType Directory -Force -Path $mods)

	$tree = Invoke-RestMethod -UseBasicParsing -Uri "$Api/repos/$Repo/git/trees/main?recursive=1"
	$shared = @($tree.tree | Where-Object { $_.type -eq 'blob' -and $_.path -match '^mods/[^/]+/[^/\\:]+\.jar$' })
	if (-not $shared) { throw 'No mods were found in the shared folder.' }

	# Download and check everything before changing anything.
	$temp = Join-Path ([IO.Path]::GetTempPath()) ('shared-mods-' + [guid]::NewGuid())
	[void](New-Item -ItemType Directory -Path $temp)
	$new = @{}
	foreach ($item in $shared) {
		$name = Split-Path $item.path -Leaf
		$file = Join-Path $temp $name
		$url = ($item.path -split '/' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
		Invoke-WebRequest -UseBasicParsing -Uri "$Raw/$Repo/main/$url" -OutFile $file
		if ((Get-BlobHash $file) -ne $item.sha) { throw "$name did not download correctly. Try again in five minutes." }
		$id = Get-ModId $file
		if (-not $id) { throw "$name is not a Fabric mod." }
		if ($new.ContainsKey($id)) { throw "The shared folder has two versions of '$id'. Remove the old one there." }
		$new[$id] = @{ File = $file; Name = $name; Sha = $item.sha }
	}

	$installed = @(Get-ChildItem -LiteralPath $mods -File -Filter '*.jar' | ForEach-Object { [pscustomobject]@{ Id = (Get-ModId $_.FullName); File = $_ } })
	foreach ($id in $new.Keys) {
		$mod = $new[$id]
		$old = @($installed | Where-Object { $_.Id -eq $id })
		if ($old.Count -eq 1 -and (Get-BlobHash $old[0].File.FullName) -eq $mod.Sha) { Write-Host "  $($mod.Name): already up to date"; continue }
		$store = Join-Path (Join-Path $ProfileFolder 'old-mods') ($id -replace '[^A-Za-z0-9_-]', '_')
		[void](New-Item -ItemType Directory -Force -Path $store)
		$moved = @()
		try {
			foreach ($o in $old) {
				$to = Join-Path $store ((Get-Date -Format 'yyyyMMdd-HHmmss-') + $o.File.Name)
				Move-Item -LiteralPath $o.File.FullName -Destination $to
				$moved += , @($to, $o.File.FullName)
			}
			Copy-Item -LiteralPath $mod.File -Destination (Join-Path $mods $mod.Name)
		} catch {
			foreach ($m in $moved) { Move-Item -LiteralPath $m[0] -Destination $m[1] -Force }
			throw "Could not replace $($mod.Name). Close Minecraft and try again. ($($_.Exception.Message))"
		}
		Write-Host "  $($mod.Name): installed" -ForegroundColor Green
		# Only files this script put here have a name that starts with the date.
		Get-ChildItem -LiteralPath $store -File | Where-Object { $_.Name -match '^\d{8}-\d{6}-.+\.jar$' } | Sort-Object Name -Descending | Select-Object -Skip 2 | Remove-Item -Force
	}
	if (-not ($installed | Where-Object { $_.Id -eq 'fabric-api' })) { Write-Host 'Fabric API is missing: add it to this profile in CurseForge.' -ForegroundColor Yellow }
	Write-Host 'Done. You can start the game.'
} catch {
	Write-Host "Not updated: $($_.Exception.Message)" -ForegroundColor Red
	exit 1
} finally {
	if ($temp -and (Test-Path -LiteralPath $temp)) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
