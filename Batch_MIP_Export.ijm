// Batch_MIP_Export.ijm
// Batch Maximum Intensity Projection (MIP) export for Airyscan z-stacks.
// Input : a folder with images + the z-range CSV from Pick_Z_Ranges.ijm
//         (columns: filename,zStart,zEnd,nSlices)
// Output: for each image, one RGB TIFF per channel + one merged RGB TIFF with a scale bar.
//         The output goes into a subfolder, with a processing log and a settings file.
//
// Order of operations: MIP on raw data FIRST, then LUT / Invert LUT, then RGB conversion.
// (If you invert the pixel values before the MIP, the MIP shows the background.)

#@ File (label="Input folder (images + z-range CSV)", style="directory") inputDir
#@ File (label="Z-range CSV file", style="extensions:csv") csvFile
#@ File (label="Display range CSV (optional)", style="extensions:csv", required=false) rangesFile
#@ String (label="Output subfolder name", value="MIP_output") outName

inputDir = inputDir + File.separator;
csvPath = "" + csvFile;
if (!File.exists(csvPath)) {
	exit("Z-range CSV not found:\n" + csvPath +
		"\n \nFiji remembers the last file in each field.\nSelect the z-range CSV for this image folder:\n" + inputDir);
}
outDir = inputDir + outName + File.separator;
File.makeDirectory(outDir);

// ---------------------------------------------------------------
// 1. Read the CSV
// ---------------------------------------------------------------
lines = split(File.openAsString(csvPath), "\n");
names = newArray(0);
zS = newArray(0);
zE = newArray(0);
for (i = 1; i < lines.length; i++) {
	ln = strip(lines[i]);
	if (lengthOf(ln) == 0) continue;
	p = split(ln, ",");
	if (p.length < 3) continue;
	// Note: ImageJ cannot pass a user-function result directly into Array.concat,
	// so put each value in a variable first.
	fName = strip(p[0]);
	sTxt = strip(p[1]);
	eTxt = strip(p[2]);
	sNum = parseInt(sTxt);
	eNum = parseInt(eTxt);
	names = Array.concat(names, fName);
	zS = Array.concat(zS, sNum);
	zE = Array.concat(zE, eNum);
}
if (names.length == 0) exit("The CSV has no data rows:\n" + csvPath);

// ---------------------------------------------------------------
// 2. Open the first image to get the channel count and default display ranges
// ---------------------------------------------------------------
setBatchMode(true);
first = -1;
for (i = 0; i < names.length; i++) {
	if (File.exists(inputDir + names[i])) { first = i; break; }
}
if (first < 0) exit("None of the files in the CSV are in the input folder.");

openBF(inputDir + names[first]);
id = getImageID();
getDimensions(w, h, nC, nZ, nT);
mip = makeMip(id, zS[first], zE[first]);
defMin = newArray(nC);
defMax = newArray(nC);
for (c = 1; c <= nC; c++) {
	selectImage(mip);
	if (nC > 1) Stack.setChannel(c);
	run("Enhance Contrast", "saturated=0.35");
	getMinAndMax(a, b);
	defMin[c - 1] = round(a);
	defMax[c - 1] = round(b);
}
selectImage(mip); close();
selectImage(id); close();
setBatchMode(false);
rangeSource = "first image (" + names[first] + ")";

// Display range CSV from Find_Display_Ranges.ijm:
//   1. the file you selected with Browse, or
//   2. if you selected none: display_ranges.csv in the folder of the z-range CSV.
rangesPath = "" + rangesFile;
if (rangesPath == "" || rangesPath == "null" || rangesPath == "0") {
	rangesPath = File.getParent(csvPath) + File.separator + "display_ranges.csv";
} else if (!File.exists(rangesPath)) {
	exit("Display range CSV not found:\n" + rangesPath);
}
rangesName = File.getName(rangesPath);
if (File.exists(rangesPath)) {
	// Layout: row,filename,C1min,C1max,C2min,C2max,...  -> use the row that starts with "suggested"
	rl = split(File.openAsString(rangesPath), "\n");
	found = false;
	for (i = 1; i < rl.length; i++) {
		rLine = strip(rl[i]);
		if (!startsWith(rLine, "suggested")) continue;
		rp = split(rLine, ",");
		if (rp.length == 2 + 2 * nC) {
			for (c = 0; c < nC; c++) {
				minTxt = strip(rp[2 + 2 * c]);
				maxTxt = strip(rp[3 + 2 * c]);
				defMin[c] = round(parseFloat(minTxt));
				defMax[c] = round(parseFloat(maxTxt));
			}
			found = true;
			methodTxt = strip(rp[1]);
			rangeSource = rangesName + " (" + methodTxt + ")";
		}
	}
	if (!found) {
		print(rangesName + " found, but it has no 'suggested' row for " + nC + " channels. Using the first image.");
	}
}

