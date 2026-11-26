## Prop Review: a small web page for looking at the 3D models Prop Maker made and picking keepers.
## Prop Maker's "Review 3D models" button starts it (in a hidden window) and opens the page.
## You can also start it yourself from the PropMaker folder:
##   powershell -NoProfile -ExecutionPolicy Bypass -File .\prop_maker\review_models.ps1
## It runs a tiny web server on this PC only (http://localhost:8766/) and the page opens in
## your web browser, because the 3D viewer that spins the models round needs a browser.
## Nothing is sent to the internet except loading that 3D viewer (Google's free
## <model-viewer> script) from unpkg.com.
## Your picks are saved to generated\review_picks.json (and a readable review_picks.txt next to it).
## Press "Stop" on the page, close Prop Maker, or close this window to stop it.

param([int]$Port = 8766, [switch]$NoBrowser)

$ErrorActionPreference = "Stop"
$gen = (Resolve-Path (Join-Path $PSScriptRoot "..\generated")).Path
$page = Join-Path $PSScriptRoot "review.html"
$picksJson = Join-Path $gen "review_picks.json"
$picksTxt = Join-Path $gen "review_picks.txt"

$types = @{
	".html" = "text/html; charset=utf-8"; ".glb" = "model/gltf-binary"; ".gltf" = "model/gltf+json"
	".bin" = "application/octet-stream"; ".png" = "image/png"; ".jpg" = "image/jpeg"; ".jpeg" = "image/jpeg"
	".txt" = "text/plain; charset=utf-8"; ".json" = "application/json; charset=utf-8"
}

## Lists every folder in generated\ that has a 3D model, with its pictures, the prompt and
## the picture the 3D model was made from (both read from the folder's notes file).
function Get-Items {
	$items = @()
	foreach ($dir in Get-ChildItem $gen -Directory | Sort-Object Name) {
		$models = @(Get-ChildItem $dir.FullName -Recurse -File -Include *.glb, *.gltf -ErrorAction SilentlyContinue | Sort-Object FullName)
		if ($models.Count -eq 0) { continue }
		$pics = @(Get-ChildItem $dir.FullName -File | Where-Object { $_.Extension -in ".png", ".jpg" -and $_.Name -notlike "*preview*" } | Sort-Object LastWriteTime)
		$prompt = ""; $source = ""
		$note = Join-Path $dir.FullName "$($dir.Name).txt"
		if (Test-Path $note) {
			$lines = Get-Content -Encoding utf8 $note
			$prompt = ($lines | Where-Object { $_ -like "Prompt:*" } | Select-Object -Last 1) -replace "^Prompt:\s*", ""
			# make_3d.ps1 writes "... 3D model <name>_3d.glb from <picture> (...)".
			$made = $lines | Where-Object { $_ -match '3D model \S+ from (\S+\.(png|jpe?g))' } | Select-Object -Last 1
			if ($made -match '3D model \S+ from (\S+\.(png|jpe?g))') { $source = $Matches[1] }
		}
		$items += [pscustomobject]@{
			name = $dir.Name
			made = $models[0].LastWriteTime.ToString("yyyy-MM-dd HH:mm")
			models = @($models | ForEach-Object { [pscustomobject]@{ path = (Get-RelPath $_.FullName); mb = [math]::Round($_.Length / 1MB, 1) } })
			pictures = @($pics | ForEach-Object { Get-RelPath $_.FullName })
			source = $source
			prompt = $prompt
		}
	}
	return $items
}

