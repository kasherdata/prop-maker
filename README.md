# Prop Maker

Prop Maker is a small Windows program that makes **3D game props from a sentence**.
You type what the prop is ("a clay water jar with two handles"), it draws a few
pictures of it with a picture AI, and then turns the picture you like into a
textured 3D model (`.glb`) you can drop into Blender, Godot, Unity or any engine.

Everything runs **on your own PC** with free local AI models through
[ComfyUI](https://github.com/Comfy-Org/ComfyUI). No account, no cloud, no fees.

![Prop Maker](docs/screenshot.png)

## What it can do

- **Type a prompt**: describe a prop, get pictures (and a 3D model if you tick
  "Then make a 3D model"). Optionally add **up to 3 reference pictures** (photos or
  pictures of what it should look like) as a guide for shape, materials and details,
  or press **Make 3 views** to have the AI make a front, side and back picture of your prop
  and put them in those squares (see "Reference pictures and 3 views" below).
- **Review 3D models**: opens **Prop Review** in your web browser. Spin each model round,
  see all its pictures, mark it Keep / Maybe / Reject, star the best picture, write a note.
- **From my list**: tick several props from `my_props.txt` and make them all in one go.
- **From my drawing**: start from your own sketch; the AI keeps its shape.
- **Picture -> 3D**: pick any picture (one you made or one from the gallery) and make a 3D model of it.
- Jobs run **one at a time** in the background, so your graphics card never gets two at once.
- A gallery shows every picture and model. If Blender is installed, each model gets a
  preview picture, and double-clicking a model opens it in Blender.

Results go to the `generated\<prop name>\` folder, next to a notes file with the prompt
and seed of every picture (the same seed and prompt give the same picture again).

## What you need

| | |
|---|---|
| **Windows** | Windows 10 or 11. Prop Maker uses PowerShell, which comes with Windows. |
| **Graphics card** | Built and tested on an **AMD Radeon RX 9060 XT with 16 GB**. See "Hardware" below. |
| **Disk space** | About 14 GB for the 3D models plus 15-19 GB per picture model, and some room for ComfyUI itself. |
| **ComfyUI** | The free program that runs the AI models (portable Windows version). |
| **Blender** (optional) | For the preview pictures and opening models. Free from [blender.org](https://www.blender.org/download/). |

You **don't need to install Python**: the portable ComfyUI brings its own.

## Hardware

- **What it was made on:** AMD Radeon RX 9060 XT (16 GB of graphics memory), Windows 11.
  There, a FLUX.2 klein picture takes about 15-20 seconds, and a 3D model about 10 minutes.
  The first job after starting takes about a minute longer (the model loads from disk).
- **16 GB of graphics memory** is what we tested. Smaller cards were not tested; the 3D
  step is the hungriest part.
- **AMD cards:** use ComfyUI's AMD build. The newest Radeon cards (RX 9000 series) also need
  the small fix that comes with Prop Maker (step 2 of the install), or the 3D models come out
  with scrambled colors and missing parts.
- **NVIDIA cards:** use ComfyUI's NVIDIA build. The AMD fix isn't needed (it switches itself
  off on NVIDIA anyway). Prop Maker hasn't been tested on NVIDIA yet, but it only talks to
  ComfyUI, so it should work the same; please report how it goes.

## Install, step by step

### 1. Install ComfyUI
1. Go to the [ComfyUI releases page](https://github.com/Comfy-Org/ComfyUI/releases) and
   download the **Windows portable** build for your card (the AMD or the NVIDIA one).
   Prop Maker was tested with ComfyUI **0.46.0**; use that version or newer
   (older versions don't have the Pixal3D and TRELLIS.2 3D tools).
2. Unpack it with [7-Zip](https://www.7-zip.org/) somewhere with lots of free space,
   for example `C:\AI\`. You get a folder called `ComfyUI_windows_portable`.
3. Double-click `run_amd_gpu.bat` (or `run_nvidia_gpu.bat`) in that folder once. A web page
   opens when it's ready. If it opens, ComfyUI works. Close the black window to stop it.

### 2. AMD Radeon RX 9000 cards only: add the fix
Copy the folder `comfy\amd_rocm_fix` from Prop Maker into ComfyUI's
`ComfyUI_windows_portable\ComfyUI\custom_nodes\` folder. Next time ComfyUI starts, its
window shows a line starting with `amd_rocm_fix:`. To undo, delete that folder again.

### 3. Download the models
Every file goes into a folder inside `ComfyUI_windows_portable\ComfyUI\models\`.
If a folder (for example `geometry_estimation`) doesn't exist yet, create it.
Click a file name to download it (from Hugging Face, no account needed).

**The 3D models (needed for any 3D), about 14 GB:**

| File | Size | Put it in `models\...` |
|---|---|---|
| [birefnet.safetensors](https://huggingface.co/Comfy-Org/BiRefNet/resolve/main/background_removal/birefnet.safetensors) | 0.4 GB | `background_removal` |
| [moge_2_vitl_normal_fp16.safetensors](https://huggingface.co/Comfy-Org/MoGe/resolve/main/geometry_estimation/moge_2_vitl_normal_fp16.safetensors) | 0.6 GB | `geometry_estimation` |
| [dino_v3_L_naf_fp32.safetensors](https://huggingface.co/Comfy-Org/Pixal3D/resolve/main/clip_vision/dino_v3_L_naf_fp32.safetensors) | 1.1 GB | `clip_vision` |
| [pixal3d_int8_convrot.safetensors](https://huggingface.co/Comfy-Org/Pixal3D/resolve/main/diffusion_models/pixal3d_int8_convrot.safetensors) | 5.2 GB | `diffusion_models` |
| [trellis_2_int8_convrot.safetensors](https://huggingface.co/Comfy-Org/TRELLIS.2/resolve/main/diffusion_models/trellis_2_int8_convrot.safetensors) | 4.9 GB | `diffusion_models` |
| [trellis_2_shape_vae_bf16.safetensors](https://huggingface.co/Comfy-Org/Pixal3D/resolve/main/vae/trellis_2_shape_vae_bf16.safetensors) | 1.0 GB | `vae` |
| [trellis_2_texture_vae_bf16.safetensors](https://huggingface.co/Comfy-Org/Pixal3D/resolve/main/vae/trellis_2_texture_vae_bf16.safetensors) | 0.9 GB | `vae` |

**Picture models: download at least one.** Pick it in Prop Maker's "Picture AI" box.
FLUX.2 klein is the default and the only one that works with "From my drawing" and with
reference pictures.

**FLUX.2 klein 4B** (`flux2_klein`, about 15 GB): fastest, follows instructions best.

| File | Size | Put it in `models\...` |
|---|---|---|
| [flux-2-klein-4b.safetensors](https://huggingface.co/Comfy-Org/flux2-klein/resolve/main/split_files/diffusion_models/flux-2-klein-4b.safetensors) | 7.2 GB | `diffusion_models` |
| [qwen_3_4b.safetensors](https://huggingface.co/Comfy-Org/flux2-klein/resolve/main/split_files/text_encoders/qwen_3_4b.safetensors) | 7.5 GB | `text_encoders` |
| [flux2-vae.safetensors](https://huggingface.co/Comfy-Org/flux2-dev/resolve/main/split_files/vae/flux2-vae.safetensors) | 0.3 GB | `vae` |

**Krea-2 Turbo** (`krea2_turbo`, about 17 GB): a warm, painterly look. Our favourite style.

| File | Size | Put it in `models\...` |
|---|---|---|
| [krea2_turbo_fp8_scaled.safetensors](https://huggingface.co/Comfy-Org/Krea-2/resolve/main/diffusion_models/krea2_turbo_fp8_scaled.safetensors) | 12.2 GB | `diffusion_models` |
| [qwen3vl_4b_fp8_scaled.safetensors](https://huggingface.co/Comfy-Org/Krea-2/resolve/main/text_encoders/qwen3vl_4b_fp8_scaled.safetensors) | 4.9 GB | `text_encoders` |
| [qwen_image_vae.safetensors](https://huggingface.co/Comfy-Org/Krea-2/resolve/main/vae/qwen_image_vae.safetensors) | 0.2 GB | `vae` |

**Z-Image Turbo** (`z_image_turbo`, about 19 GB): fast, but pictures look alike.
**Z-Image** (`z_image`, about 19 GB): the richest detail, but slow (1-3 minutes a picture).

| File | Size | Put it in `models\...` |
|---|---|---|
| [z_image_turbo_bf16.safetensors](https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/diffusion_models/z_image_turbo_bf16.safetensors) (Z-Image Turbo) | 11.5 GB | `diffusion_models` |
| [z_image_bf16.safetensors](https://huggingface.co/Comfy-Org/z_image/resolve/main/split_files/diffusion_models/z_image_bf16.safetensors) (Z-Image) | 11.5 GB | `diffusion_models` |
| [qwen_3_4b.safetensors](https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/text_encoders/qwen_3_4b.safetensors) (both; same file as FLUX.2 klein's) | 7.5 GB | `text_encoders` |
| [ae.safetensors](https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/vae/ae.safetensors) (both) | 0.3 GB | `vae` |

Prop Maker checks these files when it opens and before each job. If one is missing, a
yellow bar at the top of its window says so, and a window lists each missing file with a
**Download** link and the folder it goes in.

### 4. Get Prop Maker
Download this project (the green **Code** button, then **Download ZIP**) and unpack it,
for example to `C:\AI\PropMaker`. Or, if you use Git:
`git clone` this repository.

## First run

1. Double-click **`PropMaker.bat`** in the Prop Maker folder.
2. The first time, it asks where ComfyUI is: pick the `ComfyUI_windows_portable` folder.
   (It remembers this in `comfyui_folder.txt`; delete that file to choose again.)
3. On the **Type a prompt** tab, write what the prop is, for example
   `a round clay water jar with two small handles`. The name fills itself in.
4. Leave "Add the prop wording" ticked: it asks the AI for one whole object on a plain
   background, seen from the side, which is what the 3D step needs.
5. Pick a **Picture AI**, how many **Pictures**, and tick **Then make a 3D model**.
6. Press **Start**. Prop Maker starts ComfyUI by itself (in a small minimized window; the
   first start takes a minute). Watch the **Jobs** list on the right; double-click a job to
   see its log.
   Optional: click one of the three **Reference pictures** squares (or drag a picture onto
   it) to guide the look. This uses FLUX.2 klein whatever the Picture AI box says.
7. Pictures appear in the **gallery** at the bottom, then the 3D model (marked "3D").
   The 3D model is made from the newest picture. To use a different one, double-click it,
   press **Use this picture for 3D**, then **Start** on the "Picture -> 3D" tab.
8. **When you're done, close ComfyUI** (its minimized window in the taskbar). Left
   running, it keeps a lot of memory busy.

Your files are in `generated\<name>\`: the pictures (`.png`), the model
(`<name>_3d.glb`) and a notes file.

## Reference pictures and 3 views

The three squares on the **Type a prompt** tab are for pictures you **already have**: a
photo, a drawing, or a picture from the gallery (open it big and press **Use as reference
picture**). When you press **Start**, FLUX.2 klein draws **new** pictures that copy their
shape, materials and details. The squares are not re-rolls: they stay the same for every
picture. The **Pictures** number is how many tries you get, each with a new random seed.

- 1 picture: the AI follows it closely.
- 2 or 3 pictures: they should all show the **same** prop (for example its front, side
  and back). Different props in the squares get blended into one.

**Make 3 views (front, side, back)** fills the squares for you from what you typed. It
queues 3 jobs (about 2 to 3 minutes in all): a front picture of the prop (guided by any
pictures already in the squares), then FLUX.2 klein is asked to show that same prop from
the side, and from the back, using the front picture as its reference. The pictures go to
`generated\<name>_views\` and into the squares. Then press **Start** for the final
pictures, or double-click one of the views in the gallery to use it for 3D directly.
If the front picture fails, the side and back jobs are cancelled.

The 3D step always uses **one** picture. The views help the picture AI keep the prop the
same all the way round, and let you check its back before spending 10 minutes on 3D.
Press **What do these do?** under the squares for this explanation in the program.

## Prop Review (in your web browser)

Press **Review 3D models (web page)**. Prop Review is a web page because the 3D viewer that
spins the models round needs a web browser. Prop Maker starts a tiny web server on your PC
only (`http://localhost:8766/`, `prop_maker\review_models.ps1`, in a hidden window) and opens
the page. It lists every folder in `generated\` that has a 3D model:

- spin the model with the mouse (Spin, Reset view and Light buttons in the corner),
- see all its pictures; the one the 3D model was made from is tagged,
- **Keep / Maybe / Reject** (keys K, M, R; arrow keys move to the next model),
- click a picture and press **Best picture** to star it, and write a note.

Your picks are saved to `generated\review_picks.json` and a readable `review_picks.txt`.
The page loads Google's free 3D viewer (`<model-viewer>`, Apache 2.0) from unpkg.com, so
it needs an internet connection; nothing else leaves your PC. Press **Stop** on the page, or
close Prop Maker, to stop the little server.

## Tips for good 3D models

- One object, whole, centered, on a plain background, nothing touching it.
- Seen from the side at eye level. The 3D AI copies the picture's camera tilt, so a
  picture from above gives a leaning model.
- The model is a rough draft: about 100,000 triangles with a 2048-pixel color picture.
  For a game you'll usually want to reduce the triangles in Blender.
- If Pixal3D gives a poor result, tick **Use TRELLIS.2 for 3D** and try again.

## Licenses

**Prop Maker's own code:** [MIT](LICENSE).

**The AI models have their own licenses.** You download them yourself, and their terms
apply to you. Read each one before you sell anything you make. In short (checked
November 2026):

- **FLUX.2 klein 4B** (Black Forest Labs): Apache 2.0, commercial use allowed.
- **Krea-2 Turbo** (Krea): Krea 2 Community License: free only while your business earns
  **under $1 million a year**; above that you need a paid license (krea.ai/krea-2-licensing).
- **Z-Image and Z-Image Turbo** (Tongyi-MAI): Apache 2.0, commercial use allowed.
- **Pixal3D** (TencentARC): MIT. **TRELLIS.2** (Microsoft): MIT.
- **MoGe** (Microsoft): MIT. **BiRefNet**: MIT.
- **DINOv3** picture reader (Meta): DINOv3 License, commercial use allowed, royalty-free,
  with Meta's acceptable-use rules.

Pictures and models you make are yours to use under those terms. Don't ask the AI to copy
an existing game, film, artist or character.

## Using the scripts directly (optional)

Prop Maker only runs two scripts, which you can also run yourself from PowerShell in the
Prop Maker folder:

```
powershell -NoProfile -ExecutionPolicy Bypass -File .\generate_image.ps1 -Model flux2_klein -Name clay_jar -Prompt "a clay water jar" -Count 4
powershell -NoProfile -ExecutionPolicy Bypass -File .\make_3d.ps1 -Name clay_jar -Picture .\generated\clay_jar\clay_jar_123.png
```

`generate_image.ps1` options: `-Width`, `-Height` (multiples of 16), `-Seed`, `-Negative`
(Z-Image only), `-Reference` (a drawing, or up to 3 reference pictures separated by `|`,
FLUX.2 klein only).
`make_3d.ps1` options: `-Trellis2`, `-Triangles` (default 100000), `-TextureSize` (default 2048).
The ComfyUI recipes are in `comfy\` (copied from ComfyUI's official templates).

## Files

```
PropMaker.bat          double-click to start
prop_maker\            the window (prop_maker.ps1), the Blender preview script, and
                       Prop Review (review_models.ps1 + review.html)
generate_image.ps1     makes pictures through ComfyUI
make_3d.ps1            makes a 3D model through ComfyUI
comfy\                 the ComfyUI recipes, and the AMD fix (amd_rocm_fix)
my_props.txt           your list for the "From my list" tab
generated\             your pictures and models (made on first use)
```

## Troubleshooting

- **Yellow bar or "Missing model file(s)"**: click the bar; download the files it lists
  (step 3) into the folders it shows, then close and reopen Prop Maker.
- **Prop Review says it didn't start**: another program is using port 8766. Close it, or
  start the review yourself on another port:
  `powershell -NoProfile -ExecutionPolicy Bypass -File .\prop_maker\review_models.ps1 -Port 8767`
- **Prop Review shows no 3D model**: the page needs the internet to load its 3D viewer.
- **A job says "failed"**: double-click it to read its log. Also look at ComfyUI's window
  (in the taskbar) for a red error.
- **3D models with scrambled colors or holes on an AMD RX 9000 card**: the AMD fix isn't
  loaded; check step 2 and restart ComfyUI.
- **Everything is very slow and the graphics card is quiet**: the card's memory is full and
  Windows is spilling into normal memory. Close other programs that use the card, and close
  and restart ComfyUI.
- **You already run ComfyUI yourself**: that's fine. If it listens at
  `http://127.0.0.1:8188` (the normal address), Prop Maker uses it and doesn't start another.
