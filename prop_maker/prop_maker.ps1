## Prop Maker: a small Windows program for making game props with local AI.
## Start it by double-clicking PropMaker.bat. See README.md.
## It only runs the scripts next to it (generate_image.ps1, make_3d.ps1), one job at
## a time, so the graphics card never runs two jobs at once. If Blender is
## installed, it draws a preview picture of each 3D model (render_preview.py), and
## double-clicking a 3D model in the gallery opens it in Blender.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$here = $PSScriptRoot
$art = Split-Path -Parent $here
$gen = Join-Path $art "generated"
$jobLogs = Join-Path $gen "prop_maker_jobs"
New-Item -ItemType Directory -Force $gen, $jobLogs | Out-Null
$blender = Get-ChildItem "$env:ProgramFiles\Blender Foundation" -Recurse -Filter blender.exe -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName

## Where ComfyUI is: asked once, then saved in comfyui_folder.txt (delete that
## file to choose again). The scripts read the same file.
$comfyFile = Join-Path $art "comfyui_folder.txt"
function Test-ComfyDir($d) { return $d -and (Test-Path (Join-Path $d "python_embeded\python.exe")) }
$comfyDir = $env:COMFYUI_DIR
if (-not $comfyDir -and (Test-Path $comfyFile)) { $comfyDir = (Get-Content -Raw $comfyFile).Trim() }
if (-not (Test-ComfyDir $comfyDir)) {
	[void][Windows.Forms.MessageBox]::Show("Please show Prop Maker where ComfyUI is: pick the folder named ComfyUI_windows_portable (the one with run_amd_gpu.bat or run_nvidia_gpu.bat in it). See README.md.", "Prop Maker")
	$dlg = New-Object Windows.Forms.FolderBrowserDialog
	$dlg.Description = "Pick your ComfyUI_windows_portable folder"
	if ($dlg.ShowDialog() -eq "OK" -and (Test-ComfyDir $dlg.SelectedPath)) {
		$comfyDir = $dlg.SelectedPath
		Set-Content -Encoding utf8 $comfyFile $comfyDir
	} else {
		[void][Windows.Forms.MessageBox]::Show("That folder has no python_embeded\python.exe, so it isn't the portable ComfyUI. Prop Maker can still use a ComfyUI you start yourself (at http://127.0.0.1:8188).", "Prop Maker")
		$comfyDir = $null
	}
}

## The model files each choice needs, and which ComfyUI models\ folder holds them
## (README.md has the download links). Checked before a job starts.
$modelFiles = @{
	flux2_klein   = @("diffusion_models\flux-2-klein-4b.safetensors", "text_encoders\qwen_3_4b.safetensors", "vae\flux2-vae.safetensors")
	krea2_turbo   = @("diffusion_models\krea2_turbo_fp8_scaled.safetensors", "text_encoders\qwen3vl_4b_fp8_scaled.safetensors", "vae\qwen_image_vae.safetensors")
	z_image_turbo = @("diffusion_models\z_image_turbo_bf16.safetensors", "text_encoders\qwen_3_4b.safetensors", "vae\ae.safetensors")
	z_image       = @("diffusion_models\z_image_bf16.safetensors", "text_encoders\qwen_3_4b.safetensors", "vae\ae.safetensors")
	"3d"          = @("background_removal\birefnet.safetensors", "geometry_estimation\moge_2_vitl_normal_fp16.safetensors", "clip_vision\dino_v3_L_naf_fp32.safetensors",
		"diffusion_models\pixal3d_int8_convrot.safetensors", "diffusion_models\trellis_2_int8_convrot.safetensors", "vae\trellis_2_shape_vae_bf16.safetensors", "vae\trellis_2_texture_vae_bf16.safetensors")
}
## Where to download each file (the same links as README.md, all from Hugging Face, no account).
$hf = "https://huggingface.co/Comfy-Org"
$downloadUrl = @{
	"diffusion_models\flux-2-klein-4b.safetensors"         = "$hf/flux2-klein/resolve/main/split_files/diffusion_models/flux-2-klein-4b.safetensors"
	"text_encoders\qwen_3_4b.safetensors"                  = "$hf/flux2-klein/resolve/main/split_files/text_encoders/qwen_3_4b.safetensors"
	"vae\flux2-vae.safetensors"                            = "$hf/flux2-dev/resolve/main/split_files/vae/flux2-vae.safetensors"
	"diffusion_models\krea2_turbo_fp8_scaled.safetensors"  = "$hf/Krea-2/resolve/main/diffusion_models/krea2_turbo_fp8_scaled.safetensors"
	"text_encoders\qwen3vl_4b_fp8_scaled.safetensors"      = "$hf/Krea-2/resolve/main/text_encoders/qwen3vl_4b_fp8_scaled.safetensors"
	"vae\qwen_image_vae.safetensors"                       = "$hf/Krea-2/resolve/main/vae/qwen_image_vae.safetensors"
	"diffusion_models\z_image_turbo_bf16.safetensors"      = "$hf/z_image_turbo/resolve/main/split_files/diffusion_models/z_image_turbo_bf16.safetensors"
	"diffusion_models\z_image_bf16.safetensors"            = "$hf/z_image/resolve/main/split_files/diffusion_models/z_image_bf16.safetensors"
	"vae\ae.safetensors"                                   = "$hf/z_image_turbo/resolve/main/split_files/vae/ae.safetensors"
	"background_removal\birefnet.safetensors"              = "$hf/BiRefNet/resolve/main/background_removal/birefnet.safetensors"
	"geometry_estimation\moge_2_vitl_normal_fp16.safetensors" = "$hf/MoGe/resolve/main/geometry_estimation/moge_2_vitl_normal_fp16.safetensors"
	"clip_vision\dino_v3_L_naf_fp32.safetensors"           = "$hf/Pixal3D/resolve/main/clip_vision/dino_v3_L_naf_fp32.safetensors"
	"diffusion_models\pixal3d_int8_convrot.safetensors"    = "$hf/Pixal3D/resolve/main/diffusion_models/pixal3d_int8_convrot.safetensors"
	"diffusion_models\trellis_2_int8_convrot.safetensors"  = "$hf/TRELLIS.2/resolve/main/diffusion_models/trellis_2_int8_convrot.safetensors"
	"vae\trellis_2_shape_vae_bf16.safetensors"             = "$hf/Pixal3D/resolve/main/vae/trellis_2_shape_vae_bf16.safetensors"
	"vae\trellis_2_texture_vae_bf16.safetensors"           = "$hf/Pixal3D/resolve/main/vae/trellis_2_texture_vae_bf16.safetensors"
}
$kindNames = @{ flux2_klein = "FLUX.2 klein (pictures)"; krea2_turbo = "Krea-2 Turbo (pictures)"; z_image_turbo = "Z-Image Turbo (pictures)"; z_image = "Z-Image (pictures)"; "3d" = "3D models (Pixal3D / TRELLIS.2)" }
$readmeUrl = "https://github.com/kasherdata/prop-maker#3-download-the-models"