// ---------------------------------------------------------------
// 3. Settings dialog
// ---------------------------------------------------------------
colours = newArray("Grays", "Red", "Green", "Blue", "Cyan", "Magenta", "Yellow");
defCol = newArray("Green", "Magenta", "Cyan", "Grays", "Red", "Blue", "Yellow");

Dialog.create("Batch MIP export: settings");
Dialog.addMessage("Images in CSV: " + names.length + "    Channels: " + nC +
	"\nDefault display ranges come from: " + rangeSource);
for (c = 1; c <= nC; c++) {
	Dialog.addMessage("---------- Channel " + c + " ----------");
	Dialog.addChoice("C" + c + " colour", colours, defCol[(c - 1) % defCol.length]);
	Dialog.addCheckbox("C" + c + " invert (inverted grey export)", false);
	Dialog.addToSameRow();
	Dialog.addCheckbox("C" + c + " include in merge", true);
	Dialog.addNumber("C" + c + " display min", defMin[c - 1], 0, 8, "");
	Dialog.addToSameRow();
	Dialog.addNumber("max", defMax[c - 1], 0, 8, "");
}
Dialog.addMessage("---------- Display range ----------");
Dialog.addCheckbox("Auto contrast for each image (ignores min/max above; intensities NOT comparable)", false);
Dialog.addMessage("---------- Single-channel exports ----------");
Dialog.addChoice("LUT for channels that are not inverted", newArray("Channel colour", "Grays"), "Channel colour");
Dialog.addMessage("---------- Merged image ----------");
Dialog.addChoice("Merge background", newArray("White (inverted merge)", "Black"), "White (inverted merge)");
Dialog.addMessage("White merge: inverted channels show as black/grey, other channels show in their colour.\n" +
	"Strong colours (Magenta, Green, Blue, Red) show best on white. Yellow and Cyan are weak.");
Dialog.addMessage("---------- Scale bar (merged image only) ----------");
Dialog.addNumber("Scale bar length", 5, 1, 6, "µm (calibrated units)");
Dialog.addNumber("Scale bar thickness", 8, 0, 6, "pixels");
Dialog.addNumber("Font size", 24, 0, 6, "pixels");
Dialog.addChoice("Scale bar colour", newArray("Auto (contrast to background)", "White", "Black", "Light Gray", "Gray", "Yellow"), "Auto (contrast to background)");
Dialog.addChoice("Location", newArray("Lower Right", "Lower Left", "Upper Right", "Upper Left"), "Lower Right");
Dialog.addCheckbox("Hide scale bar text", false);
Dialog.addMessage("---------- AVI z-stack movies (single channels, no merge) ----------");
Dialog.addCheckbox("Export AVI z-stack movie for each channel", false);
Dialog.addChoice("Z-slices in movie", newArray("Z-range from CSV", "All slices"), "Z-range from CSV");
Dialog.addNumber("Frame rate", 7, 0, 6, "frames per second");
Dialog.addChoice("AVI compression", newArray("JPEG", "PNG", "None"), "JPEG");
Dialog.show();

chCol = newArray(nC);
chInv = newArray(nC);
chMerge = newArray(nC);
chMin = newArray(nC);
chMax = newArray(nC);
for (c = 0; c < nC; c++) {
	chCol[c] = Dialog.getChoice();
	chInv[c] = Dialog.getCheckbox();
	chMerge[c] = Dialog.getCheckbox();
	chMin[c] = Dialog.getNumber();
	chMax[c] = Dialog.getNumber();
}
autoEach = Dialog.getCheckbox();
singleLut = Dialog.getChoice();
mergeBg = Dialog.getChoice();
sbLen = Dialog.getNumber();
sbThick = Dialog.getNumber();
sbFont = Dialog.getNumber();
sbColour = Dialog.getChoice();
sbLoc = Dialog.getChoice();
sbHide = Dialog.getCheckbox();
doAvi = Dialog.getCheckbox();
aviZ = Dialog.getChoice();
aviFps = Dialog.getNumber();
aviComp = Dialog.getChoice();
aviAll = startsWith(aviZ, "All");
aviDir = outDir;  // same folder as the MIP TIFFs

