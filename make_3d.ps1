## Turns one picture into a rough 3D model with a local 3D AI (ComfyUI + Pixal3D/TRELLIS.2).
## Prop Maker runs this for you; you can also run it yourself from this folder:
##   powershell -NoProfile -ExecutionPolicy Bypass -File .\make_3d.ps1 -Name clay_jar -Picture .\generated\clay_jar\clay_jar_123.png
## The model (.glb, with colors painted on) lands in generated\<Name>\<Name>_3d.glb.
## About 10 minutes per model on a 16 GB card. It is a rough draft (about 100,000
## triangles; it may lean like the picture's camera): tidy it up in Blender if needed.
## AMD Radeon RX 9000 cards need the amd_rocm_fix add-on (see README.md).

param(
	[Parameter(Mandatory = $true)]
	[string]$Name,
	[Parameter(Mandatory = $true)]
	[string]$Picture,
	# Use TRELLIS.2 instead of Pixal3D (Pixal3D is the recipe's default).
	[switch]$Trellis2,
	[int]$Triangles = 100000,
	[int]$TextureSize = 2048,
	[string]$Server = "http://127.0.0.1:8188"
)

$ErrorActionPreference = "Stop"
$workflowFile = Join-Path $PSScriptRoot "comfy\trellis2_3d.json"
$outDir = Join-Path $PSScriptRoot "generated\$Name"
# Where ComfyUI is installed: the COMFYUI_DIR environment variable, or the
# folder saved in comfyui_folder.txt (Prop Maker asks for it on first start).
$comfyDir = $env:COMFYUI_DIR
$saved = Join-Path $PSScriptRoot "comfyui_folder.txt"
if (-not $comfyDir -and (Test-Path $saved)) { $comfyDir = (Get-Content -Raw $saved).Trim() }

if ($Name -notmatch '^[a-z0-9_]+$') {
	Write-Host "Name must be small letters, numbers and _ only: $Name" -ForegroundColor Red
	exit 1
}
if (-not (Test-Path $Picture)) {
	Write-Host "Picture not found: $Picture" -ForegroundColor Red
	exit 1
}
$Picture = (Resolve-Path $Picture).Path

function Test-Server {
	try { Invoke-RestMethod "$Server/system_stats" -TimeoutSec 3 | Out-Null; return $true } catch { return $false }
}

if (-not (Test-Server)) {
	$python = if ($comfyDir) { Join-Path $comfyDir "python_embeded\python.exe" } else { "" }
	if (-not $python -or -not (Test-Path $python)) {
		Write-Host "ComfyUI isn't running and wasn't found at '$comfyDir'. See README.md, 'Install ComfyUI'." -ForegroundColor Red
		exit 1
	}
	Write-Host "Starting ComfyUI (the first start takes a minute)..."
	Start-Process -FilePath $python -WorkingDirectory $comfyDir -WindowStyle Minimized `
		-ArgumentList "-s", "ComfyUI\main.py", "--windows-standalone-build", "--disable-auto-launch", "--reserve-vram", "3"
	$waited = 0
	while (-not (Test-Server)) {
		Start-Sleep -Seconds 2
		$waited += 2
		if ($waited -ge 300) { Write-Host "ComfyUI didn't start within 5 minutes." -ForegroundColor Red; exit 1 }
	}
}

# Hand the picture to ComfyUI (it goes into ComfyUI's input folder).
$upload = curl.exe -s -F "image=@$Picture" -F "overwrite=true" "$Server/upload/image" | ConvertFrom-Json
if (-not $upload.name) { Write-Host "ComfyUI didn't take the picture." -ForegroundColor Red; exit 1 }

# Fill in the recipe. Step numbers are ComfyUI's template node ids:
# 122 = the picture, 316 = Pixal3D (false) or TRELLIS.2 (true),
# 186 = triangles kept, 288 = color picture size, 322 = save.
$workflow = Get-Content -Raw -Encoding utf8 $workflowFile | ConvertFrom-Json
$workflow."122".inputs.image = $upload.name
$workflow."316".inputs.value = [bool]$Trellis2
$workflow."186".inputs.target_face_count = $Triangles
$workflow."288".inputs.value = $TextureSize
$workflow."322".inputs.filename_prefix = "propmaker3d/$Name"

$body = @{ prompt = $workflow; client_id = [guid]::NewGuid().ToString() } | ConvertTo-Json -Depth 30
try {
	$queued = Invoke-RestMethod "$Server/prompt" -Method Post -ContentType "application/json; charset=utf-8" -Body ([System.Text.Encoding]::UTF8.GetBytes($body))
} catch {
	Write-Host "ComfyUI refused the request (is a model file missing? see README.md): $($_.ErrorDetails.Message)" -ForegroundColor Red
	exit 1
}
$id = $queued.prompt_id
Write-Host "Making 3D model '$Name' from $(Split-Path -Leaf $Picture) (about 10 minutes)..."

$waited = 0
$entry = $null
while (-not $entry) {
	Start-Sleep -Seconds 5
	$waited += 5
	$entry = (Invoke-RestMethod "$Server/history/$id").$id
	if ($waited -ge 3600) { Write-Host "Gave up after an hour. Look at ComfyUI's window." -ForegroundColor Red; exit 1 }
}
if ($entry.status.status_str -eq "error") {
	$err = $entry.status.messages | Where-Object { $_[0] -eq "execution_error" } | Select-Object -First 1
	Write-Host "ComfyUI failed at $($err[1].node_type): $($err[1].exception_message)" -ForegroundColor Red
	exit 1
}

$file = $entry.outputs."322"."3d"[0]
$query = "filename=$([uri]::EscapeDataString($file.filename))&subfolder=$([uri]::EscapeDataString($file.subfolder))&type=$($file.type)"
New-Item -ItemType Directory -Force $outDir | Out-Null
$target = Join-Path $outDir "${Name}_3d.glb"
Invoke-WebRequest "$Server/view?$query" -OutFile $target -UseBasicParsing
$mode = if ($Trellis2) { "TRELLIS.2" } else { "Pixal3D" }
Add-Content -Encoding utf8 (Join-Path $outDir "$Name.txt") "$(Get-Date -Format 'yyyy-MM-dd HH:mm')  3D model ${Name}_3d.glb from $(Split-Path -Leaf $Picture) ($mode, $Triangles triangles, texture $TextureSize, $waited s)"
Write-Host "  saved $target ($waited s)" -ForegroundColor Green
exit 0