## Which model files are missing. With a known ComfyUI folder it looks in
## ComfyUI\models\; with a ComfyUI started by hand it asks the running ComfyUI.
## With neither (Test-CanCheckModels is false) it can't tell and reports nothing missing.
function Test-CanCheckModels {
	if ($comfyDir) { return $true }
	try { Invoke-RestMethod "http://127.0.0.1:8188/system_stats" -TimeoutSec 3 | Out-Null; return $true } catch { return $false }
}
function Get-MissingFiles([string[]]$kinds) {
	$want = @($kinds | ForEach-Object { $modelFiles[$_] } | Select-Object -Unique)
	if ($comfyDir) {
		$models = Join-Path $comfyDir "ComfyUI\models"
		return @($want | Where-Object { -not (Test-Path (Join-Path $models $_)) })
	}
	try {
		$have = @{}
		foreach ($folder in @($want | ForEach-Object { ($_ -split '\\')[0] } | Select-Object -Unique)) {
			$have[$folder] = @(Invoke-RestMethod "http://127.0.0.1:8188/models/$folder" -TimeoutSec 3)
		}
		return @($want | Where-Object { $f, $file = $_ -split '\\', 2; $have[$f] -notcontains $file })
	} catch { return @() }
}

## A small window listing the missing files: what each is for, which folder it
## goes in, and a Download link (opens in the web browser).
function Show-MissingModels([string[]]$kinds, $intro) {
	$dlg = New-Object Windows.Forms.Form
	$dlg.Text = "Prop Maker: model files missing"; $dlg.Width = 820; $dlg.Height = 560; $dlg.StartPosition = "CenterScreen"
	$dlg.Font = New-Object Drawing.Font("Segoe UI", [single]9.5)
	$panel = New-Object Windows.Forms.FlowLayoutPanel
	$panel.Dock = "Fill"; $panel.FlowDirection = "TopDown"; $panel.WrapContents = $false; $panel.AutoScroll = $true; $panel.Padding = New-Object Windows.Forms.Padding 10
	$add = { param($c) [void]$panel.Controls.Add($c) }
	$head = New-Object Windows.Forms.Label
	$head.MaximumSize = New-Object Drawing.Size 760, 0; $head.AutoSize = $true
	$where = if ($comfyDir) { Join-Path $comfyDir "ComfyUI\models" } else { "ComfyUI_windows_portable\ComfyUI\models" }
	$head.Text = "$intro`n`nDownload each file below (click Download; no account needed) and put it in the folder shown, inside:`n$where`nCreate the folder if it doesn't exist. Then close and reopen Prop Maker. README.md has the full list with sizes and licenses."
	& $add $head
	foreach ($k in $kinds) {
		$miss = @(Get-MissingFiles @($k))
		if ($miss.Count -eq 0) { continue }
		$t = New-Object Windows.Forms.Label
		$t.Text = $kindNames[$k]; $t.AutoSize = $true; $t.Font = New-Object Drawing.Font("Segoe UI", [single]10, [Drawing.FontStyle]::Bold)
		$t.Margin = New-Object Windows.Forms.Padding 0, 12, 0, 2
		& $add $t
		foreach ($m in $miss) {
			$folder, $file = $m -split '\\', 2
			$l = New-Object Windows.Forms.LinkLabel
			$l.AutoSize = $true
			$l.Text = "$file   ->   models\$folder      Download"
			$l.LinkArea = New-Object Windows.Forms.LinkArea ($l.Text.Length - 8), 8
			$l.Tag = $downloadUrl[$m]
			$l.Add_LinkClicked({ Start-Process $this.Tag })
			& $add $l
		}
	}
	$bar = New-Object Windows.Forms.FlowLayoutPanel
	$bar.Dock = "Bottom"; $bar.Height = 44
	$bOpen = New-Object Windows.Forms.Button; $bOpen.Text = "Open the models folder"; $bOpen.Width = 190; $bOpen.Height = 32
	$bOpen.Enabled = [bool]$comfyDir
	$bOpen.Add_Click({ Start-Process explorer.exe (Join-Path $comfyDir "ComfyUI\models") })
	$bRead = New-Object Windows.Forms.Button; $bRead.Text = "Open the download list (web)"; $bRead.Width = 220; $bRead.Height = 32
	$bRead.Add_Click({ Start-Process $readmeUrl })
	$bOk = New-Object Windows.Forms.Button; $bOk.Text = "OK"; $bOk.Width = 90; $bOk.Height = 32; $bOk.DialogResult = "OK"
	$bar.Controls.AddRange(@($bOpen, $bRead, $bOk))
	$dlg.AcceptButton = $bOk
	$dlg.Controls.AddRange(@($panel, $bar))
	[void]$dlg.ShowDialog()
}
if ($comfyDir) { $env:COMFYUI_DIR = $comfyDir }

$house = "Product photo of a single {0}. The whole object fully in frame and centered, straight-on side view at eye level, standing upright on the ground, plain light grey studio background, soft even lighting, nothing else in the picture"
$conceptWording = "Turn this drawing into a {0}. Keep the drawing's shape, pose and proportions. The whole object fully in frame and centered, plain light grey studio background, soft even lighting"
## "Make 3 views": a front picture first, then the same prop turned round (the front picture is the reference).
$viewFront = "Product photo of a single {0}. Seen from the front, straight-on at eye level. The whole object fully in frame and centered, standing upright on the ground, plain light grey studio background, soft even lighting, nothing else in the picture"
$viewTurn = "The exact same object as in the reference picture ({0}), now seen from {1}. Keep its shape, size, proportions, materials and colours exactly the same; only the camera moves around it. The whole object fully in frame and centered, standing upright on the ground, plain light grey studio background, soft even lighting, nothing else in the picture"

# ---------- Jobs (one at a time) ----------
$script:jobs = New-Object System.Collections.ArrayList
$script:running = $null
$script:nextId = 1

function Add-Job($title, $file, [string[]]$arguments, $then3d) {
	$job = [pscustomobject]@{
		id = $script:nextId; title = $title; file = $file; arguments = $arguments; then3d = $then3d
		status = "waiting"; log = (Join-Path $jobLogs "job_$(Get-Date -Format yyyyMMdd_HHmmss)_$($script:nextId).txt"); process = $null
		needs = $null; fillRefs = $null  # used by "Make 3 views"
	}
	$script:nextId++
	[void]$script:jobs.Add($job)
}