whiteMerge = startsWith(mergeBg, "White");
if (startsWith(sbColour, "Auto")) {
	if (whiteMerge) sbColour = "Black";
	else sbColour = "White";
}

nMerge = 0;
for (c = 0; c < nC; c++) if (chMerge[c]) nMerge++;

sbOpts = "width=" + sbLen + " height=" + sbLen + " thickness=" + sbThick + " font=" + sbFont +
	" color=[" + sbColour + "] background=None location=[" + sbLoc + "] horizontal bold";
if (sbHide) sbOpts = sbOpts + " hide";

// ---------------------------------------------------------------
// 4. Save the settings (for your methods / records)
// ---------------------------------------------------------------
s = "Batch_MIP_Export settings\n";
s = s + "Date: " + timeStamp() + "\n";
s = s + "Input folder: " + inputDir + "\nCSV: " + csvPath + "\n";
s = s + "Projection: Max Intensity, z-range per image from CSV\n";
s = s + "Auto contrast per image: " + boolText(autoEach) + "\n";
s = s + "LUT for non-inverted single channels: " + singleLut + "\n";
if (doAvi) s = s + "AVI movies: yes, " + aviZ + ", " + aviFps + " fps, compression " + aviComp + "\n";
else s = s + "AVI movies: no\n";
s = s + "Merge background: " + mergeBg + "\n";
s = s + "Default display ranges from: " + rangeSource + "\n";
if (File.exists(rangesPath)) s = s + "Display range CSV: " + rangesPath + "\n";
for (c = 0; c < nC; c++) {
	s = s + "C" + (c + 1) + ": colour=" + chCol[c] + ", inverted=" + boolText(chInv[c]) +
		", in merge=" + boolText(chMerge[c]) + ", min=" + chMin[c] + ", max=" + chMax[c] + "\n";
}
s = s + "Scale bar: " + sbOpts + "\n";
File.saveString(s, outDir + "settings.txt");

logPath = outDir + "processing_log.csv";
if (File.exists(logPath)) dummy = File.delete(logPath);
hdr = "filename,zStart,zEnd,nSlices";
for (c = 1; c <= nC; c++) hdr = hdr + ",C" + c + "min,C" + c + "max";
File.append(hdr, logPath);

// ---------------------------------------------------------------
// 5. Main loop
// ---------------------------------------------------------------
setBatchMode(true);
print("\\Clear");
print("Batch MIP export: " + names.length + " images");
nDone = 0;
nSkip = 0;

