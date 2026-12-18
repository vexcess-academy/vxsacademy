const fs = require("fs");
const path = require("path");
const { findProjectRoot, rmIfExists, run } = require("./prod-deploy-lib.js");

const SECRET_PATHS = [
    "db-backup",
    "secrets",
    path.join("captcha", "secrets.env"),
    "rathole",
];

function copySecrets(fromRoot, toRoot) {
    for (const rel of SECRET_PATHS) {
        const from = path.join(fromRoot, rel);
        const to = path.join(toRoot, rel);
        if (!fs.existsSync(from)) {
            console.log(`skip (missing): ${rel}`);
            continue;
        }
        console.log(`copy ${rel}`);
        rmIfExists(to);
        fs.mkdirSync(path.dirname(to), { recursive: true });
        fs.cpSync(from, to, { recursive: true });
    }
}

function resolveProdDirs() {
    const here = findProjectRoot();
    const parentDir = path.dirname(here);
    const name = path.basename(here);

    if (name.endsWith("-copy")) {
        return {
            currentProd: path.join(parentDir, name.slice(0, -"-copy".length)),
            newProd: here,
            parentDir,
        };
    }

    return {
        currentProd: here,
        newProd: path.resolve(process.argv[2] || path.join(parentDir, `${name}-copy`)),
        parentDir,
    };
}

function main() {
    const { currentProd, newProd, parentDir } = resolveProdDirs();
    const oldProd = path.join(parentDir, `${path.basename(currentProd)}-old`);

    if (!fs.existsSync(currentProd)) {
        throw new Error(`Live project not found at ${currentProd}`);
    }
    if (!fs.existsSync(newProd)) {
        throw new Error(
            `Production copy not found at ${newProd}\n` +
            `Create one with: node utils/create-prod-copy.js\n` +
            `Or pass the path: node utils/push-prod.js /path/to/vxsacademy-prod-copy`
        );
    }
    if (newProd === currentProd) {
        throw new Error("Source cannot be the current project.");
    }
    if (fs.existsSync(oldProd)) {
        throw new Error(`Leftover ${oldProd} exists. Delete it before retrying.`);
    }

    console.log("=== backup db ===");
    run("dart", ["run", "./utils/backup-db.dart"], { cwd: currentProd });

    process.chdir(parentDir);
    console.log(`rename ${currentProd} -> ${oldProd}`);
    fs.renameSync(currentProd, oldProd);

    try {
        console.log(`rename ${newProd} -> ${currentProd}`);
        fs.renameSync(newProd, currentProd);

        console.log("=== copy secrets from old project ===");
        copySecrets(oldProd, currentProd);

        console.log("=== install dependencies ===");
        run("npm", ["install"], { cwd: currentProd });
        run("dart", ["pub", "get"], { cwd: currentProd });
        run("npm", ["install"], { cwd: path.join(currentProd, "captcha") });

        console.log("=== build start exe ===");
        run("dart", ["compile", "exe", "./utils/start.dart"], { cwd: currentProd });
    } catch (err) {
        console.error("Deploy failed; restoring the original project...");
        process.chdir(parentDir);
        rmIfExists(currentProd);
        fs.renameSync(oldProd, currentProd);
        throw err;
    }

    console.log(`Deploy succeeded. Previous project is at ${oldProd}`);
    console.log("Restart the server, then delete it with:");
    console.log(`  rm -rf ${oldProd}`);
}

try {
    main();
} catch (err) {
    console.error(`Error: ${err.message}`);
    process.exit(1);
}