function Start-NextJob {
	if ($script:running) {
		if (-not $script:running.process.HasExited) { return }
		$done = $script:running
		$script:running = $null
		$done.status = if ($done.process.ExitCode -eq 0) { "done" } else { "failed" }
		if ($done.status -eq "done" -and $done.then3d) {
			# "Then make 3D": use the newest picture the job made.
			$pic = Get-ChildItem (Join-Path $gen $done.then3d.name) -Filter "*.png" -ErrorAction SilentlyContinue |
				Where-Object { $_.Name -notlike "*_preview.png" } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
			if ($pic) { Add-3DJob $done.then3d.name $pic.FullName $done.then3d.trellis }
		}
		if ($done.status -eq "done" -and $done.fillRefs) {
			# "Make 3 views" finished: put the views in the reference squares.
			for ($s = 0; $s -lt 3; $s++) { if (Test-Path $done.fillRefs[$s]) { Set-Ref $s $done.fillRefs[$s] } }
			$lblErr.ForeColor = "ForestGreen"
			$lblErr.Text = "The 3 views are in the reference squares: press Start to make pictures guided by them."
		}
		if ($done.status -eq "done" -and $done.file -eq "make_3d.ps1" -and $blender) {
			$name = $done.arguments[1]
			$glb = Join-Path $gen "$name\${name}_3d.glb"
			Add-Job "Preview $name" "blender" @("-b", "--python", (Join-Path $here "render_preview.py"), "--", $glb, ($glb -replace '\.glb$', '_preview.png')) $null
		}
	}
	# A job that needs an earlier job's picture (the 3 views) is dropped if that job didn't work.
	do {
		$next = $script:jobs | Where-Object { $_.status -eq "waiting" } | Select-Object -First 1
		if (-not $next) { return }
		$needed = if ($next.needs) { $script:jobs | Where-Object { $_.id -eq $next.needs } }
		$skip = $needed -and $needed.status -in "failed", "cancelled"
		if ($skip) { $next.status = "cancelled" }
	} while ($skip)
	if ($next.file -eq "blender") {
		$exe = $blender; $argList = ($next.arguments | ForEach-Object { "`"$_`"" }) -join " "
		$next.process = Start-Process $exe -ArgumentList $argList -WindowStyle Hidden -PassThru -RedirectStandardOutput $next.log
	} else {
		# Option names (-Name) stay bare; values are quoted. The output goes to the job's log.
		$argText = ($next.arguments | ForEach-Object { if ($_ -match '^-[A-Za-z0-9]+$') { $_ } else { "'" + ($_ -replace "'", "''") + "'" } }) -join " "
		$cmd = "& '$(Join-Path $art $next.file)' $argText *> '$($next.log)'; exit `$LASTEXITCODE"
		$encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
		$next.process = Start-Process powershell -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded"
	}
	[void]$next.process.Handle  # keeps the exit code readable later
	$next.status = "running"
	$script:running = $next
}

function Add-3DJob($name, $picture, $trellis) {
	$a = @("-Name", $name, "-Picture", $picture)
	if ($trellis) { $a += "-Trellis2" }
	Add-Job "3D model $name" "make_3d.ps1" $a $null
}

## The "From my list" tab shows the props in my_props.txt (one per line:
## name | what it is). Props whose 3D model is already made are left out, so
## finished ones disappear the next time Prop Maker opens.
$listFile = Join-Path $art "my_props.txt"
function Read-Assets {
	if (-not (Test-Path $listFile)) { return }
	foreach ($line in Get-Content -Encoding utf8 $listFile) {
		$t = $line.Trim()
		if (-not $t -or $t.StartsWith("#")) { continue }
		$p = @($t.Split("|") | ForEach-Object { $_.Trim() })
		if ($p.Count -lt 2 -or $p[0] -notmatch '^[a-z0-9_]+$') { continue }
		$name = $p[0]; $what = $p[1..($p.Count - 1)] -join " | "
		if (Test-Path (Join-Path $gen "$name\${name}_3d.glb")) { continue }
		[pscustomobject]@{ Name = $name; What = $what }
	}
}

# ---------- Small helpers for building the window ----------
function New-Control($type, $props) {
	$c = New-Object "System.Windows.Forms.$type"
	foreach ($k in $props.Keys) { $c.$k = $props[$k] }
	return $c
}
function Read-Image($path) {
	# Load without locking the file (so scripts can still overwrite it).
	$bytes = [IO.File]::ReadAllBytes($path)
	return [Drawing.Image]::FromStream((New-Object IO.MemoryStream(, $bytes)))
}
function New-Thumb($path, $size, $label) {
	$bmp = New-Object Drawing.Bitmap $size, $size
	$g = [Drawing.Graphics]::FromImage($bmp)
	$g.Clear([Drawing.Color]::FromArgb(200, 200, 200))
	$g.InterpolationMode = "HighQualityBicubic"
	if ($path -and (Test-Path $path)) {
		# A picture that is still being saved can't be read yet: draw it next time.
		try { $img = Read-Image $path } catch { $img = $null; $script:thumbFailed = $true }
		if ($img) {
			$scale = [Math]::Min($size / $img.Width, $size / $img.Height)
			$w = [int]($img.Width * $scale); $h = [int]($img.Height * $scale)
			$g.DrawImage($img, [int](($size - $w) / 2), [int](($size - $h) / 2), $w, $h)
			$img.Dispose()
		}
	}
	if ($label) {
		$g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(200, 40, 40, 40))), 0, 0, 34, 18)
		$g.DrawString($label, (New-Object Drawing.Font("Segoe UI", [single]8, [Drawing.FontStyle]::Bold)), [Drawing.Brushes]::Gold, 3, 2)
	}
	$g.Dispose()
	return $bmp
}

# ---------- The window ----------
$form = New-Control Form @{ Text = "Prop Maker"; Width = 1300; Height = 900; StartPosition = "CenterScreen"; Font = (New-Object Drawing.Font("Segoe UI", [single]9.5)) }
$split = New-Control SplitContainer @{ Dock = "Fill"; Orientation = "Horizontal"; SplitterDistance = 330 }
$form.Controls.Add($split)
$top = New-Control SplitContainer @{ Dock = "Fill"; SplitterDistance = 820 }
$split.Panel1.Controls.Add($top)

# Left top: the four ways to make props, then shared options.
$tabs = New-Control TabControl @{ Left = 8; Top = 8; Width = 800; Height = 230; Anchor = "Top,Left,Right" }
$top.Panel1.Controls.Add($tabs)

