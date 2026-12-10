// Find_Display_Ranges.ijm
// Find one display range (min/max) per channel for a batch of images.
// The macro uses the MIP of each image, with the z-range from the z-range CSV.
//
// Two modes:
//   Manual    : you set min/max with Brightness/Contrast on a few images.
//               The suggested range = the MEAN of your values.
//   Automatic : the macro measures percentiles of each channel on all images,
//               then combines them (median / mean / extremes).
//
// Output (in the folder of the z-range CSV): one file, default name display_ranges.csv
//   (you can change the name, for example display_ranges_manual.csv)
//   row "suggested" -> the min/max per channel. Batch_MIP_Export.ijm uses this row for its defaults.
//   rows "image"    -> the values for each image that was used.

#@ File (label="Input folder (images)", style="directory") inputDir
#@ File (label="Z-range CSV file", style="extensions:csv") csvFile
#@ String (label="Output file name (saved in the z-range CSV folder)", value="display_ranges.csv") outName
#@ String (label="Mode",choices={"Manual (I set min/max on a few images)", "Automatic (percentiles on all images)"}, style="radioButtonVertical") mode
#@ String (value="---- Manual mode ----", visibility="MESSAGE") msgManual
#@ Integer (label="Number of images to set by hand", value=3, min=1) nManual
#@ String (label="Which images", choices={"Spread evenly through the list", "Random", "First images in the list"}) pickHow
#@ String (value="---- Automatic mode ----", visibility="MESSAGE") msgAuto
#@ Double (label="Low percentile (min)", value=0.1, min=0, max=50, stepSize=0.1) pLow
#@ Double (label="High percentile (max)", value=99.9, min=50, max=100, stepSize=0.01) pHigh
#@ String (label="Combine images with", choices={"Median of images (typical image looks good)", "Mean of images", "Extremes (no image saturates)"}) combine
#@ Boolean (label="Ignore zero pixels (padding / edges)", value=true) ignoreZero

inputDir = inputDir + File.separator;
csvPath = "" + csvFile;
csvDir = File.getParent(csvPath) + File.separator;
manualMode = startsWith(mode, "Manual");

if (!File.exists(csvPath)) {
	exit("Z-range CSV not found:\n" + csvPath +
		"\n \nFiji remembers the last file in each field.\nSelect the z-range CSV for this image folder:\n" + inputDir);
}

// ---- 1. Read the z-range CSV ----
lines = split(File.openAsString(csvPath), "\n");
names = newArray(0);
zS = newArray(0);
zE = newArray(0);
for (i = 1; i < lines.length; i++) {
	ln = strip(lines[i]);
	if (lengthOf(ln) == 0) continue;
	p = split(ln, ",");
	if (p.length < 3) continue;
	fName = strip(p[0]);
	if (!File.exists(inputDir + fName)) {
		print("Not in input folder (ignored): " + fName);
		continue;
	}
	sTxt = strip(p[1]);
	eTxt = strip(p[2]);
	sNum = parseInt(sTxt);
	eNum = parseInt(eTxt);
	names = Array.concat(names, fName);
	zS = Array.concat(zS, sNum);
	zE = Array.concat(zE, eNum);
}
if (names.length == 0) exit("No images from the CSV are in the input folder.");

// ---- 2. Choose which images to use ----
idx = Array.getSequence(names.length);
if (manualMode) {
	n = minOf(nManual, names.length);
	if (startsWith(pickHow, "Spread")) {
		idx = newArray(n);
		for (k = 0; k < n; k++) idx[k] = floor((k + 0.5) * names.length / n);
	} else if (startsWith(pickHow, "Random")) {
		// shuffle, then take the first n (sorted, to keep the list order)
		sh = Array.getSequence(names.length);
		for (k = sh.length - 1; k > 0; k--) {
			r = floor(random * (k + 1));
			t = sh[k]; sh[k] = sh[r]; sh[r] = t;
		}
		idx = Array.trim(sh, n);
		Array.sort(idx);
	} else {
		idx = Array.getSequence(n);
	}
}

print("\\Clear");
if (manualMode) print("Find display ranges (manual): " + idx.length + " of " + names.length + " images");
else print("Find display ranges (automatic): " + names.length + " images, percentiles " + pLow + " / " + pHigh);

// ---- 3. Measure ----
nC = -1;
lowAll = newArray(0);   // stored as image*nC + channel
highAll = newArray(0);
used = newArray(0);

if (!manualMode) setBatchMode(true);

