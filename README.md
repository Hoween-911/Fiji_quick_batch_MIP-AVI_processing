# Fiji quick batch MIP + AVI processing

Three Fiji (ImageJ) macros to batch process 3D z-stacks (for example, Airyscan `.czi` files).

For each image, the macros make:

- a **Maximum Intensity Projection (MIP)** of a z-range that you select for that image
- one **RGB TIFF for each channel** (you can show selected channels as **inverted grey**)
- one **merged RGB TIFF** with a **scale bar** (white or black background)
- optional: one **AVI z-stack movie for each channel**

All images in a batch use the **same display range** for each channel, so you can compare them.

---

## Quick start

### Before you start

- Install [Fiji](https://fiji.sc/). Bio-Formats is included in Fiji.
- Download the three macros from this repo:
  - `Pick_Z_Ranges.ijm`
  - `Find_Display_Ranges.ijm`
  - `Batch_MIP_Export.ijm`
- Put all the images for one batch in **one folder**.
- All images in one batch must have the **same number of channels** and the **same channel order**.

**To run a macro:** drag the `.ijm` file into the Fiji window, then click **Run** in the Script Editor.

### Step 1: Select a z-range for each image (`Pick_Z_Ranges.ijm`)

1. Run `Pick_Z_Ranges.ijm`.
2. Select the image folder. Keep the file extension (`.czi`) and the CSV name (`z_ranges.csv`).
3. For each image:
   - Use the **z slider** to go to the **first** slice to include. Click **OK**.
   - Go to the **last** slice to include. Click **OK**.
   - Look at the MIP preview. Click **Save** (or **Redo**, **Skip**, **Stop**).
4. Result: `z_ranges.csv` in the image folder.

### Step 2: Find the display range for each channel (`Find_Display_Ranges.ijm`)

This step is optional, but recommended.

1. Run `Find_Display_Ranges.ijm`.
2. Select the image folder and `z_ranges.csv`.
3. Select a mode:
   - **Manual** (recommended): you set min/max on a few images (for example, 3). The macro uses the **mean** of your values.
   - **Automatic**: the macro measures all images and suggests values.
4. In manual mode, for each image:
   - Use the **c** slider to go to each channel.
   - Set min/max with the **Brightness/Contrast** window.
   - **Do not click Apply.**
   - Click **OK**.
5. Result: `display_ranges.csv` in the folder of `z_ranges.csv`.

### Step 3: Export the MIPs, merges and movies (`Batch_MIP_Export.ijm`)

1. Run `Batch_MIP_Export.ijm`.
2. Select:
   - the image folder
   - `z_ranges.csv`
   - `display_ranges.csv` (optional; if you leave it empty, the macro looks for `display_ranges.csv` next to `z_ranges.csv`)
3. In the settings pop-up, set:
   - the colour of each channel
   - the channels to **invert** (inverted grey)
   - the channels to include in the **merge**
   - the display min/max (the defaults come from `display_ranges.csv`)
   - the merge background (white or black)
   - the scale bar length and thickness
   - AVI movies (on/off)
4. Click **OK**. The macro processes all images.
5. Result: a `MIP_output` subfolder in the image folder.

### Step 4: Check the output

- Open 2–3 output images and check them.
- If the images are too dark or too bright, change the min/max values and run Step 3 again.

---

## Workflow

```
Image folder (.czi)
   │
   ├─► Pick_Z_Ranges.ijm ────────► z_ranges.csv
   │                                  │
   ├─► Find_Display_Ranges.ijm ◄──────┤
   │        │                         │
   │        ▼                         │
   │   display_ranges.csv             │
   │        │                         │
   └─► Batch_MIP_Export.ijm ◄─────────┘
            │
            ▼
       MIP_output/
```

## Output files

For each image (example name `Cell01.czi`), with C2 inverted:

```
MIP_output/
├── Cell01_C1_green.avi       ← AVI z-stack movie (optional)
├── Cell01_C1_green.tif       ← MIP, channel 1
├── Cell01_C2_invgrey.avi
├── Cell01_C2_invgrey.tif     ← MIP, channel 2, inverted grey
├── Cell01_C3_magenta.avi
├── Cell01_C3_magenta.tif
├── Cell01_merge.tif          ← merged MIP with scale bar
├── processing_log.csv        ← z-range and display range used for each image
└── settings.txt              ← all settings of this batch (for your methods)
```

The AVI and the TIFF of each channel have the same name, so they sort together.

---

## How each macro works

### 1. `Pick_Z_Ranges.ijm`

**Purpose:** record a start slice and an end slice for each image. Each image can have a different z-range.

**Dialog fields**

| Field | Default | What it does |
|---|---|---|
| Input folder | – | The folder with your images. |
| File extension | `.czi` | Only files with this extension are used. |
| CSV file name | `z_ranges.csv` | The CSV is saved in the input folder. |
| Show MIP preview | on | Shows a MIP of the selected range, so you can check it. |

**Steps**

1. The macro reads the CSV, if it exists. It **skips the images that are already in the CSV**. You can stop and continue later.
2. It opens each image as a **virtual stack** (fast, low memory).
3. You go to the first slice and click OK. The macro reads the current z position.
4. You go to the last slice and click OK. If the first slice is higher than the last slice, the macro swaps them.
5. It shows a MIP preview of the range.
6. In the confirm dialog, you can type new numbers, then select **Save**, **Redo**, **Skip** or **Stop**.
7. **Save** adds one line to the CSV immediately.

**Output: `z_ranges.csv`**

```
filename,zStart,zEnd,nSlices
Cell01.czi,32,83,108
Cell02.czi,26,78,95
```

You can edit this file by hand. To select a range again, delete its line and run the macro again.

---

### 2. `Find_Display_Ranges.ijm`

**Purpose:** find one display range (min/max) for each channel, for the full batch.

**Dialog fields**

| Field | Default | What it does |
|---|---|---|
| Input folder | – | The folder with your images. |
| Z-range CSV file | – | The `z_ranges.csv` from step 1. |
| Output file name | `display_ranges.csv` | Saved in the folder of the z-range CSV. Use a different name to keep more than one file (for example `display_ranges_manual.csv`). |
| Mode | Manual | Manual or Automatic (see below). |
| Number of images to set by hand | 3 | Manual mode only. |
| Which images | Spread evenly | Manual mode only: spread evenly through the list, random, or the first images. |
| Low / high percentile | 0.1 / 99.9 | Automatic mode only. |
| Combine images with | Median | Automatic mode only: median, mean or extremes. |
| Ignore zero pixels | on | Automatic mode only. Stops black padding at the image edges from changing the min. |

**Both modes use the MIP of each image**, with the z-range from `z_ranges.csv`. This is the same image that the batch macro exports.

**Manual mode**

1. The macro selects the images (for example, 3 images spread through the list).
2. For each image, it opens the MIP, the **Brightness/Contrast** window and the **Channels Tool**.
3. You set min/max for each channel, then click OK.
4. The macro reads the display range of each channel.
5. **Suggested value = the mean of your values**, for each channel.

**Automatic mode**

1. For each image and each channel, the macro reads the histogram of the MIP.
2. **low** = the value at the low percentile (default 0.1%). **high** = the value at the high percentile (default 99.9%).
3. It combines the values of all images:
   - **Median:** a typical image looks good. A few bright images can saturate.
   - **Mean:** gives values between median and extremes.
   - **Extremes:** the lowest low and the highest high. No image saturates, but dim images look darker.

**Output: `display_ranges.csv`** (one file)

```
row,filename,C1min,C1max,C2min,C2max,C3min,C3max
suggested,mean of manual (n=3),210,5400,180,9800,150,3100
image,Cell01.czi,200,5200,170,9500,140,3000
image,Cell05.czi,220,5800,190,10200,160,3300
image,Cell09.czi,210,5200,180,9700,150,3000
```

- **`suggested` row:** the values that `Batch_MIP_Export.ijm` uses. The `filename` column shows the method.
- **`image` rows:** the values for each image. Use them to find outlier images.
- You can edit the `suggested` row by hand. Keep 2 columns for each channel.

---

### 3. `Batch_MIP_Export.ijm`

**Purpose:** export the MIPs, the merge and the movies for all images in `z_ranges.csv`.

**First dialog**

| Field | What it does |
|---|---|
| Input folder | The folder with your images. |
| Z-range CSV file | The `z_ranges.csv` from step 1. |
| Display range CSV (optional) | The file from step 2. If empty, the macro looks for `display_ranges.csv` next to `z_ranges.csv`. If there is no file, it uses the auto contrast of the first image. |
| Output subfolder name | Default `MIP_output`. Made in the input folder. |

**Settings pop-up**

The pop-up has one block for each channel. The number of blocks comes from the first image.

| Setting | What it does |
|---|---|
| Colour | The LUT of the channel: Grays, Red, Green, Blue, Cyan, Magenta or Yellow. |
| Invert | Exports this channel as **inverted grey** (dark signal on white). |
| Include in merge | Adds this channel to the merged image. |
| Display min / max | The display range. The same values are used for all images. The first line of the pop-up shows the source of the default values. |
| Auto contrast for each image | Ignores min/max and uses auto contrast on each image. **The intensities are then not comparable between images.** |
| LUT for channels that are not inverted | Channel colour or grey, for the single-channel exports. |
| Merge background | **White** (inverted merge) or **Black** (normal merge). |
| Scale bar | Length (µm), thickness (pixels), font size, colour, location, hide text. **Only on the merged image.** Colour "Auto" gives black on white and white on black. |
| AVI movies | On/off, z-slices (z-range from CSV or all slices), frame rate, compression (JPEG, PNG, None). |

**Steps for each image**

1. Open the image with Bio-Formats.
2. Check the image. The macro **skips** an image, and writes the reason in the Log window, in these cases:
   - the file is not in the folder
   - the image has a different number of channels
   - the z-range is not valid
3. Make the **MIP from the raw data**, with the z-range from the CSV.
4. Set the display range of each channel.
5. **AVI movies (optional):** for each channel, duplicate the z-slices, apply the LUT / inversion and the display range, convert to RGB, and save as AVI.
6. **Single-channel MIPs:** for each channel, apply the LUT / inversion and the display range, convert to RGB, and save as TIFF.
7. **Merged MIP:** make the merge (white or black background), add the scale bar, and save as TIFF.
8. Write one line in `processing_log.csv`.

**Why the MIP comes before the inversion**

A MIP keeps the **brightest** pixel in each z-column. If you invert the pixel values first, the brightest pixels are the background, so the MIP shows the background. The macro makes the MIP from the raw data first. Then it applies an **inverted LUT**, which changes only the display. The RGB conversion then saves the display into the file.

**How the white merge works**

A normal merge adds light on black. On white, the macro takes light away, like inks on paper:

1. Each channel is scaled to 0–1 with its display range (`n`).
2. For each RGB component `k`: `factor_k = 1 − n × (1 − colour_k / 255)`.
3. The factors of all merge channels are multiplied.
4. Result:
   - no signal = white
   - **inverted channels (and Grays) = black/grey**
   - other channels = their colour
   - overlap = a darker mix of the colours

Strong colours (Magenta, Green, Blue, Red) show best on white. Yellow and Cyan are weak on white.

**Other outputs**

- `settings.txt`: date, folders, CSV files, all channel settings, scale bar and AVI settings. Use it for your methods section.
- `processing_log.csv`: for each image, the z-range, the number of slices, and the min/max of each channel.

---

## Tips

- **Fiji remembers the last value of each dialog field.** Before each run, check that the folders and CSV files are correct for this batch.
- **Test first.** Run the full workflow on 2–3 images before you run a large batch.
- **Different channel counts:** put 2-channel and 4-channel images in different folders, each with its own `z_ranges.csv`. Run the macros once for each folder.
- **Movie brightness:** the AVI movies use the display range from the MIP. Single slices are dimmer than the MIP, so a movie can look a little darker.
- **Scale bar size:** Airyscan pixels are small. A 5 µm bar can be many pixels long. Change the length and thickness if necessary.

## Troubleshooting

| Problem | Cause and fix |
|---|---|
| "Z-range CSV not found" or "file not found" | Fiji remembered an old path. Select the correct CSV with **Browse**. |
| An image is skipped | Read the reason in the **Log** window (wrong channel count, invalid z-range, or missing file). |
| A Bio-Formats "series" dialog opens | The `.czi` file has more than one series (tiles or positions). The macros do not support this yet. |
| The CSV has wrong columns | A filename has a comma. Rename the file. |
| Default min/max come from "first image" | The macro did not find a usable display range CSV. Check the Log window. |

## Requirements

- Fiji (ImageJ 1.53 or newer recommended)
- Bio-Formats (included in Fiji)
- Tested with 16-bit, 3-channel Airyscan `.czi` z-stacks. Other formats that Bio-Formats can open should also work.