$tList = New-Control TabPage @{ Text = "From my list" }
$assetBox = New-Control CheckedListBox @{ Left = 6; Top = 6; Width = 670; Height = 185; CheckOnClick = $true; Anchor = "Top,Left,Right,Bottom" }
function Update-List {
	$script:assets = @(Read-Assets)
	$assetBox.Items.Clear()
	foreach ($a in $script:assets) { [void]$assetBox.Items.Add("$($a.Name)  -  $($a.What)") }
}
Update-List
$btnAll = New-Control Button @{ Text = "Tick all"; Left = 684; Top = 6; Width = 100; Anchor = "Top,Right" }
$btnNone = New-Control Button @{ Text = "Untick all"; Left = 684; Top = 40; Width = 100; Anchor = "Top,Right" }
$btnEdit = New-Control Button @{ Text = "Edit my list"; Left = 684; Top = 90; Width = 100; Anchor = "Top,Right" }
$btnReload = New-Control Button @{ Text = "Reload list"; Left = 684; Top = 124; Width = 100; Anchor = "Top,Right" }
$btnAll.Add_Click({ for ($i = 0; $i -lt $assetBox.Items.Count; $i++) { $assetBox.SetItemChecked($i, $true) } })
$btnNone.Add_Click({ for ($i = 0; $i -lt $assetBox.Items.Count; $i++) { $assetBox.SetItemChecked($i, $false) } })
$btnEdit.Add_Click({
	if (-not (Test-Path $listFile)) { Set-Content -Encoding utf8 $listFile "# One prop per line:  name | what it is" }
	Start-Process notepad $listFile
})
$btnReload.Add_Click({ Update-List })
$tList.Controls.AddRange(@($assetBox, $btnAll, $btnNone, $btnEdit, $btnReload))

## "Type a prompt": say what the prop is; the name fills itself in from the first
## words (you can change it). A name that already has a folder gets _2, _3, ...
## so an older prop's pictures and 3D model are never mixed up or overwritten.
$tText = New-Control TabPage @{ Text = "Type a prompt" }
$tText.Controls.Add((New-Control Label @{ Text = "What is the prop?"; Left = 6; Top = 10; AutoSize = $true }))
$txtPrompt = New-Control TextBox @{ Left = 220; Top = 6; Width = 360; Height = 110; Multiline = $true; ScrollBars = "Vertical" }
$tText.Controls.Add((New-Control Label @{ Text = "e.g. a clay water jar with two handles"; Left = 6; Top = 32; Width = 205; Height = 40; ForeColor = "Gray" }))
$tText.Controls.Add((New-Control Label @{ Text = "Name (small letters, numbers, _):"; Left = 6; Top = 128; AutoSize = $true }))
$txtName = New-Control TextBox @{ Left = 220; Top = 124; Width = 250 }
$txtHouse = New-Control CheckBox @{ Text = "Add the prop wording (plain background, whole object, side view)"; Left = 6; Top = 156; AutoSize = $true; Checked = $true }
$tText.Controls.AddRange(@($txtPrompt, $txtName, $txtHouse))

## Up to 3 reference pictures (optional): pictures you already have of what the
## prop should look like. Click a square (or drag a picture onto it, or use
## "Use as reference" on a big gallery picture). Only FLUX.2 klein can use them.
## They are not re-rolls: the AI draws new pictures that copy their look.
## "Make 3 views" fills the squares with the front, side and back of one prop.
$script:refPaths = @($null, $null, $null)
$refTitle = New-Control Label @{ Text = "Reference pictures (optional, up to 3):"; AutoSize = $true; Top = 6 }
$refHelp = New-Control LinkLabel @{ Text = "What do these do?"; AutoSize = $true; Top = 166 }
$btnViews = New-Control Button @{ Text = "Make 3 views (front, side, back)"; Top = 132; Width = 240; Height = 28 }
$refHelpText = @"
Reference pictures are pictures you ALREADY HAVE: a photo, a drawing, or a picture from the gallery below. Click a square to choose one, drag one onto it, or open a gallery picture big and press "Use as reference picture".

When you press Start, the picture AI (always FLUX.2 klein) draws NEW pictures that copy their shape, materials and details. It does not change or re-roll the pictures in the squares.

- 1 picture: the AI follows it closely.
- 2 or 3 pictures: they should all show the SAME prop, for example its front, side and back. Different props in the squares get blended into one.
- "Pictures: 4" under the tabs is the number of tries. Each try uses a new random seed (a re-roll); the squares stay the same for every try.

"Make 3 views" makes the 3 squares for you from what you typed:
1. a front picture of the prop (using any pictures already in the squares as a guide),
2. the AI shows that same prop from the side,
3. and from the back.
The 3 pictures go into a "<name>_views" folder in the gallery and into the squares (about 2 to 3 minutes). Then press Start to make the final pictures guided by all 3, or double-click one of the views in the gallery to use it for 3D straight away.

The 3D step always uses ONE picture. The views help the picture AI keep the prop the same all the way round, and let you check its back before spending 10 minutes on 3D.
"@
$refHelp.Add_LinkClicked({ [void][Windows.Forms.MessageBox]::Show($refHelpText, "Reference pictures and 3 views") })
$tips = New-Object Windows.Forms.ToolTip
$tips.SetToolTip($btnViews, "Makes a front picture of what you typed, then the same prop from the side and back,`nand puts all 3 in the reference squares. Uses FLUX.2 klein.")
$tText.Controls.AddRange(@($refTitle, $refHelp, $btnViews))
$refBoxes = @(); $refClears = @()
function Set-Ref($slot, $path) {
	$script:refPaths[$slot] = $path
	$refBoxes[$slot].Image = if ($path) { Read-Image $path } else { $null }
	$refClears[$slot].Enabled = [bool]$path
	Update-ModelBox
}
function Get-Refs { return @($script:refPaths | Where-Object { $_ }) }
function Add-Ref($path) {
	# Fills the first empty square; if all 3 are full, replaces the last one.
	$slot = [array]::IndexOf($script:refPaths, $null)
	if ($slot -lt 0) { $slot = 2 }
	Set-Ref $slot $path
	$tabs.SelectedTab = $tText
}
for ($s = 0; $s -lt 3; $s++) {
	$box = New-Control PictureBox @{ Top = 26; Width = 76; Height = 76; SizeMode = "Zoom"; BorderStyle = "FixedSingle"; BackColor = "Gainsboro"; Cursor = "Hand"; Tag = $s; AllowDrop = $true }
	$clr = New-Control Button @{ Text = "Clear"; Top = 104; Width = 76; Height = 26; Tag = $s; Enabled = $false }
	$box.Add_Click({
		$dlg = New-Control OpenFileDialog @{ Filter = "Pictures|*.png;*.jpg;*.jpeg;*.webp"; InitialDirectory = [Environment]::GetFolderPath("MyPictures") }
		if ($dlg.ShowDialog() -eq "OK") { Set-Ref $this.Tag $dlg.FileName }
	})
	$box.Add_DragEnter({ if ($_.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)) { $_.Effect = "Copy" } })
	$box.Add_DragDrop({
		$f = @($_.Data.GetData([Windows.Forms.DataFormats]::FileDrop))[0]
		if ($f -match '\.(png|jpe?g|webp)$') { Set-Ref $this.Tag $f }
	})
	$clr.Add_Click({ Set-Ref $this.Tag $null })
	$refBoxes += $box; $refClears += $clr
}
$tText.Controls.AddRange($refBoxes + $refClears)
# The prompt box and the reference squares follow the tab's width
# (anchoring alone stretched the prompt box past the edge).
$tText.Add_Resize({
	$w = $tText.ClientSize.Width
	$refLeft = $w - 3 * 82 - 4
	for ($s = 0; $s -lt 3; $s++) { $refBoxes[$s].Left = $refLeft + $s * 82; $refClears[$s].Left = $refLeft + $s * 82 }
	$refTitle.Left = $refLeft; $refHelp.Left = $refLeft; $btnViews.Left = $refLeft; $btnViews.Width = 3 * 82 - 6
	$txtPrompt.Width = [Math]::Max(150, $refLeft - 232)
})
function Get-AutoName($text) {
	$words = @(($text.ToLower() -replace '[^a-z0-9]+', ' ').Split(" ", [StringSplitOptions]::RemoveEmptyEntries) |
		Where-Object { $_ -notin "a", "an", "the", "of", "with", "and" } | Select-Object -First 4)
	$n = ($words -join "_")
	if (-not $n) { return "" }
	$base = $n; $i = 2
	while (Test-Path (Join-Path $gen $n)) { $n = "${base}_$i"; $i++ }
	return $n
}
$script:autoName = ""
$txtPrompt.Add_TextChanged({
	# Only fill the name while you haven't typed your own.
	if ($txtName.Text -eq $script:autoName) { $script:autoName = Get-AutoName $txtPrompt.Text; $txtName.Text = $script:autoName }
})