for (q = 0; q < idx.length; q++) {
	i = idx[q];
	name = names[i];
	path = inputDir + name;
	showProgress(q, idx.length);
	showStatus("Image " + (q + 1) + "/" + idx.length + ": " + name);

	run("Bio-Formats Importer", "open=[" + path + "] autoscale color_mode=Composite view=Hyperstack stack_order=XYCZT");
	id = getImageID();
	getDimensions(w, h, cHere, nZ, nT);

	if (nC < 0) nC = cHere;
	if (cHere != nC) {
		print("Skipped (" + cHere + " channels, expected " + nC + "): " + name);
		close();
		continue;
	}
	zStart = zS[i];
	zEnd = zE[i];
	if (isNaN(zStart) || isNaN(zEnd) || zStart < 1 || zEnd > nZ || zStart > zEnd) {
		print("Skipped (z-range not valid): " + name);
		close();
		continue;
	}

	run("Z Project...", "start=" + zStart + " stop=" + zEnd + " projection=[Max Intensity]");
	mip = getImageID();
	selectImage(id);
	close();
	selectImage(mip);
	if (nC > 1 && !is("composite")) run("Make Composite");

	ln = name + ":";
	if (manualMode) {
		// --- You set the min/max ---
		if (nC > 1) Stack.setDisplayMode("composite");
		run("Brightness/Contrast...");
		if (nC > 1) run("Channels Tool...");
		waitForUser("Set display range (" + (q + 1) + "/" + idx.length + ")",
			name + "\n \n" +
			"1. Use the channel slider (c) to go to each channel.\n" +
			"2. Set min and max with the B&C sliders or the 'Set' button.\n" +
			"3. Do NOT click 'Apply'. Only the display range is needed.\n" +
			"4. When all channels look correct, click OK.");
		if (!isOpen(mip)) exit("The image window was closed: " + name);
		selectImage(mip);
		for (c = 1; c <= nC; c++) {
			if (nC > 1) Stack.setChannel(c);
			getMinAndMax(lo, hi);
			lowAll = Array.concat(lowAll, lo);
			highAll = Array.concat(highAll, hi);
			ln = ln + "  C" + c + " " + d2s(lo, 0) + "-" + d2s(hi, 0);
		}
	} else {
		// --- Automatic percentiles ---
		bd = bitDepth();
		nBins = 65536;
		if (bd == 8) nBins = 256;
		for (c = 1; c <= nC; c++) {
			selectImage(mip);
			if (nC > 1) Stack.setChannel(c);
			getHistogram(values, counts, nBins);
			// For 16-bit images with 65536 bins, ImageJ does not fill "values".
			// For 8-bit and 16-bit images, the bin number is the pixel value.
			if (bd == 8 || bd == 16) values = Array.getSequence(nBins);
			lo = percentileFromHist(values, counts, pLow, ignoreZero);
			hi = percentileFromHist(values, counts, pHigh, ignoreZero);
			lowAll = Array.concat(lowAll, lo);
			highAll = Array.concat(highAll, hi);
			ln = ln + "  C" + c + " " + d2s(lo, 0) + "-" + d2s(hi, 0);
		}
	}
	used = Array.concat(used, name);
	print(ln);
	selectImage(mip);
	close();
}
setBatchMode(false);
showProgress(1);

nImg = used.length;
if (nImg == 0) exit("No images were measured.");

// ---- 4. Combine and save ----
if (manualMode) methodTxt = "mean of manual (n=" + nImg + ")";
else {
	methodTxt = combineShort(combine);
	methodTxt = methodTxt + " p" + pLow + "-p" + pHigh;
}

hdr = "row,filename";
for (c = 1; c <= nC; c++) hdr = hdr + ",C" + c + "min,C" + c + "max";
sugLine = "suggested," + methodTxt;

msg = "Suggested display ranges (" + methodTxt + "):\n \n";
for (c = 0; c < nC; c++) {
	los = newArray(nImg);
	his = newArray(nImg);
	for (j = 0; j < nImg; j++) {
		los[j] = lowAll[j * nC + c];
		his[j] = highAll[j * nC + c];
	}
	if (manualMode || startsWith(combine, "Mean")) {
		Array.getStatistics(los, a, b, mn, sd);
		Array.getStatistics(his, a, b, mx, sd);
	} else if (startsWith(combine, "Median")) {
		mn = medianOf(los);
		mx = medianOf(his);
	} else {
		Array.getStatistics(los, mn, b, m, sd);
		Array.getStatistics(his, a, mx, m, sd);
	}
	Array.getStatistics(his, hMin, hMax, hMean, hSd);
	sugLine = sugLine + "," + d2s(mn, 0) + "," + d2s(mx, 0);
	msg = msg + "C" + (c + 1) + ":  min " + d2s(mn, 0) + "   max " + d2s(mx, 0) +
		"     (max values used: " + d2s(hMin, 0) + " - " + d2s(hMax, 0) + ")\n";
	print("C" + (c + 1) + ": min " + d2s(mn, 0) + ", max " + d2s(mx, 0) +
		"  | max values from " + d2s(hMin, 0) + " to " + d2s(hMax, 0));
}

if (!endsWith(toLowerCase(outName), ".csv")) outName = outName + ".csv";
outPath = csvDir + outName;
if (File.exists(outPath)) dummy = File.delete(outPath);
File.append(hdr, outPath);
File.append(sugLine, outPath);
for (j = 0; j < nImg; j++) {
	imgLine = "image," + used[j];
	for (c = 0; c < nC; c++) {
		imgLine = imgLine + "," + d2s(lowAll[j * nC + c], 0) + "," + d2s(highAll[j * nC + c], 0);
	}
	File.append(imgLine, outPath);
}

msg = msg + " \nSaved: " + outPath + "\nBatch_MIP_Export.ijm uses these values as its defaults.";
print("Saved: " + outPath);
showMessage("Find display ranges", msg);

// ---- Functions ----

// Short name of the combine method (for the CSV)
function combineShort(txt) {
	if (startsWith(txt, "Median")) return "median";
	if (startsWith(txt, "Mean")) return "mean";
	return "extremes";
}

// Value at percentile p (0-100) of a histogram
function percentileFromHist(values, counts, p, ignoreZero) {
	total = 0;
	for (i = 0; i < counts.length; i++) {
		if (ignoreZero && values[i] == 0) continue;
		total = total + counts[i];
	}
	if (total == 0) return 0;
	target = total * p / 100;
	cum = 0;
	for (i = 0; i < counts.length; i++) {
		if (ignoreZero && values[i] == 0) continue;
		cum = cum + counts[i];
		if (cum >= target) return values[i];
	}
	return values[values.length - 1];
}

function medianOf(arr) {
	b = Array.copy(arr);
	Array.sort(b);
	n = b.length;
	if (n % 2 == 1) return b[floor(n / 2)];
	return (b[n / 2 - 1] + b[n / 2]) / 2;
}

function strip(str) {
	return replace(str, "^\\s+|\\s+$", "");
}