function Get-RelPath($full) { return $full.Substring($gen.Length + 1).Replace("\", "/") }

function Send($ctx, [int]$code, [string]$type, [byte[]]$bytes) {
	$ctx.Response.StatusCode = $code
	$ctx.Response.ContentType = $type
	$ctx.Response.Headers.Add("Cache-Control", "no-store")
	$ctx.Response.ContentLength64 = $bytes.Length
	$ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
	$ctx.Response.Close()
}
function Send-Text($ctx, [int]$code, [string]$type, [string]$text) { Send $ctx $code $type ([Text.Encoding]::UTF8.GetBytes($text)) }

## Sends one file from generated\ (refuses anything outside that folder).
function Send-File($ctx, [string]$rel) {
	$full = [IO.Path]::GetFullPath((Join-Path $gen ([Uri]::UnescapeDataString($rel))))
	if (-not $full.StartsWith($gen + "\", [StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path $full -PathType Leaf)) {
		Send-Text $ctx 404 "text/plain" "Not found"; return
	}
	$type = $types[[IO.Path]::GetExtension($full).ToLower()]
	if (-not $type) { $type = "application/octet-stream" }
	$ctx.Response.StatusCode = 200
	$ctx.Response.ContentType = $type
	$stream = [IO.File]::OpenRead($full)
	try { $ctx.Response.ContentLength64 = $stream.Length; $stream.CopyTo($ctx.Response.OutputStream) }
	finally { $stream.Close(); $ctx.Response.Close() }
}

## Saves the picks as JSON (for the page) and as a plain list (for people).
function Save-Picks([string]$body) {
	$picks = $body | ConvertFrom-Json
	[IO.File]::WriteAllText($picksJson, $body, (New-Object Text.UTF8Encoding $false))
	$lines = @("Prop Review picks (written by prop_maker/review_models.ps1, $(Get-Date -Format 'yyyy-MM-dd HH:mm'))", "")
	foreach ($group in @("keep", "maybe", "reject")) {
		$names = @($picks.PSObject.Properties | Where-Object { $_.Value.verdict -eq $group } | Sort-Object Name)
		$lines += "$($group.ToUpper()) ($($names.Count))"
		foreach ($p in $names) {
			$extra = @()
			if ($p.Value.picture) { $extra += "best picture: $($p.Value.picture)" }
			if ($p.Value.note) { $extra += "note: $($p.Value.note)" }
			$lines += "  $($p.Name)$(if ($extra) { '  (' + ($extra -join '; ') + ')' })"
		}
		$lines += ""
	}
	[IO.File]::WriteAllLines($picksTxt, $lines, (New-Object Text.UTF8Encoding $false))
}

$listener = New-Object Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
try { $listener.Start() } catch {
	Write-Host "Couldn't start on port $Port. Is Prop Review already open? Then just use that browser tab." -ForegroundColor Red
	exit 1
}
Write-Host "Prop Review is running at http://localhost:$Port/  (close this window to stop it)" -ForegroundColor Green
if (-not $NoBrowser) { Start-Process "http://localhost:$Port/" }

$running = $true
while ($running -and $listener.IsListening) {
	$ctx = $listener.GetContext()
	try {
		$path = $ctx.Request.Url.AbsolutePath
		if ($path -eq "/") { Send $ctx 200 $types[".html"] ([IO.File]::ReadAllBytes($page)) }
		elseif ($path -eq "/api/items") { Send-Text $ctx 200 $types[".json"] (ConvertTo-Json -Depth 6 -InputObject @(Get-Items)) }
		elseif ($path -eq "/api/picks" -and $ctx.Request.HttpMethod -eq "GET") {
			$text = if (Test-Path $picksJson) { [IO.File]::ReadAllText($picksJson) } else { "{}" }
			Send-Text $ctx 200 $types[".json"] $text
		}
		elseif ($path -eq "/api/picks" -and $ctx.Request.HttpMethod -eq "POST") {
			$reader = New-Object IO.StreamReader($ctx.Request.InputStream, [Text.Encoding]::UTF8)
			Save-Picks $reader.ReadToEnd(); $reader.Close()
			Send-Text $ctx 200 "text/plain" "saved"
		}
		elseif ($path -eq "/api/stop") { Send-Text $ctx 200 "text/plain" "stopped"; $running = $false }
		elseif ($path.StartsWith("/files/")) { Send-File $ctx $path.Substring(7) }
		else { Send-Text $ctx 404 "text/plain" "Not found" }
	} catch {
		Write-Host "Problem with $($ctx.Request.Url): $_" -ForegroundColor Yellow
		try { $ctx.Response.Abort() } catch {}
	}
}
$listener.Stop()