$tDraw = New-Control TabPage @{ Text = "From my drawing" }
$drawPic = New-Control PictureBox @{ Left = 6; Top = 6; Width = 180; Height = 185; SizeMode = "Zoom"; BorderStyle = "FixedSingle" }
$btnDraw = New-Control Button @{ Text = "Choose drawing..."; Left = 200; Top = 6; Width = 150 }
$drawPath = New-Control Label @{ Left = 360; Top = 10; AutoSize = $true; Text = "No drawing chosen" }
$tDraw.Controls.Add((New-Control Label @{ Text = "Name:"; Left = 200; Top = 48; AutoSize = $true }))
$drawName = New-Control TextBox @{ Left = 330; Top = 44; Width = 250 }
$tDraw.Controls.Add((New-Control Label @{ Text = "What is it, how should it look?"; Left = 200; Top = 80; AutoSize = $true }))
$drawPrompt = New-Control TextBox @{ Left = 200; Top = 102; Width = 580; Height = 85; Multiline = $true; Anchor = "Top,Left,Right" }
$btnDraw.Add_Click({
	$dlg = New-Control OpenFileDialog @{ Filter = "Pictures|*.png;*.jpg;*.jpeg;*.webp"; InitialDirectory = [Environment]::GetFolderPath("MyPictures") }
	if ($dlg.ShowDialog() -eq "OK") { $drawPath.Text = $dlg.FileName; $drawPic.Image = Read-Image $dlg.FileName }
})
$tDraw.Controls.AddRange(@($drawPic, $btnDraw, $drawPath, $drawName, $drawPrompt))

$t3d = New-Control TabPage @{ Text = "Picture -> 3D" }
$t3d.Controls.Add((New-Control Label @{ Text = "Double-click a picture in the gallery below and press ""Use this picture for 3D"", or:"; Left = 6; Top = 10; AutoSize = $true }))
$btnPick = New-Control Button @{ Text = "Choose a picture file..."; Left = 6; Top = 36; Width = 180 }
$pickPic = New-Control PictureBox @{ Left = 600; Top = 6; Width = 185; Height = 185; SizeMode = "Zoom"; BorderStyle = "FixedSingle"; Anchor = "Top,Right" }
$pickLabel = New-Control Label @{ Left = 6; Top = 72; Width = 580; Height = 40; Text = "No picture picked yet." }
$t3d.Controls.Add((New-Control Label @{ Text = "Name for the 3D model:"; Left = 6; Top = 122; AutoSize = $true }))
$pickName = New-Control TextBox @{ Left = 170; Top = 118; Width = 250 }
$script:picked = $null
function Set-Picked($path) {
	$script:picked = $path
	$pickLabel.Text = "Picked: $path"
	$pickPic.Image = Read-Image $path
	$pickName.Text = (Split-Path -Leaf (Split-Path -Parent $path)) -replace '_krea2$', ''
	$tabs.SelectedTab = $t3d
}
$btnPick.Add_Click({
	$dlg = New-Control OpenFileDialog @{ Filter = "Pictures|*.png;*.jpg;*.jpeg"; InitialDirectory = $gen }
	if ($dlg.ShowDialog() -eq "OK") { Set-Picked $dlg.FileName }
})
$t3d.Controls.AddRange(@($btnPick, $pickPic, $pickLabel, $pickName))
$tabs.TabPages.AddRange(@($tText, $tList, $tDraw, $t3d))

# Shared options under the tabs.
$opt = New-Control FlowLayoutPanel @{ Left = 8; Top = 244; Width = 800; Height = 70; Anchor = "Top,Left,Right" }
$opt.Controls.Add((New-Control Label @{ Text = "Picture AI:"; AutoSize = $true; Margin = (New-Object Windows.Forms.Padding 0, 6, 0, 0) }))
$cmbModel = New-Control ComboBox @{ DropDownStyle = "DropDownList"; Width = 130 }
[void]$cmbModel.Items.AddRange(@("flux2_klein", "krea2_turbo", "z_image_turbo", "z_image")); $cmbModel.SelectedIndex = 0
$opt.Controls.Add($cmbModel)
$opt.Controls.Add((New-Control Label @{ Text = "Pictures:"; AutoSize = $true; Margin = (New-Object Windows.Forms.Padding 10, 6, 0, 0) }))
$numCount = New-Control NumericUpDown @{ Minimum = 1; Maximum = 8; Value = 4; Width = 50 }
$opt.Controls.Add($numCount)
$chk3d = New-Control CheckBox @{ Text = "Then make a 3D model (~10 min)"; AutoSize = $true; Margin = (New-Object Windows.Forms.Padding 10, 4, 0, 0) }
$chkTrellis = New-Control CheckBox @{ Text = "Use TRELLIS.2 for 3D (default Pixal3D)"; AutoSize = $true; Margin = (New-Object Windows.Forms.Padding 10, 4, 0, 0) }
$btnStart = New-Control Button @{ Text = "Start"; Width = 100; Height = 30; Font = (New-Object Drawing.Font("Segoe UI", [single]10, [Drawing.FontStyle]::Bold)) }
$btnReview = New-Control Button @{ Text = "Review 3D models (web page)"; Width = 200; Height = 30; Margin = (New-Object Windows.Forms.Padding 10, 3, 3, 3) }
$lblErr = New-Control Label @{ AutoSize = $true; ForeColor = "Firebrick"; Margin = (New-Object Windows.Forms.Padding 10, 2, 0, 0); MaximumSize = (New-Object Drawing.Size 430, 0) }
$opt.Controls.AddRange(@($chk3d, $chkTrellis, $btnStart, $btnReview, $lblErr))
$opt.Height = 82  # room for a message of two lines next to the buttons
$tips.SetToolTip($btnReview, "Opens Prop Review in your web browser: spin each 3D model around,`nmark it Keep / Maybe / Reject, star the best picture and write a note.")
$top.Panel1.Controls.Add($opt)
function Update-ModelBox {
	# Drawings and reference pictures only work with FLUX.2 klein; Picture -> 3D makes no pictures.
	if ($tabs.SelectedTab -eq $tText -and (Get-Refs).Count -gt 0) { $cmbModel.SelectedItem = "flux2_klein"; $cmbModel.Enabled = $false }
	else { $cmbModel.Enabled = $tabs.SelectedTab -ne $tDraw -and $tabs.SelectedTab -ne $t3d }
}
$tabs.Add_SelectedIndexChanged({
	if ($tabs.SelectedTab -eq $tDraw) { $cmbModel.SelectedItem = "flux2_klein" }
	Update-ModelBox
})
# Picking a picture AI whose files aren't downloaded says so right away.
$cmbModel.Add_SelectedIndexChanged({
	$m = @(Get-MissingFiles @([string]$cmbModel.SelectedItem))
	$lblErr.Text = if ($m.Count -gt 0) { "$($kindNames[[string]$cmbModel.SelectedItem]) isn't downloaded yet (see the yellow bar)." } else { "" }
})

