## Makes pictures with a local image AI (ComfyUI and an image model).
## Prop Maker runs this for you; you can also run it yourself from this folder:
##   powershell -NoProfile -ExecutionPolicy Bypass -File .\generate_image.ps1 -Model flux2_klein -Name clay_jar -Prompt "a clay water jar" -Count 4
## -Model picks the recipe in comfy\ (flux2_klein, krea2_turbo, z_image_turbo, z_image).
## -Negative ("don't draw this") only works with z_image.
## Pictures land in generated\<Name>\ with a notes file (prompt, seeds, model),
## so any picture can be made again with the same seed.

param(
	[Parameter(Mandatory = $true)]
	[string]$Name,
	[Parameter(Mandatory = $true)]
	[string]$Prompt,
	[string]$Model = "flux2_klein",
	[string]$Negative = "",
	[int]$Count = 4,
	[int]$Width = 1024,
	[int]$Height = 1024,
	# Leave out to get random seeds. The same seed and prompt give the same picture.
	[long]$Seed = -1,
	# A drawing or picture to start from (FLUX.2 klein only). The AI redraws it
	# following -Prompt, keeping its shape and layout.
	[string]$Reference = "",
	[string]$Server = "http://127.0.0.1:8188"
)

$ErrorActionPreference = "Stop"
$workflowFile = Join-Path $PSScriptRoot "comfy\$Model.json"
$outDir = Join-Path $PSScriptRoot "generated\$Name"

if (-not (Test-Path $workflowFile)) {
	Write-Host "No recipe for model '$Model' (looked for $workflowFile)." -ForegroundColor Red
	exit 1
}

# Where ComfyUI is installed: the COMFYUI_DIR environment variable, or the
# folder saved in comfyui_folder.txt (Prop Maker asks for it on first start).
$comfyDir = $env:COMFYUI_DIR
$saved = Join-Path $PSScriptRoot "comfyui_folder.txt"
if (-not $comfyDir -and (Test-Path $saved)) { $comfyDir = (Get-Content -Raw $saved).Trim() }

if ($Name -notmatch '^[a-z0-9_]+$') {
	Write-Host "Name must be small letters, numbers and _ only: $Name" -ForegroundColor Red
	exit 1
}

function Test-Server {
	try {
		Invoke-RestMethod "$Server/system_stats" -TimeoutSec 3 | Out-Null
		return $true
	} catch {
		return $false
	}
}

# Start ComfyUI if it isn't running yet (in its own small window).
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
		if ($waited -ge 300) {
			Write-Host "ComfyUI didn't start within 5 minutes. Look at its window for errors." -ForegroundColor Red
			exit 1
		}
	}
}

New-Item -ItemType Directory -Force $outDir | Out-Null
$notes = Join-Path $outDir "$Name.txt"
if (-not (Test-Path $notes)) {
	Add-Content -Encoding utf8 $notes "Made with Prop Maker and ComfyUI. Recipes in comfy\; models and licenses in README.md."
}
Add-Content -Encoding utf8 $notes ""
Add-Content -Encoding utf8 $notes "$(Get-Date -Format 'yyyy-MM-dd HH:mm')  model $Model  ${Width}x${Height}"
Add-Content -Encoding utf8 $notes "Prompt: $Prompt"
if ($Negative) { Add-Content -Encoding utf8 $notes "Negative: $Negative" }

$refName = $null
if ($Reference) {
	if ($Model -ne "flux2_klein") { Write-Host "-Reference only works with -Model flux2_klein." -ForegroundColor Red; exit 1 }
	if (-not (Test-Path $Reference)) { Write-Host "Reference picture not found: $Reference" -ForegroundColor Red; exit 1 }
	$Reference = (Resolve-Path $Reference).Path
	$refName = (curl.exe -s -F "image=@$Reference" -F "overwrite=true" "$Server/upload/image" | ConvertFrom-Json).name
	if (-not $refName) { Write-Host "ComfyUI didn't take the reference picture." -ForegroundColor Red; exit 1 }
	Add-Content -Encoding utf8 $notes "Reference: $(Split-Path -Leaf $Reference)"
}

$random = New-Object System.Random
$clientId = [guid]::NewGuid().ToString()

