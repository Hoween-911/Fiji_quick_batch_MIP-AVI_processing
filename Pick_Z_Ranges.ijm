// Pick_Z_Ranges.ijm
// Helper macro: record a z-range (start slice and end slice) for each image in a folder.
// Output: a CSV file in the input folder, with the columns filename,zStart,zEnd,nSlices.
// The macro skips files that are already in the CSV. You can stop and continue later.

#@ File (label="Input folder", style="directory") inputDir
#@ String (label="File extension", value=".czi") ext
#@ String (label="CSV file name", value="z_ranges.csv") csvName
#@ Boolean (label="Show MIP preview after selection", value=true) showPreview

setBatchMode(false);
inputDir = inputDir + File.separator;
csvPath = inputDir + csvName;

// ---- 1. Read the files that are already in the CSV ----
done = newArray(0);
if (File.exists(csvPath)) {
	lines = split(File.openAsString(csvPath), "\n");
	for (i = 1; i < lines.length; i++) {
		parts = split(lines[i], ",");
		if (parts.length > 0) {
			done = Array.concat(done, replace(parts[0], "^\\s+|\\s+$", ""));
		}
	}
} else {
	File.append("filename,zStart,zEnd,nSlices", csvPath);
}

// ---- 2. Make the list of files to do ----
list = getFileList(inputDir);
Array.sort(list);
todo = newArray(0);
for (i = 0; i < list.length; i++) {
	name = list[i];
	if (endsWith(toLowerCase(name), toLowerCase(ext)) && !inArray(done, name)) {
		todo = Array.concat(todo, name);
	}
}
if (todo.length == 0) {
	exit("No new files to do.\nCSV: " + csvPath);
}
print("Files to do: " + todo.length + " (already in CSV: " + done.length + ")");

// ---- 3. Ask for the z-range of each file ----
for (f = 0; f < todo.length; f++) {
	name = todo[f];
	path = inputDir + name;
	run("Bio-Formats Importer", "open=[" + path + "] autoscale color_mode=Composite view=Hyperstack stack_order=XYCZT use_virtual_stack");
	id = getImageID();
	Stack.getDimensions(w, h, nC, nZ, nT);

	if (nZ < 2) {
		print("Skipped (not a z-stack): " + name);
		close();
		continue;
	}

	action = "Redo";
	while (action == "Redo") {
		zStart = askSlice(id, name, f, todo.length, "FIRST");
		zEnd = askSlice(id, name, f, todo.length, "LAST");
		if (zStart > zEnd) { tmp = zStart; zStart = zEnd; zEnd = tmp; }

		// Optional preview of the MIP for this range
		previewId = 0;
		if (showPreview) {
			selectImage(id);
			run("Z Project...", "start=" + zStart + " stop=" + zEnd + " projection=[Max Intensity]");
			previewId = getImageID();
			rename("PREVIEW MIP " + zStart + "-" + zEnd);
		}

		Dialog.create("Confirm z-range");
		Dialog.addMessage("File " + (f + 1) + " of " + todo.length + ": " + name + "\nTotal z-slices: " + nZ);
		Dialog.addNumber("Start slice", zStart);
		Dialog.addNumber("End slice", zEnd);
		Dialog.addChoice("Action", newArray("Save", "Redo", "Skip", "Stop"), "Save");
		Dialog.show();
		zStart = round(Dialog.getNumber());
		zEnd = round(Dialog.getNumber());
		action = Dialog.getChoice();

		if (previewId != 0 && isOpen(previewId)) {
			selectImage(previewId);
			close();
		}
	}

	if (action == "Save") {
		// Keep the values inside 1..nZ, and start <= end
		zStart = maxOf(1, minOf(zStart, nZ));
		zEnd = maxOf(1, minOf(zEnd, nZ));
		if (zStart > zEnd) { tmp = zStart; zStart = zEnd; zEnd = tmp; }
		File.append(name + "," + d2s(zStart, 0) + "," + d2s(zEnd, 0) + "," + d2s(nZ, 0), csvPath);
		print("Saved: " + name + "  z " + d2s(zStart, 0) + "-" + d2s(zEnd, 0) + " of " + d2s(nZ, 0));
	} else if (action == "Skip") {
		print("Skipped: " + name);
	}

	if (isOpen(id)) {
		selectImage(id);
		close();
	}

	if (action == "Stop") {
		print("Stopped. Run the macro again to continue from the next file.");
		exit;
	}
}

print("All files done. CSV: " + csvPath);
showMessage("Done", "All z-ranges are saved in:\n" + csvPath);

// ---- Functions ----

// Wait while the user scrolls to a z-slice, then return that slice number.
function askSlice(id, name, f, n, which) {
	if (!isOpen(id)) exit("The image window was closed: " + name);
	selectImage(id);
	waitForUser("Z-range (" + (f + 1) + "/" + n + ")",
		name + "\n \nUse the z slider to go to the " + which + " z-slice to include.\nThen click OK.");
	if (!isOpen(id)) exit("The image window was closed: " + name);
	selectImage(id);
	Stack.getPosition(c, z, t);
	return z;
}

function inArray(arr, s) {
	for (i = 0; i < arr.length; i++) {
		if (arr[i] == s) return true;
	}
	return false;
}