## Yellow bar at the top of the window when model files are missing.
## Clicking it opens the list of files with download links.
$banner = New-Control Label @{ Dock = "Top"; Height = 30; BackColor = "Khaki"; ForeColor = "Black"; Visible = $false; Cursor = "Hand"; TextAlign = "MiddleLeft"; Padding = (New-Object Windows.Forms.Padding 8, 0, 0, 0); Font = (New-Object Drawing.Font("Segoe UI", [single]9.5, [Drawing.FontStyle]::Bold)) }
$form.Controls.Add($banner)
$split.BringToFront()  # the window's main area fills what the bar leaves
$allKinds = @("flux2_klein", "krea2_turbo", "z_image_turbo", "z_image", "3d")
$banner.Add_Click({ Show-MissingModels $allKinds "Some model files Prop Maker uses aren't in ComfyUI's models folder yet." })
function Test-Models([bool]$popup) {
	$missingKinds = @($allKinds | Where-Object { @(Get-MissingFiles @($_)).Count -gt 0 })
	if (-not (Test-CanCheckModels)) {
		# No ComfyUI folder and no ComfyUI running: nothing to check against.
		$banner.Text = "  Can't check the model files: Prop Maker doesn't know where ComfyUI is. Start ComfyUI, or delete comfyui_folder.txt and reopen Prop Maker to pick its folder."
		$banner.Visible = $true; return
	}
	$pictureKinds = @("flux2_klein", "krea2_turbo", "z_image_turbo", "z_image")
	$noPictures = @($pictureKinds | Where-Object { $_ -notin $missingKinds }).Count -eq 0
	$parts = @()
	if ($noPictures) { $parts += "no picture AI (download at least FLUX.2 klein)" }
	elseif ("flux2_klein" -in $missingKinds) { $parts += "FLUX.2 klein (needed for drawings and reference pictures)" }
	if ("3d" -in $missingKinds) { $parts += "the 3D models (needed for any 3D)" }
	$optional = @($missingKinds | Where-Object { $_ -in "krea2_turbo", "z_image_turbo", "z_image" })
	if ($parts.Count -gt 0) {
		$banner.Text = "  Missing model files: " + ($parts -join "; ") + ".  Click here to see what to download and where."
		$banner.BackColor = "Khaki"; $banner.Visible = $true
		if ($popup) {
			$need = @("flux2_klein", "3d") | Where-Object { $_ -in $missingKinds }
			Show-MissingModels $need ("Prop Maker can't do everything yet. Missing: " + ($parts -join "; ") + ".")
		}
	} elseif ($optional.Count -gt 0) {
		$banner.Text = "  Optional picture AIs not downloaded: " + (($optional | ForEach-Object { $kindNames[$_] -replace ' \(pictures\)', '' }) -join ", ") + ". Click here for the links."
		$banner.BackColor = "LightYellow"; $banner.Visible = $true
	} else { $banner.Visible = $false }
	if (-not $blender) { $lblErr.Text = "Blender not found: no preview pictures for 3D models (optional, free from blender.org)." }
}

# Right top: jobs.
$jobsList = New-Control ListView @{ Dock = "Fill"; View = "Details"; FullRowSelect = $true }
[void]$jobsList.Columns.Add("Job", 160); [void]$jobsList.Columns.Add("Status", 65); [void]$jobsList.Columns.Add("Last message", 210)
$btnCancel = New-Control Button @{ Text = "Cancel waiting jobs"; Dock = "Bottom"; Height = 30 }
$btnCancel.Add_Click({ foreach ($j in $script:jobs) { if ($j.status -eq "waiting") { $j.status = "cancelled" } } })
$jobsList.Add_DoubleClick({ $j = $script:jobs | Where-Object { $_.id -eq $jobsList.SelectedItems[0].Tag }; if ($j -and (Test-Path $j.log)) { Start-Process notepad $j.log } })
$top.Panel2.Controls.AddRange(@($jobsList, $btnCancel))
$top.Panel2.Controls.Add((New-Control Label @{ Text = "Jobs (one at a time; double-click one to see its log)"; Dock = "Top"; Height = 22 }))

# Bottom: gallery.
$images = New-Object Windows.Forms.ImageList
$images.ImageSize = New-Object Drawing.Size 128, 128
$images.ColorDepth = "Depth32Bit"
$gallery = New-Control ListView @{ Dock = "Fill"; View = "LargeIcon"; LargeImageList = $images; MultiSelect = $false }
$split.Panel2.Controls.Add($gallery)
$split.Panel2.Controls.Add((New-Control Label @{ Text = "Gallery (newest first). Double-click a picture to see it full size; double-click a 3D model to open it in Blender."; Dock = "Top"; Height = 22 }))