for (i = 0; i < names.length; i++) {
	name = names[i];
	path = inputDir + name;
	showProgress(i, names.length);
	showStatus("MIP export " + (i + 1) + "/" + names.length + ": " + name);

	if (!File.exists(path)) {
		print("Skipped (file not found): " + name);
		nSkip++;
		continue;
	}

	openBF(path);
	id = getImageID();
	getDimensions(w, h, cHere, nZ, nT);

	if (cHere != nC) {
		print("Skipped (" + cHere + " channels, expected " + nC + "): " + name);
		close();
		nSkip++;
		continue;
	}

	zStart = zS[i];
	zEnd = zE[i];
	if (isNaN(zStart) || isNaN(zEnd) || zStart < 1 || zEnd > nZ || zStart > zEnd) {
		print("Skipped (z-range " + zStart + "-" + zEnd + " is not valid, stack has " + nZ + " slices): " + name);
		close();
		nSkip++;
		continue;
	}

	// --- MIP on the raw data ---
	mip = makeMip(id, zStart, zEnd);
	selectImage(mip);
	if (nC > 1 && !is("composite")) run("Make Composite");
	getPixelSize(unit, pw, ph);
	if (unit == "pixel" || unit == "pixels") print("  Warning: no pixel calibration in " + name + ". The scale bar is in pixels.");

	base = replace(name, "\\.[^.]*$", "");

	// --- Display range for each channel ---
	mins = newArray(nC);
	maxs = newArray(nC);
	for (c = 1; c <= nC; c++) {
		if (autoEach) {
			selectImage(mip);
			if (nC > 1) Stack.setChannel(c);
			run("Enhance Contrast", "saturated=0.35");
			getMinAndMax(a, b);
			mins[c - 1] = a;
			maxs[c - 1] = b;
		} else {
			mins[c - 1] = chMin[c - 1];
			maxs[c - 1] = chMax[c - 1];
		}
	}

	// --- AVI z-stack movies, one per channel (no merge) ---
	// Same LUT, inversion and display range as the single-channel MIP exports.
	if (doAvi) {
		if (aviAll) { aS = 1; aE = nZ; }
		else { aS = zStart; aE = zEnd; }
		for (c = 1; c <= nC; c++) {
			selectImage(id);
			if (nC > 1) run("Duplicate...", "title=avi_C" + c + " duplicate channels=" + c + " slices=" + aS + "-" + aE);
			else run("Duplicate...", "title=avi_C" + c + " duplicate range=" + aS + "-" + aE);
			aviId = getImageID();
			if (chInv[c - 1]) {
				run("Grays");
				setMinAndMax(mins[c - 1], maxs[c - 1]);
				run("Invert LUT");
				tag = "invgrey";
			} else if (singleLut == "Grays") {
				run("Grays");
				setMinAndMax(mins[c - 1], maxs[c - 1]);
				tag = "grey";
			} else {
				run(chCol[c - 1]);
				setMinAndMax(mins[c - 1], maxs[c - 1]);
				tag = toLowerCase(chCol[c - 1]);
			}
			run("RGB Color");
			run("AVI... ", "compression=" + aviComp + " frame=" + aviFps + " save=[" + aviDir + base + "_C" + c + "_" + tag + ".avi]");  // same name as the MIP TIFF, so they sort together
			close();
			if (isOpen(aviId)) { selectImage(aviId); close(); }
		}
	}

	// The raw stack is not needed after this point
	selectImage(id);
	close();

	// --- Single-channel exports ---
	for (c = 1; c <= nC; c++) {
		selectImage(mip);
		if (nC > 1) run("Duplicate...", "title=single_C" + c + " duplicate channels=" + c);
		else run("Duplicate...", "title=single_C1");
		singleId = getImageID();

		if (chInv[c - 1]) {
			run("Grays");
			setMinAndMax(mins[c - 1], maxs[c - 1]);
			run("Invert LUT");
			tag = "invgrey";
		} else if (singleLut == "Grays") {
			run("Grays");
			setMinAndMax(mins[c - 1], maxs[c - 1]);
			tag = "grey";
		} else {
			run(chCol[c - 1]);
			setMinAndMax(mins[c - 1], maxs[c - 1]);
			tag = toLowerCase(chCol[c - 1]);
		}
		run("RGB Color");
		setVoxelSize(pw, ph, 1, unit);
		saveAs("Tiff", outDir + base + "_C" + c + "_" + tag + ".tif");
		close();
		if (isOpen(singleId)) { selectImage(singleId); close(); }
	}

	// --- Merged export, white background (inverted merge) ---
	if (nC > 1 && nMerge > 0 && whiteMerge) {
		mergeId = makeWhiteMerge(mip, nC, mins, maxs, chCol, chInv, chMerge);
		selectImage(mergeId);
		setVoxelSize(pw, ph, 1, unit);
		run("Scale Bar...", sbOpts);
		saveAs("Tiff", outDir + base + "_merge.tif");
		close();
		if (isOpen(mergeId)) { selectImage(mergeId); close(); }
	}

	// --- Merged export, black background (normal additive merge) ---
	if (nC > 1 && nMerge > 0 && !whiteMerge) {
		selectImage(mip);
		active = "";
		for (c = 1; c <= nC; c++) {
			Stack.setChannel(c);
			run(chCol[c - 1]);
			setMinAndMax(mins[c - 1], maxs[c - 1]);
			if (chMerge[c - 1]) active = active + "1";
			else active = active + "0";
		}
		Stack.setDisplayMode("composite");
		Stack.setActiveChannels(active);
		run("RGB Color");
		mergeId = getImageID();
		setVoxelSize(pw, ph, 1, unit);
		run("Scale Bar...", sbOpts);
		saveAs("Tiff", outDir + base + "_merge.tif");
		close();
		if (isOpen(mergeId)) { selectImage(mergeId); close(); }
	}

	if (isOpen(mip)) { selectImage(mip); close(); }

	// --- Log ---
	ln = name + "," + zStart + "," + zEnd + "," + nZ;
	for (c = 0; c < nC; c++) ln = ln + "," + d2s(mins[c], 2) + "," + d2s(maxs[c], 2);
	File.append(ln, logPath);
	print("Done: " + name + "  (z " + zStart + "-" + zEnd + ")");
	nDone++;
}

