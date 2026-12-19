<script>
    let { editor = null, open = $bindable(false) } = $props();

    const fontSizes = [10, 12, 13, 14, 16];

    let form = $state({});

    // editor.settings is a plain object, so this only re-runs when `open` or `editor` change.
    $effect(() => {
        if (open && editor?.settings) form = { ...editor.settings };
    });

    function cancel() {
        open = false;
    }

    function save() {
        open = false;
        editor.applySettings({
            ...form,
            width: Number(form.width) | 0,
            height: Number(form.height) | 0
        });
    }
</script>

{#if open}
    <button id="page-darken" type="button" aria-label="Close settings" onclick={cancel}></button>
    <div id="editor-settings">
        <h1>Settings</h1>
        <p></p>

        <div style="float: left;">
            <h3>Width</h3>
            <input id="canvasWidth" type="number" bind:value={form.width}>
        </div>

        <div style="float: right; width: 375px;">
            <h3>Height</h3>
            <input id="canvasHeight" type="number" bind:value={form.height}>
        </div>

        <br><br><br><br><br>

        <h3>Indent Width</h3>
        <select id="indentSize" bind:value={form.indentSize}>
            <option value={2}>2 spaces</option>
            <option value={4}>4 spaces</option>
        </select>

        <h3>Theme</h3>
        <select id="editorTheme" bind:value={form.theme}>
            <option value="vs-dark">Dark Mode</option>
            <option value="vs">Light Mode</option>
        </select>

        <h3>Font Size</h3>
        <select id="fontSize" bind:value={form.fontSize}>
            {#each fontSizes as size}
                <option value={size}>{size}px</option>
            {/each}
        </select>

        <p></p>

        <button class="button" type="button" onclick={cancel}>Cancel</button>
        <button class="button" type="button" onclick={save}>Save and Close</button>
    </div>
{/if}