$script:gallerySig = ""
function Update-Gallery {
	$folders = Get-ChildItem $gen -Directory | Where-Object { $_.Name -ne "prop_maker_jobs" } | Sort-Object LastWriteTime -Descending
	$files = foreach ($f in $folders) {
		Get-ChildItem $f.FullName -File | Where-Object { $_.Extension -in ".png", ".jpg", ".glb" -and $_.Name -notlike "*_preview.png" } | Sort-Object LastWriteTime -Descending
	}
	$sig = ($files | ForEach-Object { "$($_.FullName)|$($_.LastWriteTime.Ticks)" }) -join ";"
	foreach ($f in $files | Where-Object { $_.Extension -eq ".glb" }) {
		$p = $f.FullName -replace '\.glb$', '_preview.png'
		if (Test-Path $p) { $sig += ";$p" }
	}
	if ($sig -eq $script:gallerySig) { return }
	$script:gallerySig = $sig
	$gallery.BeginUpdate()
	$gallery.Items.Clear(); $gallery.Groups.Clear(); $images.Images.Clear()
	foreach ($f in $folders) {
		$mine = @($files | Where-Object { $_.DirectoryName -eq $f.FullName })
		if (-not $mine) { continue }
		$group = $gallery.Groups.Add($f.Name, $f.Name)
		foreach ($file in $mine) {
			if ($file.Extension -eq ".glb") { $thumb = New-Thumb ($file.FullName -replace '\.glb$', '_preview.png') 128 "3D" }
			else { $thumb = New-Thumb $file.FullName 128 $null }
			$images.Images.Add($thumb)
			$item = [Windows.Forms.ListViewItem]::new([string]$file.Name, [int]($images.Images.Count - 1))
			$item.Group = $group; $item.Tag = $file.FullName
			[void]$gallery.Items.Add($item)
		}
	}
	$gallery.EndUpdate()
	if ($script:thumbFailed) { $script:thumbFailed = $false; $script:gallerySig = "" }  # try again on the next tick
}

function Show-Big($path) {
	$script:bigPath = $path
	$script:bigForm = $v = New-Control Form @{ Text = (Split-Path -Leaf $path); Width = 1000; Height = 1000; StartPosition = "CenterParent"; KeyPreview = $true }
	$pb = New-Control PictureBox @{ Dock = "Fill"; SizeMode = "Zoom"; Image = (Read-Image $path); BackColor = "Gray" }
	$bar = New-Control FlowLayoutPanel @{ Dock = "Bottom"; Height = 40 }
	$use = New-Control Button @{ Text = "Use this picture for 3D"; Width = 180; Height = 30 }
	$use.Add_Click({ Set-Picked $script:bigPath; $script:bigForm.Close() })
	$useRef = New-Control Button @{ Text = "Use as reference picture"; Width = 190; Height = 30 }
	$useRef.Add_Click({ Add-Ref $script:bigPath; $script:bigForm.Close() })
	$close = New-Control Button @{ Text = "Close"; Width = 90; Height = 30 }
	$close.Add_Click({ $script:bigForm.Close() })
	$v.Add_KeyDown({ if ($_.KeyCode -eq "Escape") { $script:bigForm.Close() } })
	$bar.Controls.AddRange(@($use, $useRef, $close))
	$v.Controls.AddRange(@($pb, $bar))
	[void]$v.ShowDialog($form)
}

