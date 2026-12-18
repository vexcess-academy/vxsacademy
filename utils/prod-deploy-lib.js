const fs = require("fs");
const path = require("path");
const { spawnSync } = require("child_process");

const EXCLUDE_BASENAMES = new Set([
    "node_modules",
    ".dart_tool",
    ".git",
    "build",
    "db-backup",
    "db-reencrypted",
    "program-zig-out",
    "rathole",
    "package-lock.json",
    "pubspec.lock",
    "client.toml",
    "secrets.js",
    "secrets.dart",
    "secrets.env",
    "server.cert",
    "server.csr",
    "server.key",
    "requests.log",
    ".cursor",
    ".claude",
]);

function findProjectRoot() {
    const candidates = [process.cwd(), path.resolve(__dirname, "..")];
    for (const dir of candidates) {
        if (
            fs.existsSync(path.join(dir, "pubspec.yaml")) &&
            fs.existsSync(path.join(dir, "package.json"))
        ) {
            return path.resolve(dir);
        }
    }
    throw new Error("Could not find the vxsacademy project root. Run this from the project directory.");
}

function shouldCopy(projectRoot, srcPath) {
    const rel = path.relative(projectRoot, srcPath);
    if (!rel || rel === ".") return true;

    const parts = rel.split(path.sep);
    const base = parts[parts.length - 1];

    if (EXCLUDE_BASENAMES.has(base)) return false;
    if (base.endsWith(".exe")) return false;

    return true;
}

function copyProjectFiltered(srcRoot, destRoot) {
    let copied = 0;
    let skipped = 0;

    function walk(src, dest) {
        const stat = fs.lstatSync(src);

        if (stat.isSymbolicLink()) {
            skipped++;
            return;
        }

        if (stat.isDirectory()) {
            fs.mkdirSync(dest, { recursive: true });
            fs.chmodSync(dest, stat.mode);
            for (const name of fs.readdirSync(src)) {
                const from = path.join(src, name);
                const to = path.join(dest, name);
                if (!shouldCopy(srcRoot, from)) {
                    skipped++;
                    continue;
                }
                walk(from, to);
            }
            return;
        }

        fs.copyFileSync(src, dest);
        fs.chmodSync(dest, stat.mode);
        copied++;
    }

    walk(srcRoot, destRoot);
    return { copied, skipped };
}

function rmIfExists(target) {
    fs.rmSync(target, { recursive: true, force: true });
}

function run(command, args, options = {}) {
    const cwd = options.cwd || process.cwd();
    console.log(`$ ${command} ${args.join(" ")}${cwd !== process.cwd() ? `  (in ${cwd})` : ""}`);
    const result = spawnSync(command, args, {
        stdio: "inherit",
        cwd,
        env: process.env,
    });
    if (result.error) {
        throw result.error;
    }
    if (result.status !== 0) {
        throw new Error(`${command} ${args.join(" ")} failed with exit code ${result.status}`);
    }
}

module.exports = {
    copyProjectFiltered,
    findProjectRoot,
    rmIfExists,
    run,
    shouldCopy,
};
