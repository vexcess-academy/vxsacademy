<script>
    if (typeof window.savedTheme === "undefined") {
        window.savedTheme = localStorage.getItem("theme") || "default";
    }

    function handleThemeChange(event) {
        window.savedTheme = event.target.value;
        localStorage.setItem("theme", window.savedTheme);
        window.applyTheme(window.savedTheme);
    }
</script>

<h1>Settings</h1>

<section class="settings-section">
    <h2>Appearance</h2>
    <div class="theme-selector">
        <label for="theme-select">Theme:</label>
        <select id="theme-select" bind:value={window.savedTheme} on:change={handleThemeChange}>
            <option value="default">Default (System)</option>
            <option value="light">Light</option>
            <option value="dark">Dark</option>
        </select>
    </div>
</section>

<section class="settings-section">
    <h2>Account</h2>
    <p><a href="/change_password">Change password</a></p>
</section>

<section class="settings-section">
    <h2>Help</h2>
    <div>
        The fastest way to get help and support from the community is at our Discord server: <a href="https://discord.gg/GGqwzp2rBr" target="_blank">https://discord.gg/GGqwzp2rBr</a>
        <br>
        In addition you can email us at support@vxsacademy.org
    </div>
</section>

<style>
    :global(#page-middle-container) {
        width: 75%;
        line-height: 1.5em;
        margin: auto;
        margin-top: 60px;
    }

    h1 {
        margin-bottom: 30px;
    }

    .settings-section {
        margin-top: 1.5em;
        margin-bottom: 50px;
    }

    .settings-section h2 {
        margin-bottom: 0.75em;
    }

    .theme-selector {
        background-color: var(--background, #fff);
        color: var(--text-color, #000);
        padding: 6px;
        border-radius: 4px;
        display: inline-block;
    }
</style>