for ($i = 0; $i -lt $Count; $i++) {
	if ($Seed -ge 0) { $thisSeed = $Seed + $i } else { $thisSeed = [long]$random.Next() }

	# Fill in this picture's settings. Recipes keep the seed and the size in
	# different steps, so set them on every step that has them.
	$workflow = Get-Content -Raw -Encoding utf8 $workflowFile | ConvertFrom-Json
	$workflow.prompt.inputs.text = $Prompt
	if ($Negative) {
		if (-not $workflow.negative) {
			Write-Host "Model '$Model' can't use -Negative (only z_image can)." -ForegroundColor Red
			exit 1
		}
		$workflow.negative.inputs.text = $Negative
	}
	foreach ($step in $workflow.PSObject.Properties.Value) {
		$inputs = $step.inputs
		if ($inputs.PSObject.Properties.Name -contains "seed") { $inputs.seed = $thisSeed }
		if ($inputs.PSObject.Properties.Name -contains "noise_seed") { $inputs.noise_seed = $thisSeed }
		if ($inputs.width -is [int]) { $inputs.width = $Width }
		if ($inputs.height -is [int]) { $inputs.height = $Height }
	}
	$workflow.save.inputs.filename_prefix = "propmaker/$Name"
	if ($refName) {
		# Feed the reference picture to FLUX.2 klein as a "reference latent".
		$extra = @{
			ref_load = @{ class_type = "LoadImage"; inputs = @{ image = $refName } }
			ref_scale = @{ class_type = "ImageScaleToTotalPixels"; inputs = @{ image = @("ref_load", 0); upscale_method = "lanczos"; megapixels = 1.0; resolution_steps = 1 } }
			ref_encode = @{ class_type = "VAEEncode"; inputs = @{ pixels = @("ref_scale", 0); vae = @("loader_vae", 0) } }
			ref_pos = @{ class_type = "ReferenceLatent"; inputs = @{ conditioning = @("prompt", 0); latent = @("ref_encode", 0) } }
			ref_neg = @{ class_type = "ReferenceLatent"; inputs = @{ conditioning = @("no_negative", 0); latent = @("ref_encode", 0) } }
		}
		foreach ($k in $extra.Keys) { $workflow | Add-Member -NotePropertyName $k -NotePropertyValue $extra[$k] }
		$workflow.guider.inputs.positive = @("ref_pos", 0)
		$workflow.guider.inputs.negative = @("ref_neg", 0)
	}

	$body = @{ prompt = $workflow; client_id = $clientId } | ConvertTo-Json -Depth 20
	$bytes = [System.Text.Encoding]::UTF8.GetBytes($body)
	try {
		$queued = Invoke-RestMethod "$Server/prompt" -Method Post -ContentType "application/json; charset=utf-8" -Body $bytes
	} catch {
		Write-Host "ComfyUI refused the request (is a model file missing? see README.md): $($_.ErrorDetails.Message)" -ForegroundColor Red
		exit 1
	}
	$id = $queued.prompt_id
	Write-Host "Picture $($i + 1) of $Count (seed $thisSeed)..."

	# Wait until ComfyUI says it's done. The first picture also loads the model.
	$waited = 0
	$entry = $null
	while (-not $entry) {
		Start-Sleep -Seconds 1
		$waited += 1
		$history = Invoke-RestMethod "$Server/history/$id"
		$entry = $history.$id
		if ($waited -ge 900) {
			Write-Host "Gave up after 15 minutes. Look at ComfyUI's window for errors." -ForegroundColor Red
			exit 1
		}
	}
	if ($entry.status.status_str -eq "error") {
		Write-Host "ComfyUI failed. Look at its window for the error." -ForegroundColor Red
		exit 1
	}

	# Copy the picture into our folder.
	$image = $entry.outputs.save.images[0]
	$query = "filename=$([uri]::EscapeDataString($image.filename))&subfolder=$([uri]::EscapeDataString($image.subfolder))&type=$($image.type)"
	$target = Join-Path $outDir "${Name}_$thisSeed.png"
	Invoke-WebRequest "$Server/view?$query" -OutFile $target -UseBasicParsing
	Add-Content -Encoding utf8 $notes "  ${Name}_$thisSeed.png  seed $thisSeed"
	Write-Host "  saved $target" -ForegroundColor Green
}

Write-Host "Done: $Count picture(s) in $outDir" -ForegroundColor Green
exit 0
