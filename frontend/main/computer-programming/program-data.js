export const sandboxURL =
    window.location.hostname === "vxsacademy.org"
        ? "https://sandbox.vxsacademy.org"
        : "http://127.0.0.1:3001";

export function getProgramId() {
    return window.location.pathname.split("/")[2];
}

export function isKaProgram(program) {
    const id = typeof program === "string" ? program : program?.id;
    return typeof id === "string" && id.startsWith("KA_") && id.length !== 14;
}

export { timeSince } from "../time-since.js";

function dedentBoilerplate(code) {
    let minIndent = Infinity;
    let lines = code.split("\n").slice(1, -1);
    for (let i = 0; i < lines.length; i++) {
        if (lines[i].trim().length > 0) {
            let j = 0;
            while (lines[i][j] === " " && j < lines[i].length) {
                j++;
            }
            if (j < minIndent) {
                minIndent = j;
            }
        }
    }
    if (!Number.isFinite(minIndent)) minIndent = 0;
    return lines.map(line => line.slice(minIndent)).join("\n");
}

const starterFiles = {
    webpage: {
        "index.html": dedentBoilerplate(`
            <!DOCTYPE html>
            <html>
                <head>
                    <meta charset="utf-8">
                    <title>New webpage</title>
                    <link rel="stylesheet" href="./style.css">
                </head>
                <body>

                    <script src="./index.js"></script>
                
                </body>
            </html>
        `),
        "index.js": "// JavaScript",
        "style.css": "/* CSS */"
    },
    pjs: {
        "index.js": "// Processing.js"
    },
    drawlite: {
        "index.js": "// Processing.js"
    },
    python: {
        "main.py": "# Python"
    },
    glsl: {
        "image.glsl": dedentBoilerplate(`
            void mainImage(out vec4 fragColor, in vec2 fragCoord) {
                // Normalized pixel coordinates (from 0 to 1)
                vec2 uv = fragCoord / iResolution.xy;
            
                // Time varying pixel color
                vec3 col = 0.5 + 0.5 * cos(iTime + uv.xyx + vec3(0,2,4));
            
                // Output to screen
                fragColor = vec4(col,1.0);
            }
        `)
    },
    rust: {
        "main.rs": dedentBoilerplate(`
            fn main() {
                println!("Hello from Rust!");
            }
        `)
    },
    cpp: {
        "main.cpp": dedentBoilerplate(`
            #include <iostream>
            using namespace std;
            
            int main() {

                return 0;
            }
        `)
    },
    zig: {
        "main.zig": dedentBoilerplate(`
            const std = @import("std");

            pub fn main() void {
                
            }
        `)
    },
    java: {
        "Main.java": dedentBoilerplate(`
            class Main {
                public static void main(String[] args) {
                    
                }
            }
        `)
    }
};

// Returns the unsaved draft for this program type, or null if there is none or it's empty.
function loadSavedDraft(type) {
    try {
        const saved = JSON.parse(localStorage.getItem("cs-new-program-" + type));
        if (saved && Object.values(saved.files ?? {}).some(code => code.length > 0)) {
            return saved;
        }
    } catch {}
    return null;
}

function createNewProgramData() {
    const type = window.location.pathname.split("/")[3];
    const saved = loadSavedDraft(type);
    return {
        title: "New Program",
        type,
        width: saved ? saved.width : 400,
        height: saved ? saved.height : 400,
        files: saved ? saved.files : { ...(starterFiles[type] ?? { "main.txt": "" }) }
    };
}

export async function loadProgramData() {
    const id = getProgramId();
    if (id === "new") {
        return createNewProgramData();
    }

    const response = await fetch(`/CDN/programs/${id}.json`);
    if (!response.ok) {
        throw new Error("Could not load program");
    }
    return response.json();
}
