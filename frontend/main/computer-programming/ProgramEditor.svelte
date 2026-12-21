<script module>
    const scriptLoads = new Map();

    function loadScript(src) {
        if (!scriptLoads.has(src)) {
            scriptLoads.set(src, new Promise((resolve, reject) => {
                const script = document.createElement("script");
                script.src = src;
                script.onload = () => resolve();
                script.onerror = () => {
                    scriptLoads.delete(src);
                    script.remove();
                    reject(new Error("Failed to load " + src));
                };
                document.head.appendChild(script);
            }));
        }
        return scriptLoads.get(src);
    }
</script>

<script>
    import { onDestroy, onMount } from "svelte";
    import { VXSEditor, markMonacoReady } from "./editor.js";
    import { getProgramId } from "./program-data.js";
    import ProgramSettings from "./ProgramSettings.svelte";

    let { programData = null, title = $bindable("") } = $props();

    const programId = getProgramId();
    const currentUser = typeof userData !== "undefined" ? userData : null;
    let container;
    let editorDiv;
    let tabsBar;
    let newTabBtn;
    let upperContent;
    let sideBar;
    let outputSlot;
    let debugConsole;
    let autoRefreshInput;

    let depsReady = $state(false);
    let editorReady = $state(false);
    let settingsOpen = $state(false);
    // Set by the editor while a save is in flight ("Saving...", "Saved!"); null when idle.
    let saveStatus = $state(null);

    let editorInstance = $state.raw(null);
    let started = false;

    const isFork = $derived(!!(programData?.author && currentUser && programData.author.id !== currentUser.id));
    const saveLabel = $derived(saveStatus ?? (isFork ? "Fork" : "Save"));

    async function startEditor() {
        started = true;
        try {
            editorInstance = new VXSEditor({
                data: programData,
                mounts: {
                    container,
                    editorDiv,
                    tabsBar,
                    newTabBtn,
                    upperContent,
                    sideBar,
                    outputSlot,
                    debugConsole,
                    autoRefreshInput
                },
                onTitleChange: (next) => {
                    title = next;
                },
                onSaveStatus: (status) => {
                    saveStatus = status;
                }
            });
            await editorInstance.init();
            editorReady = true;
        } catch (err) {
            console.error(err);
        }
    }

    async function loadDeps() {
        await Promise.all([
            loadScript("/CDN/lib/json-formatter.js"),
            loadScript("/CDN/lib/terminal.js"),
            loadScript("/CDN/validators.js"),
            loadScript("https://cdn.jsdelivr.net/npm/monaco-editor@0.48.0/min/vs/loader.js"),
            loadScript("https://cdn.jsdelivr.net/gh/vExcess/libraries@main/prism.js"),
        ]);
        await new Promise((resolve, reject) => {
            const amdRequire = window["require"];
            if (typeof amdRequire !== "function") {
                reject(new Error("Monaco loader failed"));
                return;
            }
            amdRequire.config({
                paths: { vs: "https://cdn.jsdelivr.net/npm/monaco-editor@0.48.0/min/vs" }
            });
            amdRequire(["vs/editor/editor.main"], () => resolve(), reject);
        });
        markMonacoReady();
        depsReady = true;
    }

    $effect(() => {
        if (depsReady && programData && !started) startEditor();
    });

    onMount(() => {
        loadDeps().catch(err => console.error(err));
    });

    onDestroy(() => {
        editorInstance?.resizeObserver?.disconnect();
    });
</script>

<div id="editor-container" bind:this={container}>
    <div class="editor-upper-contents" bind:this={upperContent}>
        <div class="editor-side-bar" bind:this={sideBar} style="display: none;"></div>
        <div class="editor-main-row">
            <div class="editor-main-column">
                <div class="editor-tabs-bar" bind:this={tabsBar}>
                    <span class="editor-new-tab-btn" bind:this={newTabBtn}>+</span>
                </div>
                <div class="editor" bind:this={editorDiv}></div>
            </div>
            <div class="editor-output-column">
                <div class="output-frame-slot" bind:this={outputSlot}></div>
                <div class="debug-console" bind:this={debugConsole}></div>
            </div>
        </div>
    </div>

    <div class="editor-buttons">
        <button class="editor-settings-btn button" type="button" onclick={() => settingsOpen = true} disabled={!editorReady}>
            Settings
            <img src="/CDN/images/icons/settings.svg" style="transform: translate(2px, 2px) scale(1.3);" alt="">
        </button>
        {#if programId !== "new"}
            <button class="editor-fullscreen-btn button" type="button" onclick={() => window.open(window.location.href + "/fullscreen", "_blank")}>
                Fullscreen
                <img src="/CDN/images/icons/fullscreen.svg" style="transform: translate(3px, 2px) scale(1.1);" alt="">
            </button>
        {/if}
        <span style="display: inline-block;">Auto-Refresh: </span>
        <label class="switch">
            <input type="checkbox" bind:this={autoRefreshInput}>
            <span class="vxs-slider round"></span>
        </label>
        <span style="float: right;">
            <button class="editor-run-btn button" type="button" disabled={!editorReady} onclick={() => editorInstance.runProgram()}>
                Run
                <img src="/CDN/images/icons/run.svg" style="transform: translate(7px, 2px) scale(1.1);" alt="">
            </button>
            {#if currentUser}
                <button class="editor-save-btn button" type="button" disabled={saveStatus !== null || !editorReady} onclick={() => editorInstance.saveProgram()}>
                    <span>{saveLabel}</span>
                    <img src="/CDN/images/icons/save.svg" style="transform: translate(5px, 2px) scale(1.2);" alt="">
                </button>
            {/if}
        </span>
    </div>
</div>

<ProgramSettings editor={editorInstance} bind:open={settingsOpen} />
