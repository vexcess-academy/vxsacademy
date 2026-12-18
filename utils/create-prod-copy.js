const fs = require("fs");
const path = require("path");
const { copyProjectFiltered, findProjectRoot, rmIfExists } = require("./prod-deploy-lib.js");

function main() {
    const srcRoot = findProjectRoot();
    const destRoot = path.resolve(
        process.argv[2] || path.join(path.dirname(srcRoot), "vxsacademy-prod-copy")
    );

    if (destRoot === srcRoot) {
        throw new Error("Destination cannot be the project itself.");
    }
    if (destRoot.startsWith(srcRoot + path.sep)) {
        throw new Error("Destination cannot be inside the project.");
    }
    if (srcRoot.startsWith(destRoot + path.sep)) {
        throw new Error("Destination cannot be a parent of the project.");
    }

    console.log(`Creating production copy`);
    console.log(`  from: ${srcRoot}`);
    console.log(`  to:   ${destRoot}`);

    if (fs.existsSync(destRoot)) {
        console.log(`Removing existing ${destRoot}`);
        rmIfExists(destRoot);
    }

    const { copied, skipped } = copyProjectFiltered(srcRoot, destRoot);
    console.log(`Done. Copied ${copied} files, skipped ${skipped} heavy/secret/generated paths.`);
}

try {
    main();
} catch (err) {
    console.error(`Error: ${err.message}`);
    process.exit(1);
}