function Open-InBlender($glb) {
	if (-not $blender) { [Windows.Forms.MessageBox]::Show("Blender wasn't found in Program Files.") | Out-Null; return }
	$path = $glb -replace '\\', '/'
	$code = "import bpy; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath='$path')"
	Start-Process $blender -ArgumentList "--python-expr", "`"$code`""
}

$gallery.Add_DoubleClick({
	$p = $gallery.SelectedItems[0].Tag
	if ($p -like "*.glb") { Open-InBlender $p } else { Show-Big $p }
})

# ---------- Start button ----------
function Test-Name($n) { return $n -match '^[a-z0-9_]+$' }
$btnStart.Add_Click({
	$lblErr.Text = ""; $lblErr.ForeColor = "Firebrick"
	$model = [string]$cmbModel.SelectedItem; $count = [string]$numCount.Value
	$then = { param($n) if ($chk3d.Checked) { @{ name = $n; trellis = $chkTrellis.Checked } } else { $null } }
	# Check the model files are downloaded before anything starts.
	$kinds = @()
	if ($tabs.SelectedTab -eq $tDraw -or ($tabs.SelectedTab -eq $tText -and (Get-Refs).Count -gt 0)) { $kinds += "flux2_klein" }
	elseif ($tabs.SelectedTab -ne $t3d) { $kinds += $model }
	if ($chk3d.Checked -or $tabs.SelectedTab -eq $t3d) { $kinds += "3d" }
	$missing = @(Get-MissingFiles $kinds)
	if ($missing.Count -gt 0) {
		$lblErr.Text = "Missing model file(s): nothing was started."
		Show-MissingModels $kinds "This job can't start yet: some model files it needs aren't downloaded."
		return
	}
	switch ($tabs.SelectedIndex) {
		1 {
			if ($assetBox.CheckedIndices.Count -eq 0) { $lblErr.Text = "Tick at least one prop."; return }
			foreach ($i in $assetBox.CheckedIndices) {
				$a = $script:assets[$i]
				Add-Job "Pictures $($a.Name)" "generate_image.ps1" @("-Model", $model, "-Name", $a.Name, "-Prompt", ($house -f $a.What), "-Count", $count) (& $then $a.Name)
			}
		}
		0 {
			$n = $txtName.Text.Trim(); $p = ($txtPrompt.Text -replace '\s+', ' ').Trim()
			if (-not (Test-Name $n)) { $lblErr.Text = "Name: small letters, numbers and _ only."; return }
			if (-not $p) { $lblErr.Text = "Say what it is."; return }
			if ($txtHouse.Checked) { $p = $house -f $p }
			$refs = @(Get-Refs)
			$a = @("-Model", $model, "-Name", $n, "-Prompt", $p, "-Count", $count)
			if ($refs.Count -gt 0) {
				# Reference pictures: FLUX.2 klein only; the paths go to the script joined by |.
				$p = $p.TrimEnd(".") + ". Use the reference pictures as a guide for the object's shape, materials and details"
				$a = @("-Model", "flux2_klein", "-Name", $n, "-Prompt", $p, "-Count", $count, "-Reference", ($refs -join "|"))
			}
			Add-Job "Pictures $n" "generate_image.ps1" $a (& $then $n)
		}
		2 {
			$n = $drawName.Text.Trim(); $p = $drawPrompt.Text.Trim()
			if (-not (Test-Path $drawPath.Text)) { $lblErr.Text = "Choose your drawing first."; return }
			if (-not (Test-Name $n)) { $lblErr.Text = "Name: small letters, numbers and _ only."; return }
			if (-not $p) { $lblErr.Text = "Say what it is."; return }
			Add-Job "From drawing $n" "generate_image.ps1" @("-Model", "flux2_klein", "-Name", $n, "-Prompt", ($conceptWording -f $p), "-Count", $count, "-Reference", $drawPath.Text) (& $then $n)
		}
		3 {
			$n = $pickName.Text.Trim()
			if (-not $script:picked) { $lblErr.Text = "Pick a picture first."; return }
			if (-not (Test-Name $n)) { $lblErr.Text = "Name: small letters, numbers and _ only."; return }
			Add-3DJob $n $script:picked $chkTrellis.Checked
		}
	}
	Start-NextJob
	Update-Jobs
})

## "Make 3 views": 3 jobs in a row, all FLUX.2 klein, into generated\<name>_views\.
## The seeds are picked here, so the file names are known before the pictures exist:
## the side and back jobs use the front picture as their reference, and when the
## back job is done all 3 go into the reference squares.
$btnViews.Add_Click({
	$lblErr.Text = ""; $lblErr.ForeColor = "Firebrick"
	$what = ($txtPrompt.Text -replace '\s+', ' ').Trim().TrimEnd(".")
	$n = $txtName.Text.Trim()
	if (-not $what) { $lblErr.Text = "Say what the prop is first (the box on the left)."; return }
	if (-not (Test-Name $n)) { $lblErr.Text = "Name: small letters, numbers and _ only."; return }
	if (@(Get-MissingFiles @("flux2_klein")).Count -gt 0) {
		$lblErr.Text = "Missing model file(s): nothing was started."
		Show-MissingModels @("flux2_klein") "Making 3 views needs FLUX.2 klein, and some of its files aren't downloaded."
		return
	}
	$v = "${n}_views"; $i = 2
	while (Test-Path (Join-Path $gen $v)) { $v = "${n}_views_$i"; $i++ }
	$rnd = New-Object Random
	$seeds = @($rnd.Next(), $rnd.Next(), $rnd.Next())
	$pics = @($seeds | ForEach-Object { Join-Path $gen "$v\${v}_$_.png" })
	$a = @("-Model", "flux2_klein", "-Name", $v, "-Prompt", ($viewFront -f $what), "-Count", "1", "-Seed", [string]$seeds[0])
	$refs = @(Get-Refs)
	if ($refs.Count -gt 0) { $a[5] = ($viewFront -f $what) + ". Use the reference pictures as a guide for the object's shape, materials and details"; $a += @("-Reference", ($refs -join "|")) }
	Add-Job "3 views $n (front)" "generate_image.ps1" $a $null
	$front = $script:jobs[$script:jobs.Count - 1]
	Add-Job "3 views $n (side)" "generate_image.ps1" @("-Model", "flux2_klein", "-Name", $v, "-Prompt", ($viewTurn -f $what, "the side (turned a quarter of the way round)"), "-Count", "1", "-Seed", [string]$seeds[1], "-Reference", $pics[0]) $null
	$script:jobs[$script:jobs.Count - 1].needs = $front.id
	Add-Job "3 views $n (back)" "generate_image.ps1" @("-Model", "flux2_klein", "-Name", $v, "-Prompt", ($viewTurn -f $what, "the back (turned half way round)"), "-Count", "1", "-Seed", [string]$seeds[2], "-Reference", $pics[0]) $null
	$script:jobs[$script:jobs.Count - 1].needs = $front.id
	$script:jobs[$script:jobs.Count - 1].fillRefs = $pics
	Start-NextJob
	Update-Jobs
})

## "Review 3D models": Prop Review is a web page (the 3D viewer needs a web browser).
## review_models.ps1 runs it as a tiny web server on this PC only, in a hidden window;
## Prop Maker starts it when needed, opens the page, and stops it when Prop Maker closes.
$reviewPort = 8766
$reviewScript = Join-Path $here "review_models.ps1"
$script:reviewProc = $null
function Test-Review {
	try { Invoke-WebRequest "http://localhost:$reviewPort/api/picks" -UseBasicParsing -TimeoutSec 2 | Out-Null; return $true } catch { return $false }
}
$btnReview.Add_Click({
	if (-not (Test-Review)) {
		$form.Cursor = "WaitCursor"
		$script:reviewProc = Start-Process powershell -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$reviewScript`" -Port $reviewPort -NoBrowser"
		$ok = $false
		for ($i = 0; $i -lt 25 -and -not $ok; $i++) { Start-Sleep -Milliseconds 400; $ok = Test-Review }
		$form.Cursor = "Default"
		if (-not $ok) {
			try { $script:reviewProc.Kill() } catch {}
			$script:reviewProc = $null
			[void][Windows.Forms.MessageBox]::Show("Prop Review didn't start (is another program using port $reviewPort?).", "Prop Maker")
			return
		}
	}
	Start-Process "http://localhost:$reviewPort/"
})

function Update-Jobs {
	$jobsList.BeginUpdate()
	$jobsList.Items.Clear()
	foreach ($j in ($script:jobs | Select-Object -Last 40)) {
		$last = if (Test-Path $j.log) { Get-Content $j.log -Tail 1 -ErrorAction SilentlyContinue } else { "" }
		$item = New-Object Windows.Forms.ListViewItem($j.title)
		[void]$item.SubItems.Add($j.status); [void]$item.SubItems.Add("$last".Trim())
		$item.ForeColor = switch ($j.status) { "running" { "DarkOrange" } "done" { "ForestGreen" } "failed" { "Firebrick" } default { "Gray" } }
		$item.Tag = $j.id
		[void]$jobsList.Items.Insert(0, $item)
	}
	$jobsList.EndUpdate()
}

$timer = New-Control Timer @{ Interval = 2000 }
$timer.Add_Tick({
	try { Start-NextJob; Update-Jobs; Update-Gallery } catch { $lblErr.Text = "$_" }
})
$form.Add_Shown({
	$split.SplitterDistance = 330
	$top.SplitterDistance = [Math]::Max(300, $top.Width - 460)
	# The tabs fill the left side (they were made before the window had its size).
	$tabs.Width = $top.Panel1.ClientSize.Width - 16; $opt.Width = $tabs.Width
	# Warn about model files that aren't downloaded yet (a window if a needed one is missing).
	Test-Models $true
	# 3D models made before the Prop Maker existed get a preview picture too.
	if ($blender) {
		Get-ChildItem $gen -Recurse -Filter "*.glb" | Where-Object { -not (Test-Path ($_.FullName -replace '\.glb$', '_preview.png')) } | ForEach-Object {
			Add-Job "Preview $($_.BaseName)" "blender" @("-b", "--python", (Join-Path $here "render_preview.py"), "--", $_.FullName, ($_.FullName -replace '\.glb$', '_preview.png')) $null
		}
	}
	Update-Gallery; $timer.Start()
})
$form.Add_FormClosing({
	if ($script:running -or ($script:jobs | Where-Object { $_.status -eq "waiting" })) {
		$answer = [Windows.Forms.MessageBox]::Show("Jobs are still going. Close anyway? (The running job finishes; waiting jobs are dropped.)", "Prop Maker", "YesNo")
		if ($answer -ne "Yes") { $_.Cancel = $true }
	}
	# Stop the Prop Review web server if Prop Maker started it.
	if (-not $_.Cancel -and $script:reviewProc -and -not $script:reviewProc.HasExited) { try { $script:reviewProc.Kill() } catch {} }
})
[void]$form.ShowDialog()