setBatchMode(false);
showProgress(1);
print("Finished. Done: " + nDone + ", skipped: " + nSkip);
print("Output: " + outDir);
showMessage("Batch MIP export", "Finished.\nDone: " + nDone + "\nSkipped: " + nSkip + "\n \nOutput:\n" + outDir);

// ---------------------------------------------------------------
// Functions
// ---------------------------------------------------------------
function openBF(path) {
	run("Bio-Formats Importer", "open=[" + path + "] autoscale color_mode=Composite view=Hyperstack stack_order=XYCZT");
}

function makeMip(id, s, e) {
	selectImage(id);
	run("Z Project...", "start=" + s + " stop=" + e + " projection=[Max Intensity]");
	return getImageID();
}

// White-background merge.
// Each channel is scaled to 0..1 with its display range (n).
// On a white background, a channel takes away the light that its colour does not have:
//   factor_k = 1 - n * (1 - colour_k / 255)    for k = R, G, B
// The factors of all merge channels are multiplied (like inks on paper).
// Inverted channels (and Grays) use colour black, so their signal shows as black/grey.
function makeWhiteMerge(mip, nC, mins, maxs, cols, inv, inMerge) {
	selectImage(mip);
	w = getWidth();
	h = getHeight();
	accTitles = newArray("wm_accR", "wm_accG", "wm_accB");
	for (k = 0; k < 3; k++) {
		newImage(accTitles[k], "32-bit black", w, h, 1);
		run("Set...", "value=1");
	}
	for (c = 1; c <= nC; c++) {
		if (!inMerge[c - 1]) continue;
		selectImage(mip);
		if (nC > 1) run("Duplicate...", "title=wm_n duplicate channels=" + c);
		else run("Duplicate...", "title=wm_n");
		run("32-bit");
		range = maxs[c - 1] - mins[c - 1];
		if (range <= 0) range = 1;
		run("Subtract...", "value=" + mins[c - 1]);
		run("Divide...", "value=" + range);
		run("Min...", "value=0");
		run("Max...", "value=1");
		rgb = colourRGB(cols[c - 1], inv[c - 1]);
		for (k = 0; k < 3; k++) {
			a = 1 - rgb[k] / 255;
			if (a == 0) continue;
			selectImage("wm_n");
			run("Duplicate...", "title=wm_f");
			run("Multiply...", "value=" + a);
			run("Multiply...", "value=-1");
			run("Add...", "value=1");
			imageCalculator("Multiply 32-bit", accTitles[k], "wm_f");
			selectImage("wm_f");
			close();
		}
		selectImage("wm_n");
		close();
	}
	outTitles = newArray("wm_R", "wm_G", "wm_B");
	for (k = 0; k < 3; k++) {
		selectImage(accTitles[k]);
		run("Multiply...", "value=255");
		setMinAndMax(0, 255);
		run("8-bit");
		rename(outTitles[k]);
	}
	run("Merge Channels...", "c1=wm_R c2=wm_G c3=wm_B");
	rename("wm_merge");
	return getImageID();
}

// RGB colour (0..255) of a channel in the white merge
function colourRGB(col, inverted) {
	if (inverted) return newArray(0, 0, 0);
	if (col == "Red") return newArray(255, 0, 0);
	if (col == "Green") return newArray(0, 255, 0);
	if (col == "Blue") return newArray(0, 0, 255);
	if (col == "Cyan") return newArray(0, 255, 255);
	if (col == "Magenta") return newArray(255, 0, 255);
	if (col == "Yellow") return newArray(255, 255, 0);
	return newArray(0, 0, 0); // Grays -> black on white
}

function strip(str) {
	return replace(str, "^\\s+|\\s+$", "");
}

function boolText(b) {
	if (b) return "yes";
	return "no";
}

function timeStamp() {
	getDateAndTime(yr, mo, dw, dd, hh, mi, ss, ms);
	return "" + yr + "-" + IJ.pad(mo + 1, 2) + "-" + IJ.pad(dd, 2) + " " + IJ.pad(hh, 2) + ":" + IJ.pad(mi, 2);
}